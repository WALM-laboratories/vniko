module gamescript

// ControlsWindow.cs and InputManager.cs. Original display order and capture timing.
pub const control_keyboard_actions = ['up', 'down', 'left', 'right', 'ok', 'cancel', 'main_menu',
	'inventory', 'run', 'mash_text', 'fullscreen']
pub const control_gamepad_actions = ['mouse_button', 'move_mouse', 'move', 'ok', 'cancel',
	'main_menu', 'inventory', 'run', 'mash_text']
pub const control_pad_buttons = ['a', 'b', 'x', 'y', 'left_trigger', 'left_shoulder', 'right_trigger',
	'right_shoulder', 'start', 'back']
pub const control_keyboard_keys = [
	'backspace',
	'tab',
	'return',
	'escape',
	'space',
	'page_up',
	'page_down',
	'end',
	'home',
	'left',
	'up',
	'right',
	'down',
	'insert',
	'delete',
	'a',
	'b',
	'c',
	'd',
	'e',
	'f',
	'g',
	'h',
	'i',
	'j',
	'k',
	'l',
	'm',
	'n',
	'o',
	'p',
	'q',
	'r',
	's',
	't',
	'u',
	'v',
	'w',
	'x',
	'y',
	'z',
	'0',
	'1',
	'2',
	'3',
	'4',
	'5',
	'6',
	'7',
	'8',
	'9',
	'kp_0',
	'kp_1',
	'kp_2',
	'kp_3',
	'kp_4',
	'kp_5',
	'kp_6',
	'kp_7',
	'kp_8',
	'kp_9',
	'kp_multiply',
	'kp_plus',
	'kp_minus',
	'kp_period',
	'kp_divide',
	'f1',
	'f2',
	'f3',
	'f4',
	'f5',
	'f6',
	'f7',
	'f8',
	'f9',
	'f10',
	'f11',
	'f12',
	'left_shift',
	'right_shift',
	'left_control',
	'right_control',
	'left_alt',
	'right_alt',
	'semicolon',
	'equals',
	'comma',
	'minus',
	'period',
	'grave',
	'left_bracket',
	'backslash',
	'right_bracket',
	'apostrophe',
	'slash',
]

pub fn control_key_glyph(key string) string {
	return match key {
		'backspace' { 'key_backspace' }
		'tab' { 'key_tab' }
		'return' { 'key_enter' }
		'escape' { 'key_escape' }
		'space' { 'key_space' }
		'page_up' { 'key_pageup' }
		'page_down' { 'key_pagedown' }
		'end' { 'key_end' }
		'home' { 'key_home' }
		'left' { 'key_left' }
		'up' { 'key_up' }
		'right' { 'key_right' }
		'down' { 'key_down' }
		'insert' { 'key_insert' }
		'delete' { 'key_delete' }
		'a' { 'key_a' }
		'b' { 'key_b' }
		'c' { 'key_c' }
		'd' { 'key_d' }
		'e' { 'key_e' }
		'f' { 'key_f' }
		'g' { 'key_g' }
		'h' { 'key_h' }
		'i' { 'key_i' }
		'j' { 'key_j' }
		'k' { 'key_k' }
		'l' { 'key_l' }
		'm' { 'key_m' }
		'n' { 'key_n' }
		'o' { 'key_o' }
		'p' { 'key_p' }
		'q' { 'key_q' }
		'r' { 'key_r' }
		's' { 'key_s' }
		't' { 'key_t' }
		'u' { 'key_u' }
		'v' { 'key_v' }
		'w' { 'key_w' }
		'x' { 'key_x' }
		'y' { 'key_y' }
		'z' { 'key_z' }
		'0', 'kp_0' { 'key_0' }
		'1', 'kp_1' { 'key_1' }
		'2', 'kp_2' { 'key_2' }
		'3', 'kp_3' { 'key_3' }
		'4', 'kp_4' { 'key_4' }
		'5', 'kp_5' { 'key_5' }
		'6', 'kp_6' { 'key_6' }
		'7', 'kp_7' { 'key_7' }
		'8', 'kp_8' { 'key_8' }
		'9', 'kp_9' { 'key_9' }
		'kp_multiply' { 'key_multiply' }
		'kp_plus' { 'key_plus' }
		'kp_minus', 'minus' { 'key_minus' }
		'kp_period', 'period' { 'key_period' }
		'kp_divide', 'slash' { 'key_forwardslash' }
		'f1' { 'key_f1' }
		'f2' { 'key_f2' }
		'f3' { 'key_f3' }
		'f4' { 'key_f4' }
		'f5' { 'key_f5' }
		'f6' { 'key_f6' }
		'f7' { 'key_f7' }
		'f8' { 'key_f8' }
		'f9' { 'key_f9' }
		'f10' { 'key_f10' }
		'f11' { 'key_f11' }
		'f12' { 'key_f12' }
		'left_shift', 'right_shift' { 'key_shift' }
		'left_control', 'right_control' { 'key_control' }
		'left_alt', 'right_alt' { 'key_alt' }
		'semicolon' { 'key_semicolon' }
		'equals' { 'key_equals' }
		'comma' { 'key_comma' }
		'grave' { 'key_tilde' }
		'left_bracket' { 'key_opensquarebracket' }
		'backslash' { 'key_backslash' }
		'right_bracket' { 'key_closesquarebracket' }
		'apostrophe' { 'key_apostrophe' }
		else { '' }
	}
}

