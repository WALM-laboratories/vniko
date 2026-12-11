module gamescript

// Source: src/Menus/NameInputMenu.cs; original nine keyboard layouts.
pub enum NameKeyboard {
	upper_case_letters
	lower_case_letters
	hiragana
	katakana
	romaji
	ru_upper
	ru_lower
	eu_upper
	eu_lower
}
pub fn name_keyboard_letters(layout NameKeyboard) []string {
	return match layout {
		.upper_case_letters {
			['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'J', 'K', 'L', 'M', 'N', 'O', 'P', 'Q',
				'R', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', ' ', '.', ',', '-', '0', '1', '2',
				'3', '4', '5', '6', '7', '8', '9', '!', '?', '"', "'", '/', '&', '[', ']', '(',
				')']
		}
		.lower_case_letters {
			['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'j', 'k', 'l', 'm', 'n', 'o', 'p', 'q',
				'r', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z', ' ', '.', ',', '-', '0', '1', '2',
				'3', '4', '5', '6', '7', '8', '9', '!', '?', '"', "'", '/', '&', '[', ']', '(',
				')']
		}
		.hiragana {
			['ー', 'っ', 'ぁ', 'ぱ', 'ば', 'だ', 'ざ', 'が', 'わ', 'ら', 'や', 'ま',
				'は', 'な', 'た', 'さ', 'か', 'あ', '～', 'ゃ', 'ぃ', 'ぴ', 'び', 'ぢ',
				'じ', 'ぎ', ' ', 'り', ' ', 'み', 'ひ', 'に', 'ち', 'し', 'き', 'い',
				'・', 'ゅ', 'ぅ', 'ぷ', 'ぶ', 'づ', 'ず', 'ぐ', 'を', 'る', 'ゆ', 'む',
				'ふ', 'ぬ', 'つ', 'す', 'く', 'う', '＝', 'ょ', 'ぇ', 'ぺ', 'べ', 'で',
				'ぜ', 'げ', ' ', 'れ', ' ', 'め', 'へ', 'ね', 'て', 'せ', 'け', 'え',
				'☆', 'ゎ', 'ぉ', 'ぽ', 'ぼ', 'ど', 'ぞ', 'ご', 'ん', 'ろ', 'よ', 'も',
				'ほ', 'の', 'と', 'そ', 'こ', 'お']
		}
		.katakana {
			['ー', 'ッ', 'ァ', 'パ', 'バ', 'ダ', 'ザ', 'ガ', 'ワ', 'ラ', 'ヤ', 'マ',
				'ハ', 'ナ', 'タ', 'サ', 'カ', 'ア', '～', 'ャ', 'ィ', 'ピ', 'ビ', 'ヂ',
				'ジ', 'ギ', ' ', 'リ', ' ', 'ミ', 'ヒ', 'ニ', 'チ', 'シ', 'キ', 'イ',
				'・', 'ュ', 'ゥ', 'プ', 'ブ', 'ヅ', 'ズ', 'グ', 'ヲ', 'ル', 'ユ', 'ム',
				'フ', 'ヌ', 'ツ', 'ス', 'ク', 'ウ', '＝', 'ョ', 'ェ', 'ペ', 'ベ', 'デ',
				'ゼ', 'ゲ', ' ', 'レ', ' ', 'メ', 'ヘ', 'ネ', 'テ', 'セ', 'ケ', 'エ',
				'☆', 'ヮ', 'ォ', 'ポ', 'ボ', 'ド', 'ゾ', 'ゴ', 'ン', 'ロ', 'ヨ', 'モ',
				'ホ', 'ノ', 'ト', 'ソ', 'コ', 'オ']
		}
		.romaji {
			['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'a', 'b', 'c', 'd', 'e', 'f', 'g', 'h',
				'i', 'J', 'K', 'L', 'M', 'N', 'O', 'P', 'Q', 'R', 'j', 'k', 'l', 'm', 'n', 'o',
				'p', 'q', 'r', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', ' ', 's', 't', 'u', 'v',
				'w', 'x', 'y', 'z', ' ', '0', '1', '2', '3', '4', '+', '-', '=', '&', '!', '?',
				"'", '"', '.', ',', ':', ';', '\$', '5', '6', '7', '8', '9', '*', '/', '#', '|',
				'[', ']', '(', ')', '<', '>', '{', '}', '@']
		}
		.ru_upper {
			['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'А', 'Б', 'В', 'Г', 'Д', 'Е', 'Ё',
				'Ж', 'З', 'J', 'K', 'L', 'M', 'N', 'O', 'P', 'Q', 'R', 'И', 'Й', 'К', 'Л',
				'М', 'Н', 'О', 'П', 'Р', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', ' ', 'С',
				'Т', 'У', 'Ф', 'Х', 'Ц', 'Ч', 'Ш', ' ', '0', '1', '2', '3', '4', '+', '-',
				'=', '&', 'Щ', 'Ъ', 'Ы', 'Ь', 'Э', 'Ю', 'Я', ' ', ' ', '5', '6', '7', '8',
				'9', '*', '/', '#', '|', '^', '%', '~', ' ', ' ', ' ', ' ', ' ', ' ']
		}
		.ru_lower {
			['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'а', 'б', 'в', 'г', 'д', 'е', 'ё',
				'ж', 'з', 'j', 'k', 'l', 'm', 'n', 'o', 'p', 'q', 'r', 'и', 'й', 'к', 'л',
				'м', 'н', 'о', 'п', 'р', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z', ' ', 'с',
				'т', 'у', 'ф', 'х', 'ц', 'ч', 'ш', ' ', '!', '?', "'", '"', '.', ',', ':',
				';', '\$', 'щ', 'ъ', 'ы', 'ь', 'э', 'ю', 'я', ' ', ' ', '[', ']', '(', ')',
				'<', '>', '{', '}', '@', ' ', ' ', ' ', ' ', ' ', ' ', ' ', ' ', ' ']
		}
		.eu_upper {
			['A', 'B', 'C', 'D', 'E', 'F', 'G', 'H', 'I', 'À', 'Á', 'Â', 'Ã', 'Ä', 'Å', 'Æ',
				'Ç', 'È', 'J', 'K', 'L', 'M', 'N', 'O', 'P', 'Q', 'R', 'É', 'Ê', 'Ë', 'Ì',
				'Í', 'Î', 'Ï', 'Ñ', 'Ò', 'S', 'T', 'U', 'V', 'W', 'X', 'Y', 'Z', ' ', 'Ó',
				'Ô', 'Õ', 'Ö', 'Ù', 'Ú', 'Û', 'Ü', 'Ý', '0', '1', '2', '3', '4', '+', '-',
				'=', '&', '!', '?', "'", '"', '.', ',', ':', ';', '\$', '5', '6', '7', '8', '9',
				'*', '/', '#', '|', '[', ']', '(', ')', '<', '>', '{', '}', '@']
		}
		.eu_lower {
			['a', 'b', 'c', 'd', 'e', 'f', 'g', 'h', 'i', 'à', 'á', 'â', 'ã', 'ä', 'å', 'æ',
				'ç', 'è', 'j', 'k', 'l', 'm', 'n', 'o', 'p', 'q', 'r', 'é', 'ê', 'ë', 'ì',
				'í', 'î', 'ï', 'ñ', 'ò', 's', 't', 'u', 'v', 'w', 'x', 'y', 'z', ' ', 'ó',
				'ô', 'õ', 'ö', 'ù', 'ú', 'û', 'ü', 'ý', '0', '1', '2', '3', '4', '+', '-',
				'=', '&', '¡', '¿', "'", '"', '.', ',', ':', ';', '\$', '5', '6', '7', '8', '9',
				'*', '/', '#', '|', '[', ']', '(', ')', '<', '>', '{', '}', '@']
		}
	}
}

