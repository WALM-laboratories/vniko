module gamescript

struct DialogueLockRandom {}

fn (mut r DialogueLockRandom) next_int(_n int) int {
	return 0
}

fn (mut r DialogueLockRandom) next_unit() f32 {
	return 0.5
}

fn dialogue_lock_world() GameWorld {
	mut w := GameWorld{
		tilemap: new_tile_map(24, Vec2{40, 40}) or { panic(err) }
		player:  new_player(999999, 23 * 16 + 8, 17 * 16 + 8)
	}
	// Same autonomous-movement parameters as npc_silver, map24 event39 page0.
	mut actor := new_entity(Event{
		id:    39
		x:     24
		y:     17
		name:  'npc_silver'
		pages: [
			EventPage{
				graphic:        EventGraphic{
					character_name: 'blue_npc_silver'
					direction:      2
					opacity:        255
				}
				move_type:      1
				move_speed:     2
				move_frequency: 4
				walk_anime:     true
				list:           [EventCommand{ code: 101, parameters: ['First'] },
					EventCommand{ code: 101, parameters: ['Second'] },
					EventCommand{ code: 0 }]
			},
		]
	})
	actor.refresh_page(w) or { panic(err) }
	w.entities[39] = actor
	w.player.entity.state.direction = .right
	return w
}

fn test_npc_locks_until_last_dialogue_message() {
	mut w := dialogue_lock_world()
	mut rng := DialogueLockRandom{}
	selected := w.check_player_interaction([39], true) or { panic('NPC not selected') }
	assert selected.locked
	assert selected.state.direction == .left
	assert selected.prelock_direction == .down
	mut runner := new_event_runner(selected.commands, 39, 0, 39)
	runner.tick(mut w, EventInput{}, mut rng, 128) or { panic(err) }
	assert runner.waiting_ui
	for message in 0 .. 2 {
		mut actor := w.entities[39]
		for _ in 0 .. 240 {
			actor.tick_motion()
			actor.tick_route(mut w, mut rng) or { panic(err) }
			assert actor.state.pos == selected.state.pos
			assert actor.state.direction == .left
			assert actor.locked
		}
		w.entities[39] = actor
		runner.tick(mut w, EventInput{ ui_done: true }, mut rng, 128) or { panic(err) }
		assert w.entities[39].locked == (message == 0)
	}
	assert runner.finished()
	mut actor := w.entities[39]
	assert actor.state.direction == .down
	actor.tick_route(mut w, mut rng) or { panic(err) }
	assert actor.state.moving
}

fn test_locked_npc_still_performs_forced_route_and_step_animation() {
	mut w := dialogue_lock_world()
	mut rng := DialogueLockRandom{}
	mut actor := w.entities[39]
	actor.lock_for_interaction(w.player.entity.state.pos)
	actor.stop_animation = true
	actor.state.frame_timer = 100
	actor.tick_motion()
	assert actor.state.frame_index == 1
	actor.force_route(MoveRoute{
		list: [MoveCommand{ code: 19 }, MoveCommand{ code: 0 }]
	})
	actor.tick_route(mut w, mut rng) or { panic(err) }
	assert actor.state.direction == .up
	actor.tick_route(mut w, mut rng) or { panic(err) }
	assert !actor.state.move_route_forcing
	assert actor.locked
	actor.unlock_interaction()
	// C# ForceMoveRoute clears prelockDirection: the explicit scripted turn survives Unlock.
	assert actor.state.direction == .up
}

fn test_npc_direction_fix_and_page_change_respected() {
	mut w := dialogue_lock_world()
	mut actor := w.entities[39]
	actor.direction_fix = true
	actor.lock_for_interaction(w.player.entity.state.pos)
	assert actor.locked
	assert actor.state.direction == .down
	actor.unlock_interaction()
	assert actor.state.direction == .down
	actor.direction_fix = false
	actor.lock_for_interaction(w.player.entity.state.pos)
	actor.event.pages << EventPage{
		graphic: EventGraphic{
			direction: 8
		}
	}
	actor.set_page(1, false) or { panic(err) }
	actor.unlock_interaction()
	assert actor.state.direction == .up
}

fn test_npc_lock_survives_common_event_and_wait() {
	mut w := dialogue_lock_world()
	mut rng := DialogueLockRandom{}
	selected := w.check_player_interaction([39], true) or { panic('NPC not selected') }
	w.common_events[1] = CommonEvent{
		id:   1
		list: [EventCommand{ code: 101, parameters: ['Nested'] },
			EventCommand{ code: 0 }]
	}
	mut runner := new_event_runner([EventCommand{ code: 117, parameters: ['1'] },
		EventCommand{ code: 106, parameters: ['2'] }, EventCommand{ code: 0 }], selected.state.id,
		0, selected.state.id)
	runner.tick(mut w, EventInput{}, mut rng, 128) or { panic(err) }
	runner.tick(mut w, EventInput{}, mut rng, 128) or { panic(err) }
	assert w.entities[39].locked
	runner.tick(mut w, EventInput{ ui_done: true }, mut rng, 128) or { panic(err) }
	assert w.entities[39].locked
	for _ in 0 .. 20 {
		if runner.finished() { break
		 }
		runner.tick(mut w, EventInput{}, mut rng, 128) or { panic(err) }
	}
	assert runner.finished()
	assert !w.entities[39].locked
}
