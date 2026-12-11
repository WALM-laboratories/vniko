module gamescript

fn test_controls_defaults_and_swaps() {
	mut m := default_input_mapping()
	assert m.control_keys_valid()
	assert m.rebind_control('ok', 'x', false)
	assert m.keyboard['ok'] == 'x'
	assert m.keyboard['cancel'] == 'z'
	assert m.rebind_control('inventory', 'right_shift', false)
	assert m.keyboard['run'] == 's'
	assert control_key_equal('left_shift', 'right_shift')
	assert control_key_equal('kp_1', '1')
	assert m.rebind_control('move', 'right_stick', true)
	assert m.gamepad['move_mouse'] == 'left_stick'
	assert m.rebind_control('ok', 'b', true)
	assert m.gamepad['cancel'] == 'a'
	assert !m.rebind_control('move', 'a', true)
	assert !m.rebind_control('ok', 'left_stick', true)
	assert !m.rebind_control('ok', 'unknown', false)
	assert m.control_keys_valid()
	request := m.portable_save_request() or { panic(err) }
	assert request.file_name == 'input_mapping_v.json'
}

fn test_controls_capture_timing() {
	mut key := ControlCapture{
		action: 'ok'
	}
	for _ in 0 .. 10 {
		assert !key.tick(['x'], [], Vec2{}, Vec2{}).finished
	}
	result := key.tick(['x'], [], Vec2{}, Vec2{})
	assert result.finished && result.value == 'x'
	mut stick := ControlCapture{
		action: 'move'
		pad:    true
	}
	for _ in 0 .. 30 {
		assert !stick.tick([], [], Vec2{70, 0}, Vec2{}).finished
	}
	assert !stick.tick([], [], Vec2{50, 0}, Vec2{}).finished
	assert stick.tick([], [], Vec2{}, Vec2{0, -51}).value == 'right_stick'
	mut button := ControlCapture{
		action: 'ok'
		pad:    true
		frames: 599
	}
	end := button.tick([], ['b'], Vec2{}, Vec2{})
	assert end.finished && end.value == ''
}

fn test_controls_cursor_delta() {
	assert control_cursor_delta(Vec2{0, 0}) == Vec2{}
	assert control_cursor_delta(Vec2{1, -1}) == Vec2{1, 1}
	assert control_cursor_delta(Vec2{-101, 101}) == Vec2{-2, -2}
	assert control_cursor_delta(Vec2{500, -500}) == Vec2{5, 5}
}
