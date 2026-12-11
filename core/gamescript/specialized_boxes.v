module gamescript

// Sources: IMessageBox, DesktopBox, EdBox, DocBox, CreditsBox, TutorialBox.
// Layout and timing are game state. Texture creation and glyph measurement are host services.
pub enum SpecialBoxKind {
	desktop
	ending
	document
	credits
	tutorial
}
pub struct CreditLine {
pub:
	center string
	left   string
	right  string
	header bool
}

pub struct SpecialBoxInput {
pub:
	up       bool
	down     bool
	confirm  bool
	cancel   bool
	automash bool
}

pub interface SpecialBoxMetrics {
	// Width includes any resolved controller glyphs and excludes color markup when requested.
	line_width(text string, small_font bool, glyphs bool) int
}

pub struct SpecialBox {
pub mut:
	kind           SpecialBoxKind
	state          MessageBoxState = .closed
	timer          int
	alpha          f32
	lines          []string
	line_widths    []int
	credits        []CreditLine
	start_line     int
	right_aligned  bool
	small_credits  bool
	red_document   bool
	invert_credits bool
}

pub fn new_special_box(kind SpecialBoxKind) SpecialBox {
	return SpecialBox{
		kind:  kind
		state: .opening
	}
}

pub fn (mut b SpecialBox) open() string {
	b.state = .opening
	b.timer = 0
	return match b.kind {
		.desktop { 'pc_messagebox' }
		.document { 'page' }
		else { '' }
	}
}

pub fn (mut b SpecialBox) close() {
	b.state = .closing
	b.timer = 0
}

pub fn (b SpecialBox) is_finished() bool {
	return b.state == .closed
}

pub fn (b SpecialBox) is_ready_for_more_input() bool {
	return false
}

pub fn (mut b SpecialBox) clear_text() {
	b.lines.clear()
	b.line_widths.clear()
	b.credits.clear()
}

pub fn (mut b SpecialBox) setup_number(_id int, _digits int) ! {
	return error('number input unsupported for specialized message boxes')
}

pub fn parse_credit_lines(text string) []CreditLine {
	mut out := []CreditLine{}
	for raw in text.replace('\\n', '\n').split('\n') {
		mut line := raw
		mut header := line.starts_with('\\h')
		if header { line = line[2..] }
		mut left := ''
		mut right := ''
		mut center := ''
		if line.starts_with('\\l') {
			line = line[2..]
			if idx := line.index('\\r') {
				left = line[..idx]
				right = line[idx + 2..]
			} else {
				left = line
			}
		} else {
			center = line
		}
		header = header || (center == '' && left == '' && right == '')
		out << CreditLine{
			center: center
			left:   left
			right:  right
			header: header
		}
	}
	return out
}

pub fn (mut b SpecialBox) feed(text string, player_name string, vars VariableManager, metrics SpecialBoxMetrics) {
	if b.kind == .credits {
		b.credits = parse_credit_lines(text)
		return
	}
	mut value := text.replace('\\n', '\n').replace('\\p', player_name)
	if b.kind == .ending { value = replace_variable_markup(value, vars) }
	width := match b.kind {
		.document { 184 }
		.tutorial { 272 }
		else { 608 }
	}

	b.lines = wrap_special_text(value, width, b.kind in [.document, .tutorial], metrics)
	b.line_widths.clear()
	for n, line in b.lines {
		mut plain := line
		if b.kind == .ending {
			for c in 0 .. 8 {
				plain = plain.replace('\\c[${c}]', '')
			}
		}
		b.line_widths << metrics.line_width(plain, b.kind == .document
			|| (b.kind == .tutorial && n > 0), b.kind == .tutorial)
	}
	// Reset for newly supplied text, avoiding invalid scroll state on reused boxes.
	b.start_line = 0
}

fn (b SpecialBox) transition_frames() int {
	return match b.kind {
		.desktop { 2 }
		.ending { 13 }
		.document { 10 }
		.credits { 51 }
		.tutorial { 30 }
	}
}

