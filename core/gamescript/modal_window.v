module gamescript

pub enum ModalType {
	info
	error_message
	yes_no
	button_assign
	stick_assign
	key_assign
}
pub enum ModalResponse {
	none_value
	ok
	yes
	no
	cancel
}
pub struct ModalWindow {
pub mut:
	window         TWMWindow
	kind           ModalType
	response       ModalResponse
	lines          []string
	automashable   bool
	updated_once   bool
	pressed_button int = -1
}

pub fn new_modal_window(kind ModalType, lines []string, automash bool) ModalWindow {
	has_buttons := kind in [.info, .error_message, .yes_no]
	icon := match kind {
		.error_message { 'error' }
		.yes_no { 'question' }
		else { 'info' }
	}

	return ModalWindow{
		kind:         kind
		lines:        lines.clone()
		automashable: automash
		window:       TWMWindow{
			icon:         icon
			content_size: Vec2{160, lines.len * 12 + 8 + if has_buttons { 20 } else { 0 }}
		}
	}
}

pub fn (m ModalWindow) button_positions() []Vec2 {
	y := m.lines.len * 12 + 8
	return match m.kind {
		.info, .error_message { [Vec2{52, y}] }
		.yes_no { [Vec2{20, y}, Vec2{84, y}] }
		else { []Vec2{} }
	}
}

pub fn (mut m ModalWindow) respond(r ModalResponse, prevent_no bool) bool {
	if prevent_no && r == .no { return false }
	m.response = r
	return true
}

pub fn (mut m ModalWindow) tick(automash bool, assigning bool) bool {
	mut close := false
	if m.updated_once && automash && m.automashable && m.kind in [.info, .error_message] {
		close = m.respond(.ok, false)
	}
	if m.kind in [.button_assign, .stick_assign, .key_assign] && !assigning {
		close = m.respond(.ok, false)
	}
	m.updated_once = true
	return close
}

pub struct ModalNotificationState {
pub mut:
	index             int
	last_open_seconds ?i64
}

pub fn (mut n ModalNotificationState) next_noise(now_seconds i64) string {
	if last := n.last_open_seconds {
		if now_seconds - last > 30 { n.index = 0 }
	}
	n.last_open_seconds = now_seconds
	order := [2, 3, 4, 2]
	number := order[n.index % order.len]
	n.index = (n.index + 1) % order.len
	return 'twm_notif${number}'
}

// TextButton.Update: arm on press, activate only on release inside the same button.
pub fn (mut m ModalWindow) pointer_response(pointer PointerInput) ModalResponse {
	positions := m.button_positions()
	if m.window.held || (pointer.clicked&& (Rect{m.window.position.x + 2, m.window.position.y + 2, m.window.content_size.x, 20}).is_vec2_in_rect(pointer.position)) {
		m.window.update(WindowInput{
			mouse:   pointer.position
			clicked: pointer.clicked
			held:    pointer.held
		})
		m.pressed_button = -1
		return .none_value
	}
	if pointer.clicked {
		m.pressed_button = -1
		for i, pos in positions {
			p := m.window.content_origin() + pos
			if (Rect{p.x, p.y, 56, 16}).is_vec2_in_rect(pointer.position) {
				m.pressed_button = i
				break
			}
		}
		return .none_value
	}
	if pointer.held || m.pressed_button < 0 { return .none_value }
	i := m.pressed_button
	m.pressed_button = -1
	if i >= positions.len { return .none_value }
	p := m.window.content_origin() + positions[i]
	if !(Rect{p.x, p.y, 56, 16}).is_vec2_in_rect(pointer.position) { return .none_value }
	return if m.kind == .yes_no {
		if i == 0 {
			ModalResponse.yes
		} else {
			ModalResponse.no
		}
	} else {
		.ok
	}
}
