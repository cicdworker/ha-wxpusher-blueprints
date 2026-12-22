# frozen_string_literal: true
# Local structural checks and a timing model, without loading a Home Assistant instance.
require 'yaml'
require 'json'
require 'uri'

def check(value, label)
  raise "failed: #{label}" unless value
end

def read_yaml(source, tags)
  stream = Psych.parse_stream(source)
  check(stream.children.size == 1, 'single YAML document')
  stream.each do |node|
    next unless node.mapping?

    keys = node.children.each_slice(2).map { |key, _| key.value }
    check(keys.uniq == keys, 'no duplicate keys')
  end
  refs = stream.each.select(&:tag).map { |node| [node.tag, node.value] }
  check(refs == tags, 'only expected YAML tags')
  YAML.safe_load(source, aliases: false)
end

source = File.read(File.join(__dir__, 'washer_finished.yaml'), encoding: 'UTF-8')
guide = File.read(File.join(__dir__, 'washer-guide.md'), encoding: 'UTF-8')
names = %w[power_source run_watts idle_watts run_seconds idle_seconds delivery]
doc = read_yaml(source, names.map { |name| ['!input', name] })
meta = doc.fetch('blueprint')
inputs = meta.fetch('input')
check(meta['domain'] == 'automation' && meta.dig('homeassistant', 'min_version') == '2024.10.0', 'metadata')
check(inputs.keys.sort == names.sort, 'input names')
check(doc.keys.sort == %w[actions blueprint max_exceeded mode trigger_variables triggers], 'blueprint keys')
check(doc.values_at('mode', 'max_exceeded') == %w[single silent], 'one active cycle')
check(doc['trigger_variables'] == { 'washer_power' => 'power_source', 'run_w' => 'run_watts',
                                  'idle_w' => 'idle_watts' }, 'numeric thresholds and selected entity')
check(inputs.dig('power_source', 'selector', 'entity', 'filter') == [
  { 'domain' => 'sensor', 'device_class' => 'power' }, { 'domain' => 'input_number' }
], 'power or demo helper')
defaults = inputs.transform_values { |config| config['default'] }
check(defaults.values_at('run_watts', 'idle_watts', 'run_seconds', 'idle_seconds') == [10, 3, 10, 15], 'demo')
%w[run_watts idle_watts run_seconds idle_seconds].each do |key|
  limits = inputs.dig(key, 'selector', 'number')
  check(limits['min'].positive? && defaults[key].between?(limits['min'], limits['max']), key)
  check(limits['step'] == (key.end_with?('seconds') ? 1 : 0.5), 'input step')
end
check(inputs.dig('delivery', 'selector') == { 'action' => {} }, 'action selector')
local = defaults.fetch('delivery')
check(local.size == 1 && local.first.keys.sort == %w[action data], 'one default action')
check(local.first['action'] == 'persistent_notification.create', 'local notification only')
check(local.first['data'].keys.sort == %w[message title], 'fixed text')
check(!source.match?(/!secret|simple-push|SPT_|switch\.|turn_on|turn_off|wxpusher_fridge/i), 'no device control or secret')

# Validate the expected wiring and expressions. Ruby does not run the HA template engine.
start = doc.fetch('triggers').first
origin, guard, wait, delivery = doc.fetch('actions')
check(doc['triggers'].size == 1 && doc['actions'].size == 4, 'one path')
check(origin == { 'condition' => 'trigger', 'id' => 'running' }, 'manual action guard')
check(guard['condition'] == 'template' && guard['value_template'] == start['value_template'], 'recheck high')
check(wait.keys.sort == %w[continue_on_timeout timeout wait_for_trigger], 'wait only')
check(wait['timeout'] == '12:00:00' && wait['continue_on_timeout'] == false, 'bounded wait')
check(wait['wait_for_trigger'].size == 2, 'two outcomes')
low, invalid = wait['wait_for_trigger']
check([start, low, invalid].map { |t| t.values_at('trigger', 'id') } ==
      [%w[template running], %w[template idle], %w[template invalid]], 'trigger identifiers')
check(start['for'] == { 'seconds' => 'run_seconds' } && low['for'] == { 'seconds' => 'idle_seconds' }, 'duration inputs')
check(!invalid.key?('for'), 'immediate cancellation')
check(delivery.keys.sort == %w[if then] && delivery['then'] == 'delivery', 'optional actions gated')
final = delivery['if'].first
check(delivery['if'].size == 1 && final['condition'] == 'template', 'one final guard')
unit = "(washer_power.startswith('input_number.') or state_attr(washer_power, 'unit_of_measurement') == 'W')"
idle = "is_number(watts) and 0 <= (watts | float) < idle_w and #{unit}"
[
  [start, "run_w > idle_w and is_number(watts) and (watts | float) > run_w and #{unit}"],
  [low, idle],
  [invalid, "not is_number(watts) or (watts | float) < 0 or not #{unit}"],
  [final, "wait.trigger is not none and wait.trigger.id == 'idle' and #{idle}"]
].each do |node, expression|
  actual = node.fetch('value_template').split.join(' ')
  check(actual == "{% set watts = states(washer_power) %} {{ #{expression} }}", 'template guards')
