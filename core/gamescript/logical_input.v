module gamescript

import math

// InputManager.cs: logical button IDs, radial dead zone, edge/hold state.
// The host maps its physical devices to these IDs; never use XNA enum values as native key codes.
@[json_as_number]
pub enum LogicalButton {
	none                     = 0
	down                     = 2
	left                     = 4
	right                    = 6
	up                       = 8
	ok                       = 11
	cancel                   = 12
	main_menu                = 13
	inventory                = 14
	run                      = 15
	mash_text                = 50
	fullscreen               = 101
	mouse_button             = 200
	move_mouse               = 201
	move                     = 202
	debug_collision          = 1000
	debug_change_map         = 1001
	debug_change_george      = 1003
	debug_end_demo           = 1004
	debug_frame_advance_mode = 1005
	debug_frame_advance      = 1006
}
pub enum LogicalGlyphMode {
	none
	gamepad
	keyboard
}
pub struct LogicalInputFrame {
pub:
	buttons       []LogicalButton
	move_stick    Vec2 // x right, y up, [-100,100]
	mouse_stick   Vec2
	keyboard_used bool
	gamepad_used  bool
	suppress_game bool
	boot_complete bool
}

pub struct LogicalInput {
pub mut:
	move_deadzone    int = 10
	mouse_deadzone   int = 10
	mouse_speed      int = 5
	move_stick       Vec2
	mouse_stick      Vec2
	automash_enabled bool
	glyph_mode       LogicalGlyphMode
	held             map[int]bool
	pressed          map[int]bool
	hold_frames      map[int]int
}

pub fn apply_stick_deadzone(stick Vec2, lower int, upper int) Vec2 {
	if lower < 0 || upper <= lower { return Vec2{} }
	x := f64(stick.x)
	y := f64(stick.y)
	angle := math.atan2(x, y)
	mut magnitude := (math.sqrt(x * x + y * y) - lower) * 100 / (upper - lower)
	if magnitude < 0 {
		magnitude = 0
	} else if magnitude > 100 {
		magnitude = 100
	}
	return Vec2{int(math.sin(angle) * magnitude), int(math.cos(angle) * magnitude)}
}

pub fn (mut s LogicalInput) tick(frame LogicalInputFrame) {
	s.move_stick = if frame.suppress_game {
		Vec2{}
	} else {
		apply_stick_deadzone(frame.move_stick, s.move_deadzone, 90)
	}
	s.mouse_stick =
		apply_stick_deadzone(frame.mouse_stick, s.mouse_deadzone, 90).scale(s.mouse_speed)
	for b in [LogicalButton.none, .down, .left, .right, .up, .ok, .cancel, .main_menu, .inventory,
		.run, .mash_text, .fullscreen, .mouse_button, .move_mouse, .move, .debug_collision,
		.debug_change_map, .debug_change_george, .debug_end_demo, .debug_frame_advance_mode,
		.debug_frame_advance] {
		n := int(b)
		mut down := b in frame.buttons
		if frame.suppress_game && frame.boot_complete && n < 100 {
			down = false
		} else {
			down = down || match b {
				.up { s.move_stick.y > s.move_deadzone }
				.down { s.move_stick.y < -s.move_deadzone }
				.left { s.move_stick.x < -s.move_deadzone }
				.right { s.move_stick.x > s.move_deadzone }
				else { false }
			}
		}
		s.pressed[n] = down && !s.held[n]
		s.held[n] = down
		if down {
			if s.hold_frames[n] < 2147483647 { s.hold_frames[n]++ }
		} else {
			s.hold_frames[n] = 0
		}
	}
	if frame.keyboard_used && !frame.gamepad_used {
		s.glyph_mode = .keyboard
	} else if frame.gamepad_used && !frame.keyboard_used {
		s.glyph_mode = .gamepad
	}
}

pub fn (s LogicalInput) is_pressed(b LogicalButton) bool {
	return s.pressed[int(b)]
}

pub fn (s LogicalInput) is_held(b LogicalButton) bool {
	return s.held[int(b)]
}

pub fn (s LogicalInput) auto_trigger(b LogicalButton, delay int, interval int) bool {
	n := s.hold_frames[int(b)]
	return interval > 0 && n >= delay && n % interval == 0
}

pub fn (s LogicalInput) automashing() bool {
	return s.automash_enabled && s.is_held(.mash_text)
}
