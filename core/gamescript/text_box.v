module gamescript

// Glyph measurement is supplied by the engine. Positions are in 2x text pixels.
pub interface TextMetrics {
	glyph_width(character rune) int
}

pub struct TextGlyph {
pub:
	character rune
	position  Vec2
	color     GameColor
}

pub struct TextContext {
pub:
	player_name       string
	player_sheet      string
	april_fools       bool
	solstice_complete bool
}

pub struct TextBox {
pub mut:
	style          TextBoxStyle
	area           TextBoxArea = .down
	bounds         Rect        = Rect{8, 168, 304, 64}
	padding        Rect        = Rect{12, 8, 12, 8}
	state          MessageBoxState
	alpha          f32
	transition     int
	speed          f32 = 1
	scroll_timer   f32
	sound_timer    int
	sound_name     string = 'text'
	pause          int
	forced_nod     bool
	nod_timer      int
	nod_index      int
	portrait       string
	lines          []string
	glyphs         []TextGlyph
	pending        []rune
	position       Vec2
	color          GameColor = color_white
	choices        []string
	choice_index   int
	choice_begin   int
	cancel_choice  int = -1
	choices_follow bool
	number_var     int = -1
	digits         []int
	digit_index    int
	cursor_timer   int
	cursor_alpha   f32 = 0.5
}

pub fn new_text_box(style TextBoxStyle, area TextBoxArea) TextBox {
	return TextBox{
		style:  style
		area:   area
		bounds: Rect{8, match area {
			.up { 8 }
			.middle { 80 }
			.down { 168 }
		}, 304, 64}
	}
}

pub fn text_color(code int) GameColor {
	return match code {
		1 { GameColor{255, 64, 64, 255} }
		2 { GameColor{0, 224, 0, 255} }
		3 { GameColor{255, 255, 0, 255} }
		4 { GameColor{64, 64, 255, 255} }
		5 { GameColor{255, 64, 255, 255} }
		6 { GameColor{64, 255, 255, 255} }
		7 { GameColor{128, 128, 128, 255} }
		else { color_white }
	}
}

pub fn replace_variable_markup(text string, vars VariableManager) string {
	mut result := ''
	mut i := 0
	for i < text.len {
		if text[i..].starts_with('\\v[') {
			start := i + 3
			mut end := start
			for end < text.len && text[end] >= `0` && text[end] <= `9` {
				end++
			}
			if end > start && end < text.len && text[end] == `]` {
				result += vars.get_variable(text[start..end].int()).str()
				i = end + 1
				continue
			}
		}
		// Copy a whole UTF-8 span, not an individual byte cast to string.
		mut end := i + 1
		for end < text.len && (text[end] & 0xc0) == 0x80 {
			end++
		}
		result += text[i..end]
		i = end
	}
	return result
}

pub fn (mut b TextBox) set_portrait(name string, ctx TextContext) {
	b.portrait = name.to_lower()
	if b.portrait.starts_with('niko')
		&& ctx.player_sheet in ['niko_gasmask', 'niko_bulb_gasmask', 'en_gasmask', 'en_bulb_gasmask'] {
		b.portrait = 'niko_gasmask'
	}
	if ctx.april_fools && b.portrait.starts_with('niko') { b.portrait = 'af' }
	if ctx.solstice_complete && b.portrait.starts_with('niko') {
		b.portrait = b.portrait.replace('niko', 'en')
	}
}

pub fn (mut b TextBox) feed(text string, ctx TextContext, vars VariableManager) {
	mut s := replace_variable_markup(text.replace('\\\\', '\\').replace('\\n', '\n'), vars).replace('\\p',
		ctx.player_name)
	if b.pending.len == 0 {
		leading := s.starts_with('\n')
		if leading { s = s[1..] }
		if s.starts_with('@') {
			if pos := s.index(' ') {
				b.set_portrait(s[1..pos], ctx)
				s = s[pos + 1..]
			} else {
				b.set_portrait(s[1..], ctx)
				s = ''
			}
		}
		if leading { s = '\n' + s }
		b.sound_name = if b.portrait == 'af' {
			'cat_2'
		} else if s.starts_with('[') {
			'text_robot'
		} else {
			'text'
		}
		b.sound_timer = 4
	}
	b.pending << s.runes()
}

