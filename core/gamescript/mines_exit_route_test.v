module gamescript

struct MinesExitRandom {}

fn (mut r MinesExitRandom) next_int(_n int) int { return 0 }
fn (mut r MinesExitRandom) next_unit() f32 { return 0.5 }

fn mines_exit_world() GameWorld {
	mut w := GameWorld{
		map_file: 'map208'
		tilemap: new_tile_map(208, Vec2{144, 40}) or { panic(err) }
		player: new_player(999999, 114 * 16 + 8, 15 * 16 + 8)
	}
	// Original map208: row 16 is open at x114, while row 17 is solid.
	for y in 17 .. 40 {
		for x in 96 .. 119 { w.tilemap.set_solid(Vec2{x, y}) }
	}
	w.player.entity.graphic.character_name = 'niko_bulb'
	w.set_flag(112, true)
	mut cart := new_entity(Event{
		id: 7
		name: '!minecart'
		x: 114
		y: 15
		pages: [
			EventPage{graphic: EventGraphic{direction: 6, character_name: 'vehicle_green_minecart_empty', opacity: 255}},
			EventPage{condition: EventCondition{switch1_valid: true, switch1_id: 112}, through: true, graphic: EventGraphic{direction: 6}},
		]
	})
	cart.refresh_page(w) or { panic(err) }
	w.entities[7] = cart
	return w
}

fn mines_exit_dismount() EventCommand {
	return EventCommand{code: 209, parameters: ['-1', '0'], move_route: MoveRoute{list: [
		MoveCommand{code: 41, parameters: ['niko_bulb', '0', '2', '0']},
		MoveCommand{code: 37}, MoveCommand{code: 1}, MoveCommand{code: 38}, MoveCommand{code: 0},
	]}}
}

fn test_mines_exit_dismount_through_before_cart_becomes_solid() {
	mut w := mines_exit_world()
	mut rng := MinesExitRandom{}
	// Actual map208 event 6, commands 19–22 (wait replaced by route barrier).
	mut runner := new_event_runner([
		EventCommand{code: 121, parameters: ['111','111','1']},
		EventCommand{code: 121, parameters: ['112','112','1']},
		mines_exit_dismount(), EventCommand{code: 210}, EventCommand{code: 0},
	], 6, 0, 6)
	runner.tick(mut w, EventInput{}, mut rng, 128) or { panic(err) }
	// Simulate the original scheduler order: NPC collision before player update.
	mut cart := w.entities[7]
	cart.refresh_page(w) or { panic(err) }
	w.resolve_actor_collisions(mut cart, [7]) or { panic(err) }
	w.entities[7] = cart
	assert w.player.entity.state.pos == tile_center(Vec2{114,15})
	assert w.player.entity.state.move_target == tile_center(Vec2{114,16})
	assert w.player.entity.state.ignore_npc_collision
	for _ in 0 .. 80 {
		mut p := w.player.entity
		if p.state.move_route_forcing {
			p.tick_route(mut w, mut rng) or { panic(err) }
			p.tick_motion()
			w.resolve_actor_collisions(mut p, [7]) or { panic(err) }
			w.player.entity = p
		}
		runner.tick(mut w, EventInput{}, mut rng, 128) or { panic(err) }
		if runner.finished() { break }
	}
	assert runner.finished()
	assert w.player.entity.state.pos == tile_center(Vec2{114,16})
	assert !w.player.entity.state.ignore_npc_collision
	assert !w.player.entity.state.ignore_map_collision
}

fn test_mines_exit_repair_trace_save_and_preserve_valid_position() {
	mut w := mines_exit_world()
	w.set_flag(112, false)
	w.player.entity.state.move_target = Vec2{468992, 71680}
	w.player.entity.state.pos = Vec2{500394, 165888}
	w.player.entity.state.vel = Vec2{512,0}
	assert w.recover_mines_exit_position()
	assert w.player.entity.state.pos == tile_center(Vec2{114,16})
	assert w.player.entity.old_pos == w.player.entity.state.pos
	assert w.player.entity.state.move_target == w.player.entity.state.pos
	assert w.player.entity.state.vel == Vec2{}
	assert !w.recover_mines_exit_position()
	// A valid position must not be moved even if its previous route target is stale.
	w.player.entity.state.move_target = Vec2{468992,71680}
	assert !w.recover_mines_exit_position()
	w.player.entity.state.pos = Vec2{500394,165888}
	w.tilemap.map_id = 199
	assert !w.recover_mines_exit_position()
}

fn test_forced_route_starts_immediately_and_clears_previous_wait() {
	mut w := mines_exit_world()
	mut rng := MinesExitRandom{}
	w.player.entity.state.wait_timer = 99
	w.player.entity.state.move_stuck_timer = 5
	w.player.entity.state.moving = true
	w.player.entity.prelock_direction = .up
	mut runner := new_event_runner([mines_exit_dismount(), EventCommand{code: 210}], 6,0,6)
	runner.tick(mut w, EventInput{}, mut rng, 128) or { panic(err) }
	assert w.player.entity.state.wait_timer == 0
	assert w.player.entity.state.move_stuck_timer == 0
	assert w.player.entity.prelock_direction == .none
	assert w.player.entity.state.move_target == tile_center(Vec2{114,16})
}

fn test_old_deferred_route_reproduces_wrong_tile_from_log() {
	mut w := mines_exit_world()
	mut rng := MinesExitRandom{}
	w.set_flag(112, false)
	// Reproduce the old command 209 behavior: install but do not start the route.
	w.player.entity.force_route(mines_exit_dismount().move_route or { panic('missing route') })
	mut cart := w.entities[7]
	cart.refresh_page(w) or { panic(err) }
	w.resolve_actor_collisions(mut cart, [7]) or { panic(err) }
	w.entities[7] = cart
	assert w.player_tile() == Vec2{114,16}
	mut player := w.player.entity
	player.tick_route(mut w, mut rng) or { panic(err) }
	assert player.state.move_target == Vec2{468992,71680}
	for _ in 0 .. 80 {
		player.tick_route(mut w, mut rng) or { panic(err) }
		player.tick_motion()
		w.resolve_actor_collisions(mut player, [7]) or { panic(err) }
		if !player.state.move_route_forcing { break }
	}
	w.player.entity = player
	for _ in 0 .. 50 {
		mut p := w.player.entity
		w.tilemap.keep_on_map(mut p)
		w.resolve_actor_collisions(mut p, [7]) or { panic(err) }
		w.player.entity = p
	}
	assert w.player_tile().y == 40
	assert w.player.entity.state.move_target == Vec2{468992,71680}
}
