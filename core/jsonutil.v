module core

// json_strip_trailing_commas removes commas that appear immediately before
// a closing '}' or ']' OUTSIDE quoted strings. The shipped gamedata json
// files (oneshot_minimap_nodes.json, oneshot_flag_names.json,
// oneshot_items.json) carry trailing commas in that exact shape; the
// kernel owns this small normalisation so every data-file parser
// (minimap 5.4, save/flags 5.5) reads the same real text the exporter
// handed it through the Fs seam. No filesystem access here — pure text
// in, text out. Quoted strings are preserved byte-for-byte, including
// escaped quotes.
pub fn jsonutil_strip_trailing_commas(text string) string {
	mut bytes := []u8{cap: text.len}
	mut quoted := false
	mut escaped := false
	mut i := 0
	for i < text.len {
		b := text[i]
		if quoted {
			bytes << b
			if escaped {
				escaped = false
			} else if b == `\\` {
				escaped = true
			} else if b == `"` {
				quoted = false
			}
			i++
			continue
		}
		if b == `"` {
			quoted = true
			bytes << b
			i++
			continue
		}
		if b == `,` {
			mut next := i + 1
			for next < text.len && text[next] in [` `, `\t`, `\r`, `\n`] {
				next++
			}
			if next < text.len && text[next] in [`}`, `]`] {
				i++
				continue
			}
		}
		bytes << b
		i++
	}
	return bytes.bytestr()
}
