# frozen_string_literal: true
# Offline structure checks and a small state model. No Home Assistant or device calls.
require 'yaml'

def check(value, label)
  raise "failed: #{label}" unless value
end

source = File.read(File.join(__dir__, 'fridge_door.yaml'), encoding: 'UTF-8')
stream = Psych.parse_stream(source)
check(stream.children.size == 1, 'one YAML document')
stream.each do |node|
  next unless node.mapping?

  keys = node.children.each_slice(2).map { |key, _value| key.value }
  check(keys.uniq == keys, 'unique YAML keys')
end
tags = stream.each.select { |node| node.scalar? && node.tag }.map { |node| [node.tag, node.value] }
check(tags == %w[door hold_seconds door delivery].map { |name| ['!input', name] }, 'tag references')
doc = YAML.safe_load(source, aliases: false)
meta = doc.fetch('blueprint')
check(meta['domain'] == 'automation' && meta.dig('homeassistant', 'min_version') == '2024.10.0', 'metadata')
check(doc.keys.sort == %w[actions blueprint mode triggers] && doc['mode'] == 'single', 'top-level keys')
inputs = meta.fetch('input')
check(inputs.keys.sort == %w[delivery door hold_seconds], 'three inputs only')
filters = inputs.dig('door', 'selector', 'entity', 'filter')
check(filters == [{ 'domain' => 'binary_sensor' }, { 'domain' => 'input_boolean' }], 'contact and toggle')
bounds = inputs.dig('hold_seconds', 'selector', 'number')
check(bounds.values_at('min', 'max', 'step', 'mode') == [5, 3600, 1, 'box'], 'whole seconds')
check(inputs.dig('hold_seconds', 'default') == 10, 'rehearsal duration')
check(inputs.dig('delivery', 'selector') == { 'action' => {} }, 'action selector')
initial = inputs.dig('delivery', 'default')
check(initial.size == 1 && initial.first.fetch('action') == 'persistent_notification.create', 'local by default')
check(initial.first.fetch('data').keys.sort == %w[message title], 'plain local message')
check(!source.match?(/SPT_|!secret|simple-push|\{\{|\{%/), 'no token, network endpoint or template')

# Substitute the four checked !input positions. The demo REST action has no parameters.
def resolve(doc, entity, seconds, actions)
  trigger = doc.fetch('triggers').first
  choice = doc.fetch('actions').first.fetch('choose').first
  check(doc['triggers'].length == 1 && doc['actions'].length == 1, 'one trigger and one action')
  check(doc['actions'].first.keys == ['choose'] && doc['actions'].first['choose'].length == 1, 'no fallback action')
  check(trigger == { 'trigger' => 'state', 'id' => 'held_open', 'entity_id' => 'door',
                     'from' => 'off', 'to' => 'on', 'for' => { 'seconds' => 'hold_seconds' } }, 'state transition')
  check(choice['conditions'] == [
    { 'condition' => 'trigger', 'id' => trigger['id'] },
    { 'condition' => 'state', 'entity_id' => 'door', 'state' => 'on' }
  ], 'gate on matching trigger and still open')
  check(choice['sequence'] == 'delivery', 'selected action list')
  [trigger.merge('entity_id' => entity, 'for' => { 'seconds' => seconds }), actions]
end

def simulate(trigger, events, until_time)
  due = nil
  previous = nil
  times = []
  (events + [[until_time, :end]]).each do |time, state|
    if due && due < time
      times << due
      due = nil
    end
    break if state == :end

    # The model deliberately avoids a close exactly on a timer boundary.
    next if previous == state
    due = previous == trigger['from'] && state == trigger['to'] ? time + trigger['for']['seconds'] : nil
    previous = state
  end
  times
end

samples = [
  ['short openings', [[0, 'off'], [1, 'on'], [7, 'off'], [10, 'on'], [16, 'off']], 30, []],
  ['one reminder', [[0, 'off'], [1, 'on'], [26, 'off']], 30, [11]],
  ['close and reopen', [[0, 'off'], [1, 'on'], [26, 'off'], [29, 'on'], [41, 'off']], 50, [11, 39]],
  ['initially open', [[0, 'on']], 30, []],
  ['lost contact', [[0, 'off'], [1, 'on'], [4, 'unavailable'], [6, 'on']], 30, []],
  ['unknown', [[0, 'off'], [1, 'on'], [4, 'unknown'], [7, 'off'], [9, 'on']], 30, [19]],
  ['same-state update', [[0, 'off'], [1, 'on'], [9, 'on'], [18, 'on']], 30, [11]],
  ['automation reload', [[0, 'off'], [1, 'on'], [8, :reset], [9, 'on']], 30, []]
]
demo, selected = resolve(doc, 'input_boolean.fridge_demo', inputs.dig('hold_seconds', 'default'), initial)
check(selected == initial, 'default delivery')
samples.each do |name, events, last, expected|
  check(simulate(demo, events, last) == expected, name)
end
real, selected = resolve(doc, 'binary_sensor.fridge_door', 120, initial + [{ 'action' => 'rest_command.wxpusher_fridge' }])
check(selected.map { |item| item.fetch('action') } == %w[persistent_notification.create rest_command.wxpusher_fridge], 'opt-in route')
check(simulate(real, [[0, 'off'], [1, 'on'], [119, 'off']], 130).empty?, 'below two minutes')
check(simulate(real, [[0, 'off'], [1, 'on']], 250) == [121], 'two minutes once')
puts "PASS: YAML checks and #{samples.size + 2} synthetic timing scenarios, no network"
