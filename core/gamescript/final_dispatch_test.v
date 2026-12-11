module gamescript

struct FinalDispatchRandom {}

fn (mut r FinalDispatchRandom) next_int(upper_exclusive int) int {
	return 0
}

fn (mut r FinalDispatchRandom) next_unit() f32 {
	return 0
}

fn test_special_transition_waits_for_host_and_continues() {
	mut w := GameWorld{}
	mut random := FinalDispatchRandom{}
	mut runner := new_event_runner([
		EventCommand{ code: 222, parameters: ['mosaic'] },
		EventCommand{ code: 121, parameters: ['6', '6', '0'] },
	], 45, -1, -1)
	runner.tick(mut w, EventInput{}, mut random, 100) or { panic(err) }
	assert runner.data.wait_for_map_transition
	assert runner.data.command_index == 1
	assert w.effects.len == 1
	assert w.effects[0].kind == 'special_transition'
	assert w.effects[0].args == ['mosaic']
	assert !w.flags.is_flag_set(6, w.flag_context)
	for _ in 0 .. special_transition_frames - 1 {
		runner.tick(mut w, EventInput{ transitioning: true }, mut random, 100) or { panic(err) }
		assert runner.data.command_index == 1
	}
	runner.tick(mut w, EventInput{}, mut random, 100) or { panic(err) }
	assert runner.finished()
	assert w.flags.is_flag_set(6, w.flag_context)
}

fn test_special_transition_shader_endpoints_and_threshold() {
	for i in 0 .. 256 {
		assert transition_mask_alpha(u8(i), 255) == 255
		assert transition_mask_alpha(u8(i), 0) == 0
	}
	assert transition_mask_alpha(0, 128) == 255
	assert transition_mask_alpha(255, 128) == 0
	assert transition_mask_alpha(128, 128) > 0 && transition_mask_alpha(128, 128) < 255
	mut pixels := [u8(2), 3, 4, 99, 5, 6, 7, 99]
	apply_transition_mask(mut pixels, [u8(0), 255], 128) or { panic(err) }
	assert pixels == [u8(2), 3, 4, 255, 5, 6, 7, 0]
	apply_transition_mask(mut pixels, [u8(0)], 128) or { return }
	panic('invalid mask length accepted')
}

fn test_remaining_debug_commands_dispatch() {
	mut w := GameWorld{}
	mut random := FinalDispatchRandom{}
	for script in ['$scene = Scene_Load.new', 'open_debug_flag_menu', 'open_var_flag_menu',
		'$game_temp.to_title = true'] {
		w.effects.clear()
		handle_game_script(mut w, script, -1) or { panic(err) }
		assert w.effects.len == 1
		assert w.effects[0].kind == match script {
			'$scene = Scene_Load.new' { 'debug_load_menu' }
			'open_debug_flag_menu' { 'debug_flag_menu' }
			'open_var_flag_menu' { 'debug_var_menu' }
			else { 'legacy_title_script_warning' }
		}
	}
	w.effects.clear()
	mut runner := new_event_runner([EventCommand{ code: 352 }], 41, -1, -1)
	runner.tick(mut w, EventInput{}, mut random, 100) or { panic(err) }
	assert runner.finished()
	assert !runner.waiting_ui
	assert w.effects[0].kind == 'debug_save_menu'
}

fn test_debug_menu_navigation_and_editing() {
	mut w := GameWorld{}
	mut m := DebugMenu{}
	m.open(.save)
	for _ in 0 .. 6 {
		m.tick(LogicalInput{}, mut w)
	}
	assert m.state == .open
	m.tick(LogicalInput{
		pressed: {
			int(LogicalButton.up): true
		}
	}, mut w)
	assert m.selected == 99 && m.first == 96
	assert m.tick(LogicalInput{
		pressed: {
			int(LogicalButton.ok): true
		}
	}, mut w).slot == 100
	m.open(.flags)
	for _ in 0 .. 6 {
		m.tick(LogicalInput{}, mut w)
	}
	m.tick(LogicalInput{
		pressed: {
			int(LogicalButton.down): true
		}
	}, mut w)
	m.tick(LogicalInput{
		pressed: {
			int(LogicalButton.ok): true
		}
	}, mut w)
	assert w.flags.is_flag_set(1, w.flag_context)
	m.open(.variables)
	for _ in 0 .. 6 {
		m.tick(LogicalInput{}, mut w)
	}
	m.tick(LogicalInput{
		pressed: {
			int(LogicalButton.ok): true
		}
	}, mut w)
	m.tick(LogicalInput{
		pressed: {
			int(LogicalButton.up): true
		}
	}, mut w)
	m.tick(LogicalInput{
		pressed: {
			int(LogicalButton.right): true
		}
	}, mut w)
	assert w.variables.get_variable(0) == 11
	m.tick(LogicalInput{
		pressed: {
			int(LogicalButton.cancel): true
		}
	}, mut w)
	assert !m.editing && m.state == .open
	m.tick(LogicalInput{
		pressed: {
			int(LogicalButton.cancel): true
		}
	}, mut w)
	for _ in 0 .. 6 {
		m.tick(LogicalInput{}, mut w)
	}
	assert m.state == .closed
}