end

url = 'https://github.com/cicdworker/ha-wxpusher-blueprints/blob/v0.2.0/washer_finished.yaml'
check(guide.include?(url) && guide.include?(URI.encode_www_form_component(url)), 'import links')
snippets = guide.scan(/^```yaml\n(.*?)^```/m).flatten
check(snippets.size == 2, 'two config examples')
secret = read_yaml(snippets.first, [])
body = JSON.parse(secret.fetch('wxpusher_washer_body'))
check(body.keys.sort == %w[content spt] && body['spt'] == 'REPLACE_LOCALLY' && body['content'].include?('洗衣机'), 'fixed body')
command = read_yaml(snippets.last, [['!secret', 'wxpusher_washer_body']])
check(command == { 'rest_command' => { 'wxpusher_washer' => {
  'url' => 'https://wxpusher.zjiecode.com/api/send/message/simple-push',
  'method' => 'POST', 'content_type' => 'application/json',
  'payload' => 'wxpusher_washer_body', 'timeout' => 10
} } }, 'independent optional command')

# One-second model. A pair is [reading, seconds held]. Use :reload for an interruption.
def simulate(config, events, timeout)
  run_w, idle_w, run_s, idle_s = config.values_at('run_watts', 'idle_watts', 'run_seconds', 'idle_seconds')
  now = high_age = low_age = 0
  previous_high = nil
  deadline = nil
  notices = []
  events.each do |value, seconds, unit|
    if value == :reload
      previous_high = deadline = nil
      high_age = low_age = 0
      next
    end
    watts = Float(value, exception: false)
    valid = watts && watts.finite? && watts >= 0 && (unit.nil? || unit == 'W')
    high = !!(valid && run_w > idle_w && watts > run_w)
    low = valid && watts < idle_w
    seconds.times do
      now += 1
      high_age = if !high
                   0
                 elsif previous_high.nil? || high_age.nil?
                   nil # Already high at setup, no threshold crossing.
                 else
                   high_age + 1
                 end
      previous_high = high
      deadline = nil if !valid || (deadline && now >= deadline)
      deadline ||= now + timeout if high_age == run_s
      low_age = deadline && low ? low_age + 1 : 0
      next unless low_age == idle_s

      notices << now
      deadline = nil
    end
  end
  notices
end

scenarios = [
  ['idle', [[0, 20], [1, 20]], []],
  ['short burst', [[0, 1], [30, 6], [1, 20]], []],
  ['brief pause', [[0, 1], [30, 12], [1, 6], [30, 12], [1, 30]], [46]],
  ['equality at idle', [[0, 1], [30, 12], [3, 20], [1, 18]], [48]],
  ['equality at start', [[0, 1], [10, 20], [1, 30]], []],
  ['fluctuations within band', [[0, 1], [12, 6], [18, 6], [0, 8], [2, 20]], [28]],
  ['interrupted run', [[0, 1], [12, 6], [10, 2], [20, 6], [1, 20]], []],
  ['middle band resets low', [[0, 1], [12, 12], [0, 10], [5, 5], [1, 17]], [43]],
  ['two cycles', [[0, 1], [30, 12], [1, 30], [30, 12], [0, 25]], [28, 70]],
  ['already high', [[30, 30], [0, 30]], []],
  ['reload during high', [[0, 1], [30, 8], [:reload], [30, 18], [1, 30]], []],
  ['reload during low', [[0, 1], [30, 12], [1, 8], [:reload], [1, 30]], []],
  ['unit mismatch', [[0, 1], [30, 12, 'W'], [1, 2, 'kW'], [1, 30, 'W']], []],
  ['timeout', [[0, 1], [30, 12], [5, 43_201], [1, 30]], []],
  ['new run after bad data', [[0, 1], [30, 12], ['unknown', 3], [30, 12], [0, 20]], [43]]
]
['unknown', 'unavailable', 'NaN', Float::INFINITY, 'bad', nil, -0.5].each do |bad|
  scenarios << ["invalid #{bad.inspect}", [[0, 1], [30, 12], [1, 9], [bad, 1], [1, 25]], []]
end
timeout = wait['timeout'].split(':').map(&:to_i).reduce(0) { |n, part| n * 60 + part }
scenarios.each { |name, events, expected| check(simulate(defaults, events, timeout) == expected, name) }
check(simulate(defaults.merge('idle_watts' => 12), [[0, 1], [20, 20], [0, 20]], timeout).empty?, 'reversed thresholds')
daily = defaults.merge('run_seconds' => 60, 'idle_seconds' => 360)
check(simulate(daily, [[0, 1], [30, 65], [1, 240], [20, 80], [1, 365]], timeout) == [746], 'longer pause')
puts "PASS: washer YAML, REST example and #{scenarios.size + 2} timing scenarios, no network"