pub fn (mut b SpecialBox) tick(i SpecialBoxInput) {
	match b.state {
		.opening, .closing {
			b.timer++
			n := b.transition_frames()
			x := f32(b.timer) / f32(n)
			b.alpha = if b.state == .opening { x } else { 1 - x }
			if b.timer >= n {
				b.alpha = if b.state == .opening { f32(1) } else { f32(0) }
				b.state = if b.state == .opening {
					MessageBoxState.opened
				} else {
					MessageBoxState.closed
				}
				b.timer = 0
			}
		}
		.opened {
			if b.kind == .credits {
				b.timer++
				if b.timer > (if b.small_credits {
					250
				} else {
					150
				}) {
					b.close()
				}
				return
			}
			if b.kind == .document {
				if i.up && b.start_line > 0 {
					b.start_line--
				} else if i.down && b.start_line + 11 < b.lines.len {
					b.start_line++
				}
			}
			if i.confirm || i.cancel || i.automash { b.close() }
		}
		.closed {}
	}
}

pub fn (b SpecialBox) visible_document_lines() []string {
	start := if b.start_line < 0 {
		0
	} else if b.start_line > b.lines.len {
		b.lines.len
	} else {
		b.start_line
	}
	end := if start + 11 < b.lines.len { start + 11 } else { b.lines.len }
	return b.lines[start..end].clone()
}

pub fn (b SpecialBox) tutorial_line_height(lang string) int {
	if b.right_aligned { return 15 }
	return if lang in ['ko', 'ja', 'zh_cn', 'zh_cht'] { 17 } else { 13 }
}

pub fn (b SpecialBox) tutorial_line_position(index int, lang string, keyboard bool) !Vec2 {
	if index < 0 || index >= b.line_widths.len || index >= b.lines.len {
		return error('invalid tutorial line')
	}
	mut x := 160 - b.line_widths[index] / 2
	if index == 0 {
		x -= 2
	} else if b.right_aligned {
		x = 220 - b.line_widths[index]
		if keyboard && !b.lines[index].contains('@MOVEMOUSE') && b.lines[index].contains('@MOVE') {
			x += 96
		}
	}
	return Vec2{x, 20 + index * b.tutorial_line_height(lang)}
}

pub fn (b SpecialBox) credit_top() int {
	mut height := 0
	for line in b.credits {
		height += if line.header { 18 } else { 24 }
	}
	return (if b.small_credits {
		240
	} else {
		120
	}) - height / 2
}

// Preserve explicit newlines, wrap at spaces and split long words at Unicode boundaries.
// Controller glyph tokens are measured atomically by the host, not expanded into physical keys.
// The original WordWrap has a few malformed/overwide token edge cases; keep such tokens intact.
pub fn wrap_special_text(text string, width int, small_font bool, metrics SpecialBoxMetrics) []string {
	if text == '' { return [] }
	mut out := []string{}
	for paragraph in text.split('\n') {
		mut line := ''
		words := paragraph.split(' ')
		for index, word in words {
			sep := if index == 0 || line == '' { '' } else { ' ' }
			if metrics.line_width(line + sep + word, small_font, true) <= width {
				line += sep + word
				continue
			}
			if line != '' {
				out << line
				line = ''
			}
			if metrics.line_width(word, small_font, true) <= width || word.starts_with('@') {
				line = word
				continue
			}
			for c in word.runes() {
				v := c.str()
				if line != '' && metrics.line_width(line + v, small_font, true) > width {
					out << line
					line = ''
				}
				line += v
			}
		}
		out << line
	}
	if text.ends_with('\n') && out.len > 0 { out.pop() }
	return out
}

// Pixel positions in the 640x480 credits texture, preserving the original
// normal/small font scales and per-line header spacing.
pub struct CreditDrawLine {
pub:
	left string
	center string
	right string
	header bool
	y int
	scale int
}

pub fn (b SpecialBox) credit_draw_lines() []CreditDrawLine {
	scale := if b.small_credits { 1 } else { 2 }
	mut y := b.credit_top() * scale
	mut result := []CreditDrawLine{cap: b.credits.len}
	for line in b.credits {
		result << CreditDrawLine{
			left: line.left
			center: line.center
			right: line.right
			header: line.header
			y: y
			scale: scale
		}
		y += (if line.header { 18 } else { 24 }) * scale
	}
	return result
}
