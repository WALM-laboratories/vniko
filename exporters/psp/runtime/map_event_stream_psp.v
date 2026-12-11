module main

import core
import core.gamescript
import os
import x.json2

struct PspMapEventInput {
	file &os.File
mut:
	buffer []u8 = []u8{len: 8192}
	offset int
	count  int
}

fn (mut input PspMapEventInput) next_byte() !u8 {
	if input.offset == input.count {
		input.count = input.file.read(mut input.buffer)!
		input.offset = 0
		if input.count == 0 { return error('unexpected end of map events') }
	}
	value := input.buffer[input.offset]
	input.offset++
	return value
}

fn (mut input PspMapEventInput) next_token_byte() !u8 {
	for {
		value := input.next_byte()!
		if value !in [` `, `\n`, `\r`, `\t`] { return value }
	}
	return error('unexpected end of map events')
}

fn (mut input PspMapEventInput) read_object(mut body []u8) ! {
	body.clear()
	body << u8(`{`)
	mut depth := 1
	mut quoted := false
	mut escaped := false
	for depth > 0 {
		byte := input.next_byte()!
		body << byte
		if quoted {
			if escaped {
				escaped = false
			} else if byte == `\\` {
				escaped = true
			} else if byte == `"` {
				quoted = false
			}
		} else if byte == `"` {
			quoted = true
		} else if byte == `{` {
			depth++
		} else if byte == `}` {
			depth--
		}
	}
}

// Ship the original JSON and feed the same decoder one event at a time.
// The temporary source scales with the largest event, not the whole map.
fn psp_stream_map_events(path string) !gamescript.MapEvents {
	mut file := os.open(path)!
	defer { file.close() }
	mut input := PspMapEventInput{file: &file}
	if input.next_token_byte()! != `{` || input.next_token_byte()! != `"` {
		return error('invalid map event document ${path}')
	}
	for expected in 'events"' {
		if input.next_byte()! != expected { return error('missing events array ${path}') }
	}
	if input.next_token_byte()! != `:` || input.next_token_byte()! != `[` {
		return error('missing events array ${path}')
	}
	mut body := []u8{cap: 2048}
	mut events := []gamescript.Event{}
	mut next := input.next_token_byte()!
	for next != `]` {
		if next != `{` { return error('invalid map event object ${path}') }
		input.read_object(mut body)!
		raw := body.bytestr()
		event := json2.decode[gamescript.Event](raw) or {
			json2.decode[gamescript.Event](core.jsonutil_strip_trailing_commas(raw))!
		}
		events << event
		next = input.next_token_byte()!
		if next == `,` {
			next = input.next_token_byte()!
		} else if next != `]` {
			return error('missing map event separator ${path}')
		}
	}
	if input.next_token_byte()! != `}` { return error('invalid map event document ${path}') }
	return gamescript.MapEvents{events: events}
}