pub fn (b TextBox) rolling() bool {
	return b.pending.len > 0 && !b.forced_nod && b.pause <= 0
}

pub fn (b TextBox) text_area_width() int {
	return b.bounds.w - b.padding.x - b.padding.w - if b.portrait != '' {
		48
	} else {
		0
	}
}

pub fn (mut b TextBox) clear_text() {
	b.position = Vec2{}
	b.pending.clear()
	b.number_var = -1
	b.lines.clear()
	b.glyphs.clear()
	b.portrait = ''
	b.choices_follow = false
	b.color = color_white
}

pub fn (mut b TextBox) open() {
	b.state = .opening
	b.transition = 6 - b.transition
}

pub fn (mut b TextBox) close() {
	b.state = .closing
	b.transition = 0
	b.choices.clear()
	b.choice_begin = 0
	b.choice_index = 0
}

pub fn (mut b TextBox) size_to_text() {
	b.bounds.h = b.padding.y + b.padding.h + 12 * b.lines.len
}

fn (mut b TextBox) newline() {
	b.lines << ''
	b.position.x = 0
	b.position.y += 24
}

fn (mut b TextBox) add_glyph(c rune, metrics TextMetrics) {
	if b.lines.len == 0 { b.lines << '' }
	last := b.lines.len - 1
	b.lines[last] += c.str()
	b.glyphs << TextGlyph{
		character: c
		position:  b.position + Vec2{b.padding.x * 2, b.padding.y * 2}
		color:     b.color
	}
	b.position.x += metrics.glyph_width(c)
}

fn (mut b TextBox) consume_one(ctx TextContext, metrics TextMetrics, automash bool) {
	if b.pending.len == 0 { return }
	if b.lines.len == 0 { b.lines << '' }
	c := b.pending[0]
	b.pending.delete(0)
	if c == `\n` {
		b.newline()
		return
	}
	if c == `\\` {
		if b.pending.len == 0 { return }
		cmd := b.pending[0]
		b.pending.delete(0)
		match cmd {
			`@` {
				mut end := 0
				for end < b.pending.len && b.pending[end] != ` ` {
					end++
				}
				b.set_portrait(b.pending[..end].string(), ctx)
				b.pending.delete_many(0, if end < b.pending.len { end + 1 } else { end })
			}
			`n` {
				b.newline()
			}
			`c` {
				if b.pending.len >= 3 && b.pending[0] == `[` && b.pending[2] == `]`
					&& b.pending[1] >= `0` && b.pending[1] <= `9` {
					b.color = text_color(int(b.pending[1] - `0`))
					b.pending.delete_many(0, 3)
				}
			}
			`>` {
				b.forced_nod = true
			}
			`.`, `|` {
				if !automash {
					b.pause = if cmd == `.` { 10 } else { 40 }
					b.sound_timer = 0
				}
			}
			else {
				b.add_glyph(cmd, metrics)
			}
		}

		return
	}
	if c == ` ` && b.pending.len > 0 {
		mut width := metrics.glyph_width(c)
		mut index := 0
		for index < b.pending.len {
			ch := b.pending[index]
			if ch in [` `, `\n`] { break
			 }
			if ch == `\\` && index + 1 < b.pending.len && b.pending[index + 1] in [`>`, `.`, `|`] {
				index += 2
				continue
			}
			width += metrics.glyph_width(ch)
			index++
		}
		if width + b.position.x > b.text_area_width() * 2 {
			b.newline()
			return
		}
	}
	if b.position.x + metrics.glyph_width(c) > b.text_area_width() * 2 { b.newline() }
	b.add_glyph(c, metrics)
}

pub fn (mut b TextBox) roll_all(ctx TextContext, metrics TextMetrics, automash bool) {
	for b.rolling() {
		b.consume_one(ctx, metrics, automash)
	}
}

pub fn (mut b TextBox) set_choices(choices []string, cancel int, ctx TextContext, vars VariableManager, metrics TextMetrics) {
	b.choices = choices.clone()
	b.cancel_choice = cancel
	b.choice_begin = b.lines.len
	b.choice_index = 0
	prefix := if b.lines.len > 0 { '\n' } else { '' }
	b.feed(prefix + choices.join('\n'), ctx, vars)
	b.roll_all(ctx, metrics, false)
}

