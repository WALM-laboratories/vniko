module main

import core.gamescript
import math

fn C.SDL_InitSubSystem(flags u32) int
fn C.SDL_NumJoysticks() int
fn C.SDL_IsGameController(index int) int
fn C.SDL_GameControllerOpen(index int) voidptr
fn C.SDL_GameControllerClose(controller voidptr)
fn C.SDL_GameControllerGetAttached(controller voidptr) int
fn C.SDL_GameControllerGetButton(controller voidptr, button int) u8
fn C.SDL_GameControllerGetAxis(controller voidptr, axis int) i16
fn C.SDL_GameControllerRumble(controller voidptr, low u16, high u16, duration_ms u32) int
fn C.SDL_GetWindowFlags(window voidptr) u32

// SDL scancodes, not XNA key IDs. All keys from the original key_glyph_map.
const control_scancodes = {
	'backspace':     42
	'tab':           43
	'return':        40
	'escape':        41
	'space':         44
	'page_up':       75
	'page_down':     78
	'end':           77
	'home':          74
	'left':          80
	'up':            82
	'right':         79
	'down':          81
	'insert':        73
	'delete':        76
	'a':             4
	'b':             5
	'c':             6
	'd':             7
	'e':             8
	'f':             9
	'g':             10
	'h':             11
	'i':             12
	'j':             13
	'k':             14
	'l':             15
	'm':             16
	'n':             17
	'o':             18
	'p':             19
	'q':             20
	'r':             21
	's':             22
	't':             23
	'u':             24
	'v':             25
	'w':             26
	'x':             27
	'y':             28
	'z':             29
	'0':             39
	'1':             30
	'2':             31
	'3':             32
	'4':             33
	'5':             34
	'6':             35
	'7':             36
	'8':             37
	'9':             38
	'kp_0':          98
	'kp_1':          89
	'kp_2':          90
	'kp_3':          91
	'kp_4':          92
	'kp_5':          93
	'kp_6':          94
	'kp_7':          95
	'kp_8':          96
	'kp_9':          97
	'kp_multiply':   85
	'kp_plus':       87
	'kp_minus':      86
	'kp_period':     99
	'kp_divide':     84
	'f1':            58
	'f2':            59
	'f3':            60
	'f4':            61
	'f5':            62
	'f6':            63
	'f7':            64
	'f8':            65
	'f9':            66
	'f10':           67
	'f11':           68
	'f12':           69
	'left_shift':    225
	'right_shift':   229
	'left_control':  224
	'right_control': 228
	'left_alt':      226
	'right_alt':     230
	'semicolon':     51
	'equals':        46
	'comma':         54
	'minus':         45
	'period':        55
	'grave':         53
	'left_bracket':  47
	'backslash':     49
	'right_bracket': 48
	'apostrophe':    52
	'slash':         56
}

const control_pad_indices = {
	'a':              0
	'b':              1
	'x':              2
	'y':              3
	'back':           4
	'start':          6
	'left_shoulder':  9
	'right_shoulder': 10
	'dpad_up':        11
	'dpad_down':      12
	'dpad_left':      13
	'dpad_right':     14
}

struct NativeControls {
mut:
	controller      voidptr
	available       bool
	poll_delay      int
	virtual_pointer gamescript.Vec2
	pointer_ready   bool
	last_mouse      gamescript.Vec2
	last_pad_click  bool
	capture_latch   bool
}

struct PhysicalControls {
	keys    []string
	buttons []string
	left    gamescript.Vec2
	right   gamescript.Vec2
}

fn (mut n NativeControls) close() {
	if n.controller != 0 {
		C.SDL_GameControllerClose(n.controller)
		n.controller = unsafe { nil }
	}
}

fn (mut n NativeControls) sample() PhysicalControls {
	mut keyboard := []string{}
	mut count := 0
	keys := C.SDL_GetKeyboardState(&count)
	for key in gamescript.control_keyboard_keys {
		code := control_scancodes[key]
		if code > 0 && code < count && unsafe { keys[code] != 0 } { keyboard << key }
	}
	if n.controller != 0 && C.SDL_GameControllerGetAttached(n.controller) == 0 { n.close() }
	if n.available && n.controller == 0 {
		if n.poll_delay <= 0 {
			for i in 0 .. math.max(0, C.SDL_NumJoysticks()) {
				if C.SDL_IsGameController(i) != 0 {
					n.controller = C.SDL_GameControllerOpen(i)
					if n.controller != 0 { break
					 }
				}
			}
			n.poll_delay = 60
		} else {
			n.poll_delay--
		}
	}
	if n.controller == 0 { return PhysicalControls{
			keys: keyboard
		} }
	mut buttons := []string{}
	for name, index in control_pad_indices {
		if C.SDL_GameControllerGetButton(n.controller, index) != 0 { buttons << name }
	}
	if C.SDL_GameControllerGetAxis(n.controller, 4) > 16383 { buttons << 'left_trigger' }
	if C.SDL_GameControllerGetAxis(n.controller, 5) > 16383 { buttons << 'right_trigger' }
	return PhysicalControls{
		keys:    keyboard
		buttons: buttons
		left:    gamescript.Vec2{int(C.SDL_GameControllerGetAxis(n.controller, 0)) * 100 / 32768, -int(C.SDL_GameControllerGetAxis(n.controller,
			1)) * 100 / 32768}
		right:   gamescript.Vec2{int(C.SDL_GameControllerGetAxis(n.controller, 2)) * 100 / 32768, -int(C.SDL_GameControllerGetAxis(n.controller,
			3)) * 100 / 32768}
	}
}

