module gamescript

struct PhotoTriggerRandom {}

fn (mut r PhotoTriggerRandom) next_int(_n int) int { return 0 }
fn (mut r PhotoTriggerRandom) next_unit() f32 { return 0.5 }

fn photo_touch_world(tile Vec2, id int, name string, route MoveRoute) GameWorld {
	mut w := GameWorld{
		tilemap: new_tile_map(134, Vec2{40, 40}) or { panic(err) }
		player: new_player(999999, 0, 0)
	}
	mut actor := new_entity(Event{
		id: id
		name: name
		x: tile.x
		y: tile.y
		pages: [EventPage{
			through: true
			trigger: 1
			graphic: EventGraphic{direction: 2, opacity: 255}
			list: [EventCommand{code: 209, parameters: ['-1', '0'], move_route: route},
				EventCommand{code: 210}, EventCommand{code: 0}]
		}]
	})
	actor.refresh_page(w) or { panic(err) }
	w.entities[id] = actor
	return w
}

fn test_photo_routes_start_on_trigger_tile_and_finish_at_center() {
	// map134 events 19 (left/up), 20 (right/up), 1 (up). The
	// inclusive 2-unit touch rect detects a trigger at either boundary.
	for i, id in [19, 20, 1] {
		tile := Vec2{[19, 17, 18][i], 10}
		mut commands := []MoveCommand{}
		if i < 2 { commands << MoveCommand{code: [2, 3][i]} }
		commands << MoveCommand{code: 4}
		commands << MoveCommand{code: 16}
		commands << MoveCommand{code: 0}
		mut w := photo_touch_world(tile, id, if i == 2 { 'light' } else { 'phototrigger' }, MoveRoute{list: commands})
		w.player.entity.state.pos = Vec2{if i == 1 { (tile.x + 1) * 4096 } else { tile.x * 4096 - 1 }, tile_center(tile).y}
		w.player.entity.state.direction = if i == 1 { .left } else { .right }
		selected := w.check_player_interaction([id], false) or { panic('photo trigger not detected') }
		assert w.player_tile() == tile
		mut runner := new_event_runner(selected.commands, id, 0, id)
		mut rng := PhotoTriggerRandom{}
		for _ in 0 .. 200 {
			runner.tick(mut w, EventInput{}, mut rng, 128) or { panic(err) }
			mut player := w.player.entity
			if player.state.move_route_forcing {
				player.tick_route(mut w, mut rng) or { panic(err) }
				player.tick_motion()
				w.resolve_actor_collisions(mut player, [id]) or { panic(err) }
				w.player.entity = player
			}
			if runner.finished() { break }
		}
		assert runner.finished()
		assert w.player.entity.state.pos == tile_center(Vec2{18, 9})
		assert w.player.entity.state.direction == .down
	}
}

fn test_interaction_alignment_preserves_offsets_and_minecart_exception() {
	mut p := new_player(999999, 0, 0)
	mut e := new_entity(Event{id: 20, name: 'lenses', x: 14, y: 11})
	e.trigger = 0
	e.state.ignore_npc_collision = false
	p.entity.state.direction = .right
	start := Vec2{13 * 4096 + 100, 11 * 4096 - 1}
	p.entity.state.pos = start
	p.align_for_interaction(e)
	assert p.entity.state.pos == Vec2{start.x, start.y + 256}
	p.entity.state.pos = start
	e.event.name = '!minecart'
	p.align_for_interaction(e)
	assert p.entity.state.pos == start
	e.event.name = 'other'
	e.trigger = 2
	p.align_for_interaction(e)
	assert p.entity.state.pos == start
}
