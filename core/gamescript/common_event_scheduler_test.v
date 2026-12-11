module gamescript

import json

struct CommonSchedulerRandom {}

fn (mut r CommonSchedulerRandom) next_int(n int) int {
	return 0
}

fn (mut r CommonSchedulerRandom) next_unit() f32 {
	return 0.0
}

fn test_flag_trigger_priority_and_parallel_lifetime() {
	mut w := GameWorld{}
	w.common_events[9] = CommonEvent{
		id:        9
		trigger:   1
		switch_id: 11
	}
	w.common_events[1] = CommonEvent{
		id:        1
		trigger:   1
		switch_id: 1
	}
	w.common_events[3] = CommonEvent{
		id:        3
		trigger:   2
		switch_id: 25
	}
	w.common_events[25] = CommonEvent{
		id:        25
		trigger:   2
		switch_id: 58
	}
	w.common_events[8] = CommonEvent{
		id:        8
		trigger:   0
		switch_id: 11
	}
	w.set_flag(11, true)
	assert plan_common_events(w, true).autorun_id == 9
	assert plan_common_events(w, false).autorun_id == 0
	assert plan_common_events(w, false).parallel_ids == [3]
	w.set_flag(1, true)
	w.set_flag(58, true)
	assert plan_common_events(w, true).autorun_id == 1
	assert plan_common_events(w, true).parallel_ids == [3, 25]
	w.set_flag(58, false)
	assert plan_common_events(w, true).parallel_ids == [3]
}