fn (p PhysicalControls) held(mapping gamescript.InputMapping, action string) bool {
	key := mapping.keyboard[action]
	for actual in p.keys {
		if key != '' && gamescript.control_key_equal(key, actual) { return true }
	}
	return mapping.gamepad[action] in p.buttons
}

fn (p PhysicalControls) stick(binding string) gamescript.Vec2 {
	return if binding == 'left_stick' {
		p.left
	} else if binding == 'right_stick' {
		p.right
	} else {
		gamescript.Vec2{}
	}
}

fn (p PhysicalControls) neutral() bool {
	return p.keys.len == 0 && p.buttons.len == 0 && math.abs(p.left.x) <= 10
		&& math.abs(p.left.y) <= 10 && math.abs(p.right.x) <= 10 && math.abs(p.right.y) <= 10
}

fn (mut e Exporter) mapped_input(input FrameInput, physical PhysicalControls, mouse gamescript.Vec2, mouse_held bool, clicked bool) FrameInput {
	m := e.input_mapping
	focused := C.SDL_GetWindowFlags(e.window) & u32(C.SDL_WINDOW_INPUT_FOCUS) != 0
	sample := if focused { physical } else { PhysicalControls{} }
	mut raw := sample
	if e.capture_controls { e.native_controls.capture_latch = true }
	if e.native_controls.capture_latch && !e.capture_controls && sample.neutral() {
		e.native_controls.capture_latch = false
	}
	if e.native_controls.capture_latch { raw = PhysicalControls{} }
	if C.SDL_GetWindowFlags(e.window) & u32(C.SDL_WINDOW_INPUT_FOCUS) == 0 {
		raw = PhysicalControls{}
	}
	move := raw.stick(m.gamepad['move'])
	mouse_stick := raw.stick(m.gamepad['move_mouse'])
	cursor :=
		gamescript.apply_stick_deadzone(mouse_stick, m.mouse_deadzone, 90).scale(m.mouse_speed)
	mut n := &e.native_controls
	mut w, mut h := 0, 0
	C.SDL_RenderGetLogicalSize(e.renderer, &w, &h)
	if mouse != n.last_mouse || !n.pointer_ready || clicked {
		n.last_mouse = mouse
		n.virtual_pointer = mouse
		n.pointer_ready = true
	}
	pad_click := raw.held(m, 'mouse_button')
	if cursor != gamescript.Vec2{} || pad_click {
		if n.virtual_pointer.x < 0 || n.virtual_pointer.y < 0 {
			n.virtual_pointer = gamescript.Vec2{w / 2, h / 2}
		}
		// MouseCursorManager.cs rounds away from zero in TWM logical pixels.
		delta := gamescript.control_cursor_delta(cursor)
		n.virtual_pointer = gamescript.Vec2{math.max(0, math.min(w - 1, n.virtual_pointer.x +
			delta.x)), math.max(0, math.min(h - 1, n.virtual_pointer.y + delta.y))}
	}
	pad_pressed := pad_click && !n.last_pad_click
	n.last_pad_click = pad_click
	return FrameInput{
		...input
		confirm:       raw.held(m, 'ok')
		cancel:        raw.held(m, 'cancel')
		inventory:     raw.held(m, 'inventory')
		main_menu:     raw.held(m, 'main_menu')
		left:          raw.held(m, 'left')
		right:         raw.held(m, 'right')
		up:            raw.held(m, 'up')
		down:          raw.held(m, 'down')
		run:           raw.held(m, 'run')
		maximize:      raw.held(m, 'fullscreen')
		mash_text:     raw.held(m, 'mash_text')
		physical:      sample
		move_stick:    move
		mouse_stick:   mouse_stick
		keyboard_used: raw.keys.len > 0 || mouse_held || clicked
		gamepad_used:  raw.buttons.len > 0 || move != gamescript.Vec2{}
			|| cursor != gamescript.Vec2{}
		pointer:       gamescript.PointerInput{
			position: n.virtual_pointer
			clicked:  (clicked || pad_pressed) && n.virtual_pointer.x >= 0
				&& n.virtual_pointer.y >= 0
			held:     mouse_held || pad_click
			scroll:   input.wheel * 120
		}
	}
}
