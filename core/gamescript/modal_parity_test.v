module gamescript

fn test_modal_button_activates_on_release_and_can_cancel_drag() {
	mut m := new_modal_window(.yes_no, ['test', 'line'], false)
	m.window.position = Vec2{10, 20}
	assert m.window.content_size == Vec2{160, 52}
	p := m.window.content_origin() + m.button_positions()[0] + Vec2{3, 3}
	assert m.pointer_response(PointerInput{ position: p, clicked: true, held: true }) == .none_value
	assert m.pointer_response(PointerInput{ position: p, held: true }) == .none_value
	assert m.pointer_response(PointerInput{ position: p }) == .yes
	assert m.pointer_response(PointerInput{ position: p }) == .none_value
	q := m.window.content_origin() + m.button_positions()[1] + Vec2{3, 3}
	assert m.pointer_response(PointerInput{ position: q, clicked: true, held: true }) == .none_value
	assert m.pointer_response(PointerInput{ position: Vec2{0, 0} }) == .none_value
	assert m.pointer_response(PointerInput{ position: q, clicked: true, held: true }) == .none_value
	assert m.pointer_response(PointerInput{ position: q }) == .no
}

fn test_modal_notification_original_sequence_and_reset() {
	mut n := ModalNotificationState{}
	assert n.next_noise(1) == 'twm_notif2'
	assert n.next_noise(2) == 'twm_notif3'
	assert n.next_noise(3) == 'twm_notif4'
	assert n.next_noise(4) == 'twm_notif2'
	assert n.next_noise(5) == 'twm_notif2'
	assert n.next_noise(36) == 'twm_notif2'
}

fn test_modal_title_drag_does_not_activate_buttons() {
	mut m := new_modal_window(.yes_no, ['test'], false)
	m.window.position = Vec2{30, 40}
	assert m.pointer_response(PointerInput{ position: Vec2{35, 45}, clicked: true, held: true }) == .none_value
	assert m.window.held
	assert m.pointer_response(PointerInput{ position: Vec2{40, 55}, held: true }) == .none_value
	assert m.window.position == Vec2{35, 50}
	assert m.pointer_response(PointerInput{ position: Vec2{40, 55} }) == .none_value
	assert !m.window.held
}
