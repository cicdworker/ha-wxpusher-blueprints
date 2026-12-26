# frozen_string_literal: true
# Run with ruby check_rain.rb. Synthetic events only, no network or Home Assistant.
require 'yaml'
require 'json'

def check(result, label)
  raise "failed: #{label}" unless result
end

src = File.read(File.join(__dir__, 'rain_laundry.yaml'), encoding: 'UTF-8')
tree = Psych.parse_stream(src)
check(tree.children.length == 1, 'one document')
tree.each do |node|
  next unless node.mapping?

  keys = node.children.each_slice(2).map { |k, _| k.value }
  check(keys.uniq == keys, 'no duplicate keys')
end
tags = tree.each.select { |n| n.scalar? && n.tag }.map { |n| [n.tag, n.value] }
check(tags == %w[rain drying rain rain drying delivery].map { |k| ['!input', k] }, 'input references')

doc = YAML.safe_load(src, aliases: false)
check(doc.keys.sort == %w[actions blueprint mode triggers variables] && doc['mode'] == 'single', 'automation mode')
meta = doc.fetch('blueprint')
check(meta['domain'] == 'automation' && meta.dig('homeassistant', 'min_version') == '2024.10.0', 'metadata')
inputs = meta.fetch('input')
check(inputs.keys.sort == %w[delivery drying rain], 'three inputs')
check(inputs.dig('rain', 'selector', 'entity', 'filter') ==
      [{ 'domain' => 'binary_sensor' }, { 'domain' => 'input_boolean' }], 'rain sensor or helper')
check(inputs.dig('drying', 'selector', 'entity', 'filter') == [{ 'domain' => 'input_boolean' }], 'laundry helper')
check(inputs.dig('delivery', 'selector') == { 'action' => {} }, 'action selector')
local = inputs.dig('delivery', 'default')
check(local.length == 1 && local[0]['action'] == 'persistent_notification.create' &&
      local[0]['data'].keys.sort == %w[message title], 'only a local reminder by default')
check(!src.match?(/SPT_|!secret|simple-push/), 'no credentials or delivery endpoint in the blueprint')
check(doc['variables'] == { 'rain_entity' => 'rain', 'drying_entity' => 'drying' }, 'entity variables')
trigger = doc['triggers'].fetch(0)
check(doc['triggers'] == [{ 'trigger' => 'state', 'id' => 'rain_started', 'entity_id' => 'rain',
                            'from' => 'off', 'to' => 'on', 'for' => { 'seconds' => 5 } }], 'dry to wet')
conditions = [
  { 'condition' => 'trigger', 'id' => trigger['id'] },
  { 'condition' => 'template', 'value_template' => '{{ rain_entity != drying_entity }}' },
  { 'condition' => 'state', 'entity_id' => 'rain', 'state' => 'on' },
  { 'condition' => 'state', 'entity_id' => 'drying', 'state' => 'on', 'for' => { 'seconds' => 5 } }
]
check(doc['actions'] == [{ 'choose' => [{ 'conditions' => conditions, 'sequence' => 'delivery' }] }],
      'guarded notification, no fallback')

# Replay state changes using the two durations read from the blueprint.
# The tests avoid external events exactly on a timer boundary and assume instant actions.
def replay(trigger, flag, events, same_helper: false)
  rain = nil
  active_since = nil
  due = nil
  times = []
  events.each do |time, key, value|
    if due && time > due
      ready = active_since && due - active_since >= flag.dig('for', 'seconds')
      times << due if ready && !same_helper && rain == trigger['to']
      due = nil
    end
    case key
    when :rain
      next if value == rain

      due = rain == trigger['from'] && value == trigger['to'] ? time + trigger.dig('for', 'seconds') : nil
      rain = value
    when :drying
      if value == flag['state']
        active_since ||= time
      else
        active_since = nil
      end
    when :reload then due = nil
    when :finish then break
    else raise "unexpected event #{key}"
    end
  end
  times
end

dry = [0, :rain, 'off']
out = [1, :drying, 'on']
wet = [3, :rain, 'on']
standard = [dry, out, wet]
examples = {
  'guide steps in order' => [[dry, [0, :drying, 'off'], wet, [10, :drying, 'on'],
                              [17, :rain, 'off'], [18, :rain, 'on'], [20, :rain, 'off'],
                              [25, :rain, 'on'], [37, :rain, 'off'], [38, :rain, 'on'],
                              [40, :drying, 'off'], [45, :rain, 'off']], [30]],
  'continuous wet' => [standard, [8]],
  'short shower' => [standard + [[5, :rain, 'off']], []],
  'brought in' => [standard + [[5, :drying, 'off']], []],
  'late flag' => [[dry, wet, [5, :drying, 'on']], []],
  'short gap in flag' => [standard + [[5, :drying, 'off'], [7, :drying, 'on']], []],
  'flag not available' => [standard + [[5, :drying, 'unavailable']], []],
  'no laundry' => [[dry, [1, :drying, 'off'], wet], []],
  'already wet on startup' => [[out, wet], []],
  'rain contact lost' => [standard + [[6, :rain, 'unavailable'], [9, :rain, 'on']], []],
  'unknown to wet' => [[[0, :rain, 'unknown'], out, wet], []],
  'automation reload' => [standard + [[7, :reload], [9, :rain, 'on']], []],
  'unchanged reports' => [standard + [[4, :rain, 'on'], [6, :drying, 'on'], [12, :rain, 'on']], [8]],
  'two rainy spells' => [standard + [[10, :rain, 'off'], [12, :rain, 'on']], [8, 17]],
  'sensor recovers dry' => [standard + [[5, :rain, 'unknown'], [7, :rain, 'off'], [9, :rain, 'on']], [14]],
  'same helper' => [standard, []]
}
flag = doc.dig('actions', 0, 'choose', 0, 'conditions', 3)
examples.each do |name, (events, expected)|
  result = replay(trigger, flag, events + [[60, :finish]], same_helper: name == 'same helper')
  check(result == expected, name)
end

guide = File.read(File.join(__dir__, 'rain-guide.md'), encoding: 'UTF-8')
blocks = guide.scan(/^```yaml\n(.*?)^```/m).flatten
check(blocks.size == 2, 'REST configuration examples')
body, config = blocks.map { |yaml| YAML.safe_load(yaml, aliases: false) }
payload = JSON.parse(body.fetch('wxpusher_rain_body'))
check(payload == { 'spt' => 'REPLACE_LOCALLY', 'content' => '请看看晾在外面的衣服。', 'contentType' => 1 },
      'placeholder and fixed text only')
cmd = config.dig('rest_command', 'wxpusher_rain')
check(cmd == { 'method' => 'POST', 'url' => 'https://wxpusher.zjiecode.com/api/send/message/simple-push',
               'payload' => 'wxpusher_rain_body', 'content_type' => 'application/json', 'timeout' => 10 } &&
      blocks[1].include?('payload: !secret wxpusher_rain_body'), 'private REST configuration')
puts "PASS: blueprint and guide checks, #{examples.size} synthetic scenarios, no network"
