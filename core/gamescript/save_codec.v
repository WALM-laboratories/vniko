module gamescript

import json

// V 0.5.2 decodes recursive optional pointers unsafely. Store the child JSON
// object as a raw string internally and emit an object on the legacy wire.
fn inner_runner_payload(value string) !string {
	if value == '' || value == 'null' { return 'null' }
	mut raw := value
	if raw.starts_with('"') {
		a := json.decode([]string, '[' + raw + ']')!
		raw = a[0]
	}
	data := json.decode(EventRunnerData, raw)!
	return encode_event_runner_data(data)
}

pub fn encode_event_runner_data(data EventRunnerData) !string {
	mut encoded := json.encode(data)
	if child := data.inner_runner {
		raw := inner_runner_payload(child)!
		encoded = encoded.replace_once('"innerRunner":' + json.encode(child),
			'"innerRunner":' + raw)
	}
	return encoded
}

pub fn decode_save_data(text string) !SaveData {
	return json.decode(SaveData, text)
}

pub fn encode_save_data(data SaveData) !string {
	mut encoded := json.encode(data)
	if m := data.tile_map_save_data {
		if r := m.main_event_runner_data {
			encoded = encoded.replace_once('"mainEventRunnerData":' + json.encode(r),

				'"mainEventRunnerData":' + encode_event_runner_data(r)!)
		}
	}
	return encoded
}
