module gamescript

import json

// InputMapping.cs: validation and defaults. Symbolic native bindings, NOT XNA numeric enums.
// A new host format is deliberate; original input_mapping.dat needs a separate importer.
pub struct InputMapping {
pub mut:
	gamepad        map[string]string
	keyboard       map[string]string
	move_deadzone  int = 10
	mouse_deadzone int = 10
	mouse_speed    int = 5
}

pub fn default_input_mapping() InputMapping {
	return InputMapping{
		gamepad:  {
			'ok':           'a'
			'cancel':       'b'
			'mash_text':    'left_trigger'
			'main_menu':    'start'
			'inventory':    'y'
			'left':         'dpad_left'
			'up':           'dpad_up'
			'right':        'dpad_right'
			'down':         'dpad_down'
			'run':          'x'
			'mouse_button': 'right_trigger'
			'move_mouse':   'right_stick'
			'move':         'left_stick'
		}
		keyboard: {
			'ok':         'z'
			'cancel':     'x'
			'mash_text':  'c'
			'main_menu':  'a'
			'inventory':  's'
			'left':       'left'
			'up':         'up'
			'right':      'right'
			'down':       'down'
			'run':        'left_shift'
			'fullscreen': 'f'
		}
	}
}

pub fn (m InputMapping) validate() bool {
	return m.gamepad.len >= 13 && m.keyboard.len >= 11 && m.move_deadzone >= 0
		&& m.move_deadzone <= 50 && m.mouse_deadzone >= 0 && m.mouse_deadzone <= 50
		&& m.mouse_speed >= 2 && m.mouse_speed <= 8
}

pub fn decode_portable_input_mapping(text string) !InputMapping {
	m := json.decode(InputMapping, text)!
	if !m.validate() { return error('invalid portable input mapping') }
	return m
}

pub fn (m InputMapping) portable_save_request() !SaveRequest {
	if !m.validate() { return error('invalid portable input mapping') }
	return new_save_request('input_mapping_v.json', json.encode(m), true)
}
