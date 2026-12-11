module core

// DialogLine is one code101 text command after kernel parsing (plan 5.1):
// the raw RPG Maker string with its control codes and the cleaned text
// that goes on screen. The strings are the real gamedata lines (map2
// has 54 code101 commands, e.g. "@ed [There's a \c[7]TV remote\c[0]
// here.]") — nothing about the text is invented.
pub struct DialogLine {
pub:
	raw  string // verbatim code101 parameter (kept for the runner log)
	text string // control codes stripped (\c[n], \v[n], leading @ed [])
}

// dialog_parse turns one code101 parameter into a DialogLine. It only
// removes markup the data actually carries (@ed prefix, [...] wrapper,
// \c[n] colour switches, \v[n] variable refs, \n newlines); it never
// adds text. The cleaned text is what the renderer draws.
pub fn dialog_parse(raw string) DialogLine {
	mut s := raw
	if s.starts_with('@ed ') {
		s = s[4..]
	}
	if s.starts_with('[') && s.ends_with(']') {
		s = s[1..s.len - 1]
	}
	// strip \c[n] and \v[n] control codes (the actual escape form in
	// the files is backslash-c[n] / backslash-v[n]).
	mut out := []u8{cap: s.len}
	mut i := 0
	for i < s.len {
		ch := s[i]
		if ch == `\\` && i + 1 < s.len {
			nxt := s[i + 1]
			if nxt == `c` || nxt == `v` {
				// skip the escape + letter + optional [n] digits/brackets
				mut j := i + 2
				for j < s.len && (s[j].is_digit() || s[j] == `[` || s[j] == `]`) {
					j++
				}
				i = j
				continue
			}
		}
		out << ch
		i++
	}
	return DialogLine{
		raw:  raw
		text: out.bytestr().replace('\n', ' ')
	}
}

// dialog_wrap wraps cleaned text to `cols` characters per line (word
// wrap on spaces when a space exists in the window; hard wrap
// otherwise). Pure data math — no render. 40 cols = the 576px box at
// 8px cells with 2px slack, the real box width from dialog_box_rect.
pub fn dialog_wrap(text string, cols int) []string {
	if cols <= 0 {
		return []string{}
	}
	words := text.split(' ')
	mut lines := []string{}
	mut cur := ''
	for w in words {
		if cur == '' {
			cur = w
			continue
		}
		if cur.len + 1 + w.len <= cols {
			cur += ' ' + w
		} else {
			lines << cur
			cur = w
		}
	}
	if cur != '' {
		lines << cur
	}
	if lines.len == 0 {
		lines << ''
	}
	return lines
}

// Textbox geometry for the 640x480 viewport (plan 5.1): a 576x96 box
// at the bottom (32px side margins, 16px top margin of the box area),
// 8x16 cell = exactly 72 cols x 6 rows capacity; wrap width 40 cols
// leaves the right third for the glyph(UI) margin. Pure math.
pub struct Textbox {
pub:
	x         int
	y         int
	w         int
	h         int
	cell_w    int
	cell_h    int
	wrap_cols int
}

pub fn textbox_640x480() Textbox {
	return Textbox{
		x:         32
		y:         368
		w:         576
		h:         96
		cell_w:    8
		cell_h:    16
		wrap_cols: 40
	}
}

pub fn dialog_line_count(texts []string) int {
	mut n := 0
	for t in texts {
		n += dialog_wrap(dialog_parse(t).text, 40).len
	}
	return n
}
