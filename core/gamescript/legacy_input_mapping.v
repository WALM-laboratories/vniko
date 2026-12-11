module gamescript

import json

// Newtonsoft.Json writes enum dictionary keys as names and values as integers.
struct LegacyInputMapping {
	gamepad        map[string]int @[json: 'GamepadButtonMap']
	keyboard       map[string]int @[json: 'KeyboardButtonMap']
	move_deadzone  int = 10            @[json: 'MoveStickDeadZone']
	mouse_deadzone int = 10            @[json: 'MouseStickDeadZone']
	mouse_speed    int = 5            @[json: 'MouseSpeed']
}

fn legacy_key(code int) string {
	if code >= 65 && code <= 90 { return rune(code + 32).str() }
	if code >= 48 && code <= 57 { return rune(code).str() }
	if code >= 96 && code <= 105 { return 'kp_${code - 96}' }
	if code >= 112 && code <= 123 { return 'f${code - 111}' }
	return match code {
		8 { 'backspace' }
		9 { 'tab' }
		13 { 'return' }
		27 { 'escape' }
		32 { 'space' }
		33 { 'page_up' }
		34 { 'page_down' }
		35 { 'end' }
		36 { 'home' }
		37 { 'left' }
		38 { 'up' }
		39 { 'right' }
		40 { 'down' }
		45 { 'insert' }
		46 { 'delete' }
		106 { 'kp_multiply' }
		107 { 'kp_plus' }
		109 { 'kp_minus' }
		110 { 'kp_period' }
		111 { 'kp_divide' }
		160 { 'left_shift' }
		161 { 'right_shift' }
		162 { 'left_control' }
		163 { 'right_control' }
		164 { 'left_alt' }
		165 { 'right_alt' }
		186 { 'semicolon' }
		187 { 'equals' }
		188 { 'comma' }
		189 { 'minus' }
		190 { 'period' }
		191 { 'slash' }
		192 { 'grave' }
		219 { 'left_bracket' }
		220 { 'backslash' }
		221 { 'right_bracket' }
		222 { 'apostrophe' }
		else { '' }
	}
}

fn legacy_pad(code int) string {
	return match code {
		1 { 'dpad_up' }
		2 { 'dpad_down' }
		4 { 'dpad_left' }
		8 { 'dpad_right' }
		16 { 'start' }
		32 { 'back' }
		64 { 'left_stick' }
		128 { 'right_stick' }
		256 { 'left_shoulder' }
		512 { 'right_shoulder' }
		4096 { 'a' }
		8192 { 'b' }
		16384 { 'x' }
		32768 { 'y' }
		4194304 { 'right_trigger' }
		8388608 { 'left_trigger' }
		else { '' }
	}
}

fn legacy_action(key string) string {
	return match key {
		'OK', '11' { 'ok' }
		'Cancel', '12' { 'cancel' }
		'Left', '4' { 'left' }
		'Up', '8' { 'up' }
		'Right', '6' { 'right' }
		'Down', '2' { 'down' }
		'Run', '15' { 'run' }
		'Inventory', '14' { 'inventory' }
		'MainMenu', '13' { 'main_menu' }
		'MashText', '50' { 'mash_text' }
		'FullScreen', '101' { 'fullscreen' }
		'MouseButton', '200' { 'mouse_button' }
		'MoveMouse', '201' { 'move_mouse' }
		'Move', '202' { 'move' }
		else { '' }
	}
}

pub fn decode_legacy_input_mapping(text string) !InputMapping {
	raw := json.decode(LegacyInputMapping, text)!
	mut result := InputMapping{
		move_deadzone:  raw.move_deadzone
		mouse_deadzone: raw.mouse_deadzone
		mouse_speed:    raw.mouse_speed
	}
	for key, value in raw.keyboard {
		action := legacy_action(key)
		if action in control_keyboard_actions { result.keyboard[action] = legacy_key(value) }
	}
	for key, value in raw.gamepad {
		action := legacy_action(key)
		if action in control_gamepad_actions || action in ['up', 'down', 'left', 'right'] {
			result.gamepad[action] = legacy_pad(value)
		}
	}
	if !result.validate() || !result.control_keys_valid() {
		return error('unsupported or invalid original input_mapping.dat')
	}
	return result
}