pub struct NameInputAction {
pub mut:
	sounds    []string
	submitted bool
	password  bool
	value     string
}

pub struct NameInputMenu {
pub mut:
	state        MenuState
	opacity      int
	cursor_timer int
	cursor_alpha f32 = 0.5
	cursor       Vec2
	width        int = 10
	layout       NameKeyboard
	letters      []string
	value        string
	password     bool
}

pub fn new_name_input_menu(lang string) NameInputMenu {
	layout := match lang {
		'ja' { NameKeyboard.romaji }
		'ru' { .ru_upper }
		'es', 'fr', 'it', 'pt_br' { .eu_upper }
		else { .upper_case_letters }
	}

	letters := name_keyboard_letters(layout)
	return NameInputMenu{
		layout:  layout
		letters: letters
		width:   letters.len / 5
	}
}

pub fn (mut m NameInputMenu) open(previous string, password bool) {
	m.password = password
	m.value = if password { '' } else { previous }
	m.state = .opening
	m.opacity = 0
	m.cursor_alpha = 0.5
}

fn (m NameInputMenu) next_layout() NameKeyboard {
	return match m.layout {
		.upper_case_letters { .lower_case_letters }
		.lower_case_letters { .upper_case_letters }
		.romaji { .hiragana }
		.hiragana { .katakana }
		.katakana { .romaji }
		.ru_upper { .ru_lower }
		.ru_lower { .ru_upper }
		.eu_upper { .eu_lower }
		.eu_lower { .eu_upper }
	}
}

