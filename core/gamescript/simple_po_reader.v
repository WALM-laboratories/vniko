// Source: src/Util/SimplePOReader.cs
module gamescript

import json
// Returns an error rather than swallowing it in the global Game1 logger.

pub fn parse_po(data string, parse_msg_id bool) !map[string]string {
	lines := data.split_into_lines()
	mut result := map[string]string{}
	mut key := ''
	mut i := 0
	for i < lines.len {
		line := lines[i]
		i++
		if !line.starts_with('msgid ') && !line.starts_with('msgstr ') { continue
		 }
		is_id := line.starts_with('msgid ')
		offset := if is_id { 6 } else { 7 }
		mut val := decode_po_string(line[offset..])!
		for i < lines.len && lines[i].starts_with('"') {
			val += decode_po_string(lines[i])!
			i++
		}
		if is_id {
			if key != '' { return error('line ${i}: missing msgstr') }
			if parse_msg_id && val != '' {
				sep := val.index('=') or { return error('line ${i}: invalid msgid') }
				key = val[..sep]
			} else {
				key = val
			}
		} else if key != '' {
			result[key] = val
			key = ''
		}
	}
	return result
}

fn decode_po_string(value string) !string {
	values := json.decode([]string, '[' + value + ']')!
	if values.len != 1 { return error('expected one quoted string') }
	return values[0]
}
