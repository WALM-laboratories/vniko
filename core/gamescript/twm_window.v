module gamescript

pub struct TWMWindow {
pub mut:
	position            Vec2
	content_size        Vec2
	title               string
	icon                string
	minimized           bool
	maximized           bool
	minimized_frames    int
	highlight_timer     int
	show_background     bool = true
	buttons             []TWMWindowButtonType
	held                bool
	held_mouse          Vec2
	modal_open          bool
	last_modal_response ModalResponse
}

pub struct WindowInput {
pub:
	mouse             Vec2
	clicked           bool
	held              bool
	consumed          bool
	tutorial_complete bool = true
	allow_drag        bool = true
	button            ?TWMWindowButtonType
}

pub struct WindowUpdate {
pub:
	consumed bool
	focus    bool
	close    bool
	minimize bool
	maximize bool
	cursor   string
}

pub fn (w TWMWindow) bounds() Rect {
	return Rect{w.position.x, w.position.y, w.content_size.x + 4, w.content_size.y + 28}
}

pub fn (w TWMWindow) content_origin() Vec2 {
	return w.position + Vec2{2, 26}
}

pub fn (w TWMWindow) button_position(index int) Vec2 {
	return Vec2{w.content_size.x - 16 - 18 * index, 4}
}

pub fn (w TWMWindow) title_width() int {
	return w.content_size.x - 24 - w.buttons.len * 18
}

pub fn (mut w TWMWindow) update(i WindowInput) WindowUpdate {
	if !i.tutorial_complete { w.highlight_timer = (w.highlight_timer + 1) % 80 }
	if w.minimized {
		if w.minimized_frames < 30 { w.minimized_frames++ }
		w.held = false
		return WindowUpdate{}
	}
	if w.minimized_frames > 0 { w.minimized_frames-- }
	if i.consumed || w.modal_open {
		w.held = false
		return WindowUpdate{
			consumed: w.modal_open
		}
	}
	if button := i.button { return WindowUpdate{
			consumed: true
			close:    button == .close
			minimize: button == .minimize
			maximize: button == .maximize
		} }
	if w.held {
		if i.held {
			w.position = w.position + i.mouse - w.held_mouse
			w.held_mouse = i.mouse
			return WindowUpdate{
				consumed: true
				cursor:   'holding'
			}
		}
		w.held = false
	} else if !w.maximized && i.allow_drag
		&& Rect{w.position.x + 2, w.position.y + 2, w.content_size.x, 20}.is_vec2_in_rect(i.mouse) {
		if i.clicked {
			w.held = true
			w.held_mouse = i.mouse
		}
		return WindowUpdate{
			consumed: true
			focus:    i.clicked
			cursor:   'grabbable'
		}
	}
	if w.show_background && w.bounds().is_vec2_in_rect(i.mouse) { return WindowUpdate{
			consumed: true
			focus:    i.clicked && i.allow_drag
		} }
	return WindowUpdate{}
}

pub fn (mut w TWMWindow) toggle_minimize(screen Vec2) {
	w.minimized = !w.minimized
	if !w.minimized && w.minimized_frames >= 30 {
		w.position = Vec2{clamp_int(w.position.x, 0, screen.x - w.content_size.x), clamp_int(w.position.y,
			0, screen.y - 56)}
	}
}

pub fn (mut w TWMWindow) toggle_maximize() {
	w.maximized = !w.maximized
}

pub fn (mut w TWMWindow) resize_screen(old Vec2, new_size Vec2) ! {
	if old.x <= 0 || old.y <= 0 || new_size.x <= 0 || new_size.y <= 0 {
		return error('invalid screen dimensions')
	}
	extent := w.content_size + Vec2{4, 28}
	center := w.position + extent.div(2)
	p := Vec2{center.x * new_size.x / old.x, center.y * new_size.y / old.y} - extent.div(2)
	w.position = Vec2{clamp_int(p.x, 0, new_size.x - 50), clamp_int(p.y, 0, new_size.y - 50)}
}

pub fn (mut w TWMWindow) attach_modal(size Vec2, screen Vec2) Vec2 {
	w.maximized = false
	w.modal_open = true
	p := w.position + Vec2{w.content_size.x / 2 - size.x / 2 - 2, w.content_size.y / 2 - size.y / 2}
	return Vec2{clamp_int(p.x, 0, screen.x - size.x), clamp_int(p.y, 0, screen.y - 30 - size.y - 24)}
}

pub fn (mut w TWMWindow) close_modal(response ModalResponse) {
	w.modal_open = false
	w.last_modal_response = response
}
