module gamescript

pub struct DocumentLine {
pub mut:
	letters []DocumentLetter
}

pub fn (l DocumentLine) text() string {
	return l.letters.map(it.display).join('')
}

pub struct DocumentWindow {
pub mut:
	window TWMWindow
	file   string
	lines  []DocumentLine
	slider SliderControl
}

pub fn document_resource_id(file string) string {
	return if file == 'credits' { 'credits_pc' } else { file }
}

pub fn new_document_window(name string, file string, contents string, code string, metrics TextMetrics, alphabet []rune, mut rng RandomSource) DocumentWindow {
	id := document_resource_id(file)
	text := if id in ['document', 'document_postgame'] {
		contents.replace('{CODE}', code)
	} else {
		contents
	}
	mut w := DocumentWindow{
		window: TWMWindow{
			icon:         'doc'
			title:        name
			content_size: Vec2{450, 232}
			buttons:      [.close, .minimize]
		}
		file:   id
		slider: new_slider_control('', 0, 1, Vec2{432, 2}, 228, true, true)
	}
	w.slider.scroll_zone = Rect{0, 0, 450, 232}
	for raw in text.split('\n') {
		mut letters := []DocumentLetter{}
		mut width := 0
		mut glitched := false
		mut escaped := false
		for c in raw.trim_right('\r').runes() {
			if !escaped && c == `\\` {
				escaped = true
				continue
			}
			if !escaped && c == `[` {
				glitched = true
				continue
			}
			if !escaped && c == `]` {
				glitched = false
				continue
			}
			escaped = false
			letter :=
				new_document_letter(c.str(), metrics.glyph_width(c), glitched, alphabet, mut rng)
			if width + letter.width > 424 && letters.len > 0 {
				mut split := -1
				for i := letters.len - 1; i >= 0; i-- {
					if letters[i].original == ' ' {
						split = i
						break
					}
				}
				if split >= 0 {
					w.lines << DocumentLine{
						letters: letters[..split].clone()
					}
					letters = letters[split + 1..].clone()
					width = 0
					for l in letters {
						width += l.width
					}
				} else {
					w.lines << DocumentLine{
						letters: letters.clone()
					}
					letters.clear()
					width = 0
				}
			}
			letters << letter
			width += letter.width
		}
		w.lines << DocumentLine{
			letters: letters.clone()
		}
	}
	w.slider.active = w.lines.len > 12
	w.slider.max = clamp_int(w.lines.len - 12, 0, 2147483647)
	return w
}

pub fn (mut w DocumentWindow) tick(alphabet []rune, mut rng RandomSource) {
	for mut line in w.lines {
		for mut letter in line.letters {
			letter.tick(alphabet, mut rng)
		}
	}
}

pub fn (w DocumentWindow) visible_lines() []DocumentLine {
	start := clamp_int(w.slider.value, 0, w.lines.len)
	end := clamp_int(start + 12, start, w.lines.len)
	return w.lines[start..end].clone()
}