pub fn (m NameInputMenu) switch_label() string {
	return match m.next_layout() {
		.lower_case_letters, .ru_lower, .eu_lower { 'name_input_lower' }
		.hiragana { 'name_input_hiragana' }
		.katakana { 'name_input_katakana' }
		.romaji { 'name_input_romaji' }
		else { 'name_input_upper' }
	}
}

fn name_repeat(input LogicalInput, b LogicalButton, opposite LogicalButton) bool {
	return input.is_pressed(b) || (input.auto_trigger(b, 20, 4) && !input.is_held(opposite))
}

pub fn (mut m NameInputMenu) tick(input LogicalInput) NameInputAction {
	mut action := NameInputAction{}
	match m.state {
		.opening {
			m.opacity += 30
			if m.opacity >= 255 {
				m.opacity = 255
				m.state = .open
			}
		}
		.closing {
			m.opacity -= 30
			if m.opacity <= 0 {
				m.opacity = 0
				m.state = .closed
			}
		}
		.open {
			if m.width <= 0 || m.letters.len != m.width * 5 { return action }
			m.cursor_timer = (m.cursor_timer + 1) % 32
			v := 16 - m.cursor_timer
			m.cursor_alpha = 0.5 + f32(if v < 0 { -v } else { v }) / 32
			old := m.cursor
			row_width := if m.cursor.y < 5 { m.width } else { 2 }
			if name_repeat(input, .right, .left) {
				m.cursor.x = (m.cursor.x + 1) % row_width
			} else if name_repeat(input, .left, .right) {
				m.cursor.x = (m.cursor.x + row_width - 1) % row_width
			}
			if name_repeat(input, .up, .down) {
				if m.cursor.y == 5 && m.cursor.x > 0 { m.cursor.x = m.width - 1 }
				if m.cursor.y > 0 { m.cursor.y-- }
			} else if name_repeat(input, .down, .up) {
				if m.cursor.y < 5 {
					m.cursor.y++
					if m.cursor.y == 5 { m.cursor.x = if m.cursor.x >= m.width / 2 { 1 } else { 0 }
					 }
				}
			}
			if old != m.cursor { action.sounds << 'menu_cursor' }
			if input.is_pressed(.ok) {
				if m.cursor.y == 5 {
					if m.cursor.x == 0 {
						m.layout = m.next_layout()
						m.letters = name_keyboard_letters(m.layout)
						action.sounds << 'menu_decision'
					} else if m.value.len > 0 {
						action.submitted = true
						action.password = m.password
						action.value = m.value
						action.sounds << 'menu_decision'
						m.state = .closing
						m.opacity = 255
					}
				} else if m.value.runes().len >= 16 {
					action.sounds << 'menu_buzzer'
				} else {
					index := m.cursor.x + m.cursor.y * m.width
					if index >= 0 && index < m.letters.len {
						m.value += m.letters[index]
						action.sounds << 'menu_decision'
					}
				}
			} else if input.is_pressed(.cancel) && m.value.len > 0 {
				runes := m.value.runes()
				m.value = runes[..runes.len - 1].string()
				action.sounds << 'menu_cancel'
			}
		}
		else {}
	}

	return action
}