pub fn (mut b TextBox) setup_number(id int, digits int, vars VariableManager) ! {
	if digits < 1 || digits > 9 { return error('number input supports 1 to 9 digits') }
	b.number_var = id
	b.digits = []int{len: digits}
	b.digit_index = 0
	mut value := vars.get_variable(id)
	for i := digits - 1; i >= 0; i-- {
		b.digits[i] = value % 10
		value /= 10
	}
}

pub struct TextBoxInput {
pub:
	confirm  bool
	cancel   bool
	automash bool
	up       bool
	down     bool
	left     bool
	right    bool
}

pub struct TextBoxAction {
pub:
	sounds []string
	choice ?int
	number ?int
}

pub fn (mut b TextBox) tick(i TextBoxInput, ctx TextContext, metrics TextMetrics, mut vars VariableManager) TextBoxAction {
	mut sounds := []string{}
	match b.state {
		.opening {
			b.transition++
			b.alpha = f32(b.transition) / 6
			if b.transition >= 6 {
				b.state = .opened
				b.transition = 0
				b.alpha = 1
			}
		}
		.closing {
			b.transition++
			b.alpha = 1 - f32(b.transition) / 6
			if b.transition >= 6 {
				b.state = .closed
				b.transition = 0
				b.alpha = 0
				b.number_var = -1
			}
		}
		.opened {
			b.cursor_timer = (b.cursor_timer + 1) % 32
			delta := 16 - b.cursor_timer
			b.cursor_alpha = 0.5 + f32(if delta < 0 { -delta } else { delta }) / 32
			if b.pause > 0 {
				b.pause--
				if b.pause > 0 { return TextBoxAction{} }
			}
			if b.rolling() {
				if i.confirm || i.cancel || i.automash {
					b.roll_all(ctx, metrics, i.automash)
				} else {
					b.sound_timer++
					if b.sound_timer > 4 {
						b.sound_timer = 0
						if b.sound_name != '' { sounds << b.sound_name }
					}
					b.scroll_timer += b.speed
					for b.scroll_timer >= 1 && b.rolling() {
						b.scroll_timer--
						b.consume_one(ctx, metrics, i.automash)
					}
				}
				return TextBoxAction{
					sounds: sounds
				}
			}
			if b.choices.len > 0 {
				if b.choices.len > 1 {
					if i.up {
						b.choice_index = (b.choice_index + b.choices.len - 1) % b.choices.len
						sounds << 'menu_cursor'
					} else if i.down {
						b.choice_index = (b.choice_index + 1) % b.choices.len
						sounds << 'menu_cursor'
					}
				}
				if (i.cancel && b.cancel_choice > 0) || i.confirm {
					selected := if i.cancel && b.cancel_choice > 0 {
						b.cancel_choice - 1
					} else {
						b.choice_index
					}
					sounds << if i.cancel && b.cancel_choice > 0 {
						'menu_cancel'
					} else {
						'menu_decision'
					}
					b.close()
					return TextBoxAction{
						sounds: sounds
						choice: selected
					}
				}
			} else if b.number_var >= 0 && b.digits.len > 0 {
				if b.digits.len > 1 {
					if i.left {
						b.digit_index = (b.digit_index + b.digits.len - 1) % b.digits.len
						sounds << 'menu_cursor'
					} else if i.right {
						b.digit_index = (b.digit_index + 1) % b.digits.len
						sounds << 'menu_cursor'
					}
				}
				if i.up {
					b.digits[b.digit_index] = (b.digits[b.digit_index] + 1) % 10
					sounds << 'menu_cursor'
				} else if i.down {
					b.digits[b.digit_index] = (b.digits[b.digit_index] + 9) % 10
					sounds << 'menu_cursor'
				}
				if i.confirm {
					mut value := 0
					for digit in b.digits {
						value = value * 10 + digit
					}
					vars.set_variable(b.number_var, value)
					b.close()
					sounds << 'menu_decision'
					return TextBoxAction{
						sounds: sounds
						number: value
					}
				}
			} else {
				if i.confirm || i.cancel || i.automash || b.choices_follow {
					if b.forced_nod {
						b.forced_nod = false
					} else {
						b.close()
					}
				}
				b.nod_timer++
				if b.nod_timer >= 8 {
					b.nod_timer = 0
					b.nod_index = (b.nod_index + 1) % 4
				}
			}
		}
		else {}
	}

	return TextBoxAction{
		sounds: sounds
	}
}