// Exact event data from gamedata/maps/events_map12.json (event 4) and
// oneshot_common_events.json (8, 9, 10). The host transfer is simulated;
// no real game resources are needed to run this regression test.
fn test_map12_east_exit_completes_and_restores_control() {
	transition := json.decode(CommonEvent,
		'{"id":9,"name":"Exit Transition","trigger":1,"switch_id":11,"list":[{"code":223,"indent":0,"parameters":["(-255.000000, -255.000000, -255.000000, 0.000000)","15"]},{"code":209,"indent":0,"parameters":["-1","0"],"move_route":{"repeat":false,"skippable":false,"list":[{"code":37,"parameters":[]},{"code":45,"parameters":["step_fwd_no_snap"]},{"code":0,"parameters":[]}]}},{"code":210,"indent":0,"parameters":[]},{"code":355,"indent":0,"parameters":["$game_variables[22] = $game_player.x"]},{"code":655,"indent":0,"parameters":["$game_variables[23] = $game_player.y"]},{"code":111,"indent":0,"parameters":["1","7","0","0","1"]},{"code":111,"indent":1,"parameters":["1","8","0","0","1"]},{"code":201,"indent":2,"parameters":["1","6","7","8","0","0"]},{"code":0,"indent":2,"parameters":[]},{"code":411,"indent":1,"parameters":[]},{"code":122,"indent":2,"parameters":["23","23","1","1","10"]},{"code":201,"indent":2,"parameters":["1","6","7","23","0","0"]},{"code":0,"indent":2,"parameters":[]},{"code":412,"indent":1,"parameters":[]},{"code":0,"indent":1,"parameters":[]},{"code":411,"indent":0,"parameters":[]},{"code":122,"indent":1,"parameters":["22","22","1","1","9"]},{"code":201,"indent":1,"parameters":["1","6","22","8","0","0"]},{"code":0,"indent":1,"parameters":[]},{"code":412,"indent":0,"parameters":[]},{"code":223,"indent":0,"parameters":["(0.000000, 0.000000, 0.000000, 0.000000)","15"]},{"code":209,"indent":0,"parameters":["-1","0"],"move_route":{"repeat":false,"skippable":false,"list":[{"code":12,"parameters":[]},{"code":12,"parameters":[]},{"code":38,"parameters":[]},{"code":0,"parameters":[]}]}},{"code":210,"indent":0,"parameters":[]},{"code":121,"indent":0,"parameters":["11","11","1"]},{"code":0,"indent":0,"parameters":[]}]}')!
	east := json.decode(CommonEvent,
		'{"id":8,"name":"Exit East","trigger":0,"switch_id":1,"list":[{"code":209,"indent":0,"parameters":["-1","0"],"move_route":{"repeat":false,"skippable":false,"list":[{"code":18,"parameters":[]},{"code":0,"parameters":[]}]}},{"code":121,"indent":0,"parameters":["11","11","0"]},{"code":0,"indent":0,"parameters":[]}]}')!
	reset := json.decode(CommonEvent,
		'{"id":10,"name":"Exit Reset","trigger":0,"switch_id":1,"list":[{"code":122,"indent":0,"parameters":["7","7","0","0","-1"]},{"code":122,"indent":0,"parameters":["8","8","0","0","-1"]},{"code":0,"indent":0,"parameters":[]}]}')!
	exit_commands := json.decode([]EventCommand,
		'[{"code":355,"indent":0,"parameters":["check_exit 67, 88, x: 58"]},{"code":111,"indent":0,"parameters":["0","22","0"]},{"code":117,"indent":1,"parameters":["10"]},{"code":122,"indent":1,"parameters":["6","6","0","0","14"]},{"code":122,"indent":1,"parameters":["7","7","0","0","10"]},{"code":122,"indent":1,"parameters":["10","10","0","0","-53"]},{"code":117,"indent":1,"parameters":["8"]},{"code":0,"indent":1,"parameters":[]},{"code":412,"indent":0,"parameters":[]},{"code":0,"indent":0,"parameters":[]}]')!
	mut w := GameWorld{
		map_file:      'map12'
		tilemap:       new_tile_map(12, Vec2{100, 100})!
		player:        new_player(999999, 58 * 16 + 8, 67 * 16 + 8)
		common_events: {
			9:  transition
			8:  east
			10: reset
		}
	}
	w.player.entity.state.direction = .right
	mut rng := CommonSchedulerRandom{}
	mut exit_runner := new_event_runner(exit_commands, 4, 0, 4)
	for _ in 0 .. 32 {
		exit_runner.tick(mut w, EventInput{}, mut rng, 4096)!
		if exit_runner.finished() { break
		 }
	}
	assert exit_runner.finished()
	assert w.flags.is_flag_set(11, w.flag_context)
	assert w.variables.get_variable(6) == 14
	assert w.variables.get_variable(7) == 10
	// Model the exact persistent lock: flags and destination survive reload,
	// but the automatic runner does not yet exist. It must be selected again.
	mut restored_flags := new_flag_manager(false)
	restored_flags.set_raw_flag_data(w.flags.get_raw_flag_data())
	w.flags = restored_flags
	assert plan_common_events(w, true).autorun_id == 9
	mut runner := new_event_runner(transition.list, 9, -1, -1)
	mut transfers := 0
	mut fade := 0
	for _ in 0 .. 1200 {
		if w.player.entity.state.move_route_forcing {
			mut player := w.player.entity
			player.tick_route(mut w, mut rng)!
			player.tick_motion()
			w.player.entity = player
		}
		if fade > 0 { fade-- }
		runner.tick(mut w, EventInput{ transitioning: fade > 0 }, mut rng, 4096)!
		for effect in w.effects {
			if effect.kind == 'transfer_player' {
				assert effect.args[0] == '14'
				assert effect.args[1] == '10'
				assert effect.args[2] == '14'
				transfers++
				w.tilemap = new_tile_map(14, Vec2{100, 100})!
				w.map_file = 'map14'
				w.player.map_changed(999999, (effect.args[1].f32() + 0.5) * 16, (
					effect.args[2].f32() + 0.5) * 16)
				fade = int(effect.args[4].f32() * 60)
			}
		}
		w.effects.clear()
		if runner.finished() { break
		 }
	}
	assert transfers == 1
	assert runner.finished()
	assert !w.flags.is_flag_set(11, w.flag_context)
	assert !w.player.entity.state.move_route_forcing
	assert !w.player.entity.state.ignore_map_collision
	assert !w.player.entity.state.ignore_npc_collision
	assert w.tilemap.map_id == 14
	assert w.player_tile() == Vec2{12, 14}
	assert plan_common_events(w, true).autorun_id == 0
	w.player.movement_input(PlayerInput{ right: true }, w.flags, w.flag_context)
	assert w.player.entity.state.vel.x > 0
}