pub fn control_pad_glyph(button string) string {
	return match button {
		'left_trigger' { 'pad_ltrigger' }
		'right_trigger' { 'pad_rtrigger' }
		'left_shoulder' { 'pad_lbutton' }
		'right_shoulder' { 'pad_rbutton' }
		'left_stick' { 'pad_lstick' }
		'right_stick' { 'pad_rstick' }
		'start' { 'pad_burger' }
		'back' { 'pad_back' }
		'a', 'b', 'x', 'y' { 'pad_' + button }
		else { 'pad_unknown' }
	}
}

pub fn control_key_equal(a string, b string) bool {
	glyph := control_key_glyph(a)
	return a == b || (glyph != '' && glyph == control_key_glyph(b))
}

pub fn (m InputMapping) control_keys_valid() bool {
	for action in control_keyboard_actions {
		if control_key_glyph(m.keyboard[action]) == '' { return false }
	}
	for action in control_gamepad_actions {
		value := m.gamepad[action]
		if action in ['move', 'move_mouse'] {
			if value !in ['left_stick', 'right_stick'] { return false }
		} else if value !in control_pad_buttons {
			return false
		}
	}
	for dir in ['up', 'down', 'left', 'right'] {
		if m.gamepad[dir] != 'dpad_' + dir { return false }
	}
	return true
}

// Original SetKey/SetButton swaps the old mapping into any conflicting action.
pub fn (mut m InputMapping) rebind_control(action string, value string, pad bool) bool {
	if pad {
		if action !in control_gamepad_actions { return false }
		if action in ['move', 'move_mouse'] {
			if value !in ['left_stick', 'right_stick'] { return false }
		} else if value !in control_pad_buttons {
			return false
		}
		old := m.gamepad[action]
		for other in m.gamepad.keys() {
			if m.gamepad[other] == value { m.gamepad[other] = old }
		}
		m.gamepad[action] = value
	} else {
		if action !in control_keyboard_actions || control_key_glyph(value) == '' { return false }
		old := m.keyboard[action]
		for other in m.keyboard.keys() {
			if control_key_equal(m.keyboard[other], value) { m.keyboard[other] = old }
		}
		m.keyboard[action] = value
	}
	return true
}

pub struct ControlCapture {
pub mut:
	action string
	pad    bool
	frames int
}

pub struct ControlCaptureResult {
pub:
	finished bool
	value    string
}

pub fn (mut c ControlCapture) tick(keys []string, buttons []string, left Vec2, right Vec2) ControlCaptureResult {
	c.frames++
	if c.frames >= 600 { return ControlCaptureResult{
			finished: true
		} }
	stick := c.pad && c.action in ['move', 'move_mouse']
	if c.frames <= if stick {
		30
	} else {
		10
	} {
		return ControlCaptureResult{}
	}
	if stick {
		if left.x > 50 || left.x < -50 || left.y > 50 || left.y < -50 {
			return ControlCaptureResult{
				finished: true
				value:    'left_stick'
			}
		}
		if right.x > 50 || right.x < -50 || right.y > 50 || right.y < -50 {
			return ControlCaptureResult{
				finished: true
				value:    'right_stick'
			}
		}
	} else {
		allowed := if c.pad { control_pad_buttons } else { control_keyboard_keys }
		pressed := if c.pad { buttons } else { keys }
		for value in allowed {
			if value in pressed { return ControlCaptureResult{
					finished: true
					value:    value
				} }
		}
	}
	return ControlCaptureResult{}
}

// Original MouseCursorManager.Update rounds each component away from zero.
fn control_cursor_component(value int) int {
	return if value > 0 {
		(value + 99) / 100
	} else if value < 0 {
		(value - 99) / 100
	} else {
		0
	}
}

pub fn control_cursor_delta(scaled Vec2) Vec2 {
	return Vec2{control_cursor_component(scaled.x), control_cursor_component(-scaled.y)}
}
