module gamescript

struct SmoothScriptTestRandom {}

fn (mut r SmoothScriptTestRandom) next_int(_n int) int {
	return 0
}

fn (mut r SmoothScriptTestRandom) next_unit() f32 {
	return 0
}

fn test_graphics_smooth_script_preserves_original_state() {
	mut world := GameWorld{}
	assert !world.smooth_scale_window
	on := handle_game_script(mut world, 'Graphics.smooth = true', 42) or { panic(err) }
	assert world.smooth_scale_window
	assert !on.wait_ui && !on.yield_frame
	off := handle_game_script(mut world, 'Graphics.smooth = false', 42) or { panic(err) }
	assert !world.smooth_scale_window
	assert !off.wait_ui && !off.yield_frame
	assert world.effects.len == 0
}

fn test_graphics_smooth_event_runner_continues() {
	mut world := GameWorld{}
	mut rng := SmoothScriptTestRandom{}
	mut runner := new_event_runner([
		EventCommand{ code: 355, parameters: ['Graphics.smooth = true'] },
		EventCommand{ code: 106, parameters: ['1'] },
		EventCommand{ code: 355, parameters: ['Graphics.smooth = false'] },
	], 42, -1, 21)
	runner.tick(mut world, EventInput{}, mut rng, 100) or { panic(err) }
	assert world.smooth_scale_window
	assert runner.data.wait_timer == 2
	for _ in 0 .. 4 {
		runner.tick(mut world, EventInput{}, mut rng, 100) or { panic(err) }
	}
	assert !world.smooth_scale_window
	assert runner.data.command_index == runner.data.commands.len
	assert world.effects.len == 0
}
