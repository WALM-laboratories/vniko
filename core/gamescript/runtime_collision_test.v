module gamescript

fn test_runtime_collision_forced_actor_wall_and_through() {
	mut w := GameWorld{tilemap: new_tile_map(1, Vec2{10, 10}) or { panic(err) }, player: new_player(999999, 120, 120)}
	w.tilemap.set_solid(Vec2{4, 3})
	mut e := new_entity(Event{id: 1, x: 3, y: 3})
	e.state.ignore_map_collision = false
	e.state.ignore_npc_collision = false
	e.state.pos.x += 256
	e.state.vel = Vec2{256, 0}
	w.resolve_actor_collisions(mut e, [1]) or { panic(err) }
	assert e.state.pos == tile_center(Vec2{3, 3})
	assert e.state.collision_direction != 0
	e.state.ignore_map_collision = true
	e.state.pos.x += 256
	w.resolve_actor_collisions(mut e, [1]) or { panic(err) }
	assert e.state.pos.x == tile_center(Vec2{3, 3}).x + 256
	assert e.state.collision_direction == 0
}

fn test_runtime_collision_wrapping_both_axes() {
	mut w := GameWorld{tilemap: new_tile_map(1, Vec2{10, 10}) or { panic(err) }}
	w.tilemap.wrapping = true
	mut e := new_entity(Event{id: 1})
	e.state.pos = Vec2{-256, 10 * 4096 + 512}
	w.resolve_actor_collisions(mut e, []) or { panic(err) }
	assert e.state.pos == Vec2{10 * 4096 - 256, 512}
}

fn test_runtime_collision_stationary_npc_pushes_player() {
	mut w := GameWorld{tilemap: new_tile_map(1, Vec2{10, 10}) or { panic(err) }, player: new_player(999999, 57, 56)}
	mut e := new_entity(Event{id: 1, x: 4, y: 3})
	e.state.ignore_npc_collision = false
	e.state.ignore_map_collision = false
	w.resolve_actor_collisions(mut e, [1]) or { panic(err) }
	assert e.state.pos == tile_center(Vec2{4, 3})
	assert w.player.entity.state.pos == tile_center(Vec2{3, 3})
}

fn test_runtime_collision_moving_npc_stops_at_player() {
	mut w := GameWorld{tilemap: new_tile_map(1, Vec2{10, 10}) or { panic(err) }, player: new_player(999999, 72, 56)}
	mut e := new_entity(Event{id: 1, x: 3, y: 3})
	e.state.ignore_map_collision = false
	e.state.ignore_npc_collision = false
	e.state.pos.x += 256
	e.state.vel = Vec2{256, 0}
	w.resolve_actor_collisions(mut e, [1]) or { panic(err) }
	assert e.state.pos == tile_center(Vec2{3, 3})
	assert w.player.entity.state.pos == tile_center(Vec2{4, 3})
}
