module gamescript

// Source: src/MouseCursorManager.cs; pointer coordinates in logical desktop pixels.
pub enum CursorState {
	normal      = 0
	clickable   = 1
	grabbable   = 3
	holding     = 4
	move        = 5
	not_allowed = 6
}
pub struct CursorInput {
pub:
	stick       Vec2 // original signed stick units, +/- 100 per cursor pixel
	pressed     bool
	held        bool
	screen_size Vec2 // physical draw size, logical cursor bounds are half this
}

pub struct MouseCursorManager {
pub mut:
	state        CursorState
	frame_rect   Rect = Rect{0, 0, 16, 16}
	frame_index  int
	frame_timer  int
	offset       Vec2
	hidden       bool
	position     Vec2
	clicked      bool
	held         bool
	scroll_speed int
}

pub fn (mut m MouseCursorManager) set_state(state CursorState) {
	if m.state != .holding { m.state = state }
}

fn cursor_stick_step(v int) int {
	return v / 100 + if v % 100 == 0 {
		0
	} else if v > 0 {
		1
	} else {
		-1
	}
}

pub fn (mut m MouseCursorManager) tick(i CursorInput) []string {
	mut sounds := []string{}
	size := i.screen_size.div(2)
	m.position.x = if size.x <= 0 {
		0
	} else {
		clamp_cursor(m.position.x + cursor_stick_step(i.stick.x), size.x)
	}
	m.position.y = if size.y <= 0 {
		0
	} else {
		clamp_cursor(m.position.y - cursor_stick_step(i.stick.y), size.y)
	}
	m.clicked = i.pressed
	if i.pressed { sounds << 'twm_mouse_click' }
	if m.held && !i.held { sounds << 'twm_mouse_unclick' }
	m.held = i.held
	m.offset = match m.state {
		.normal { Vec2{} }
		.clickable { Vec2{-3, 0} }
		.grabbable, .holding { Vec2{-3, -4} }
		.move { Vec2{-6, -6} }
		.not_allowed { Vec2{-5, -5} }
	}

	if m.state == .clickable {
		m.frame_timer++
		if m.frame_timer >= (if m.frame_index == 0 {
			20
		} else {
			10
		}) {
			m.frame_timer = 0
			m.frame_index = (m.frame_index + 1) % 2
		}
	} else {
		m.frame_timer = 0
		m.frame_index = 0
	}
	m.frame_rect.x = 16 * (m.frame_index + int(m.state))
	m.state = .normal
	return sounds
}

fn clamp_cursor(v int, size int) int {
	return if v < 0 {
		0
	} else if v >= size {
		size - 1
	} else {
		v
	}
}

pub struct CursorLayer {
pub:
	position Vec2
	source   Rect
	tint     GameColor
}

pub fn (m MouseCursorManager) layers(hide_ui bool) []CursorLayer {
	if m.hidden || hide_ui { return [] }
	return [
		CursorLayer{
			position: m.position + m.offset
			source:   m.frame_rect.translated(Vec2{0, 16})
			tint:     color_black
		},
		CursorLayer{
			position: m.position + m.offset
			source:   m.frame_rect.translated(Vec2{0, 32})
			tint:     color_white
		},
	]
}
