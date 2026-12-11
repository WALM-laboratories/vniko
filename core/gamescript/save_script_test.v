module gamescript

struct SaveScriptRandom {}

fn (mut r SaveScriptRandom) next_int(n int) int {
	return 0
}

fn (mut r SaveScriptRandom) next_unit() f32 {
	return 0.0
}

fn test_script_save_barrier_and_resume() {
	mut w := GameWorld{}
	mut rng := SaveScriptRandom{}
	mut runner := new_event_runner([
		EventCommand{ code: 122, parameters: ['1', '1', '0', '0', '7'] },
		EventCommand{ code: 355, parameters: ['save'] },
		EventCommand{ code: 122, parameters: ['1', '1', '0', '0', '9'] },
	], 4, 2, 4)
	runner.tick(mut w, EventInput{}, mut rng, 100)!
	assert w.effects.len == 1
	assert w.effects[0].kind == 'save_game'
	assert w.variables.get_variable(1) == 7
	assert runner.data.command_index == 2
	mut resumed := restore_event_runner(runner.save())!
	w.effects.clear()
	resumed.tick(mut w, EventInput{}, mut rng, 100)!
	assert w.effects.len == 0
	assert w.variables.get_variable(1) == 9
	assert resumed.finished()
}

fn test_save_at_end_of_nested_common_event_stops_parent() {
	mut w := GameWorld{
		common_events: {
			7: CommonEvent{
				id:   7
				list: [EventCommand{ code: 355, parameters: ['save'] }]
			}
		}
	}
	mut rng := SaveScriptRandom{}
	mut runner := new_event_runner([
		EventCommand{ code: 117, parameters: ['7'] },
		EventCommand{ code: 122, parameters: ['1', '1', '0', '0', '9'] },
	], 4, 2, 4)
	runner.tick(mut w, EventInput{}, mut rng, 100)!
	runner.tick(mut w, EventInput{}, mut rng, 100)!
	assert w.effects.len == 1
	assert w.effects[0].kind == 'save_game'
	assert w.variables.get_variable(1) == 0
	assert runner.data.command_index == 1
	mut resumed := restore_event_runner(runner.save())!
	w.effects.clear()
	resumed.tick(mut w, EventInput{}, mut rng, 100)!
	assert w.effects.len == 0
	assert w.variables.get_variable(1) == 9
	assert resumed.finished()
}
