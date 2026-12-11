module gamescript

fn test_footprint_atlas_point_wrap() {
	for i, d in [Direction.down, .left, .right, .up] {
		print := new_footprint(d, Vec2{4096, 4096})
		src := print.draw(Vec2{}).source
		assert src == Rect{0, [0, 16, 32, 0][i], 16, 16}
		assert src.y + src.h <= 64
	}
}

fn test_special_pool_collision_exact_tiles() {
	mut m := new_tile_map(12, Vec2{32, 32}) or { panic(err) }
	a := new_entity(Event{ id: 7, name: '!bigpool', x: 16, y: 16 })
	m.add_pool_collision(a)
	assert m.collision.filter(it).len == 24
	assert m.tile_solid(Vec2{12, 9})
	assert m.tile_solid(Vec2{11, 11})
	assert m.tile_solid(Vec2{16, 14})
	assert !m.tile_solid(Vec2{16, 16})
	// Approach from below: collision resolves against original front edge.
	mut player := new_player(999, 16 * 16 + 8, 15 * 16)
	player.entity.state.pos.y = 15 * 4096 + 2048 - 2304
	player.entity.state.vel.y = -256
	assert m.resolve_map_collision(mut player.entity, Rect{-8, -8, 16, 16}) or { panic(err) } > 0
	assert player.entity.state.pos.y == 15 * 4096 + 2048
	mut m2 := new_tile_map(12, Vec2{32, 32}) or { panic(err) }
	b := new_entity(Event{ name: '!smallpool', x: 16, y: 16 })
	assert b.state.pos.y == tile_center(Vec2{16, 16}).y + 1024
	m2.add_pool_collision(b)
	assert m2.collision.filter(it).len == 6
	for y in 15 .. 17 {
		for x in 15 .. 18 {
			assert m2.tile_solid(Vec2{x, y})
		}
	}
}

fn test_footsplash_emission_lifetime_and_script_offsets() {
	mut w := GameWorld{
		tilemap: new_tile_map(63, Vec2{4, 4}) or { panic(err) }
		player:  new_player(999, 24, 24)
	}
	w.tilemap.counters[5] = true
	actor := w.player.entity
	w.emit_footsplash(actor)
	assert w.footsplashes.len == 0
	w.flags.set_flag(101)
	w.emit_footsplash(actor)
	assert w.footsplashes.len == 1
	pos := w.footsplashes[0].pos
	handle_game_script(mut w, 'Script.fix_footsplashes(-59,0)', 0) or { panic(err) }
	assert w.footsplashes[0].pos == pos + Vec2{-59 * 4096, 0}
	for _ in 0 .. 42 {
		w.tick_footsplashes()
	}
	assert w.footsplashes.len == 1
	w.tick_footsplashes()
	assert w.footsplashes.len == 0
}

fn test_remaining_script_dispatch_parameters() {
	mut w := GameWorld{}
	for i, s in ['GlitchPixelEffect()', 'GlitchPixelEffectLong()', 'GlitchPixelEffectWeak()',
		'GlitchPixelEffectWeakest()', 'GlitchPixelEffectWeakLong()'] {
		handle_game_script(mut w, s, 0) or { panic(err) }
		effect := w.effects.last()
		assert effect.kind == 'screen_glitch'
		assert effect.args == [['20', '1'], ['40', '1'], ['20', '0.1'],
			['40', '0.02'], ['40', '0.1']][i]
	}
	for h, expected in {
		0:  3
		5:  3
		6:  0
		11: 0
		12: 1
		16: 1
		17: 2
		23: 2
	} {
		assert watcher_period(h) == expected
	}
	step_script := "$game_temp.footstep_sfx = \\\n['step_tile_soft',\\\n   'step_wood',\\\n   'step_grate_soft']"
	handle_game_script(mut w, step_script, 0) or { panic(err) }
	steps := w.tilemap.override_steps or { panic('missing step override') }
	assert steps[0] == ['step_tile_soft01', 'step_tile_soft02', 'step_tile_soft03',
		'step_tile_soft04']
	for s, kind in {
		'watcher_tell_time':      'watcher_clock'
		'$scene = Scene_Map.new': 'close_inventory'
		'Oneshot.shake':          'shake_game_window'
	} {
		handle_game_script(mut w, s, 0) or { panic(err) }
		assert w.effects.last().kind == kind
	}
}

struct BarrensRandom {}

fn (mut r BarrensRandom) next_int(_n int) int {
	return 0
}

fn (mut r BarrensRandom) next_unit() f32 {
	return 0.5
}

fn test_pool_turn_route_timing() {
	mut w := GameWorld{}
	mut rng := BarrensRandom{}
	// map19 event4: !bigpool, 4 clockwise turns, frequency 5, repeat.
	mut actor := new_entity(Event{ name: '!bigpool' })
	actor.state.direction = .down
	actor.move_frequency = 5
	actor.move_type = 3
	actor.state.move_route = MoveRoute{
		repeating: true
		list:      [MoveCommand{ code: 20 }, MoveCommand{ code: 20 },
			MoveCommand{ code: 20 }, MoveCommand{ code: 20 },
			MoveCommand{ code: 0 }]
	}
	for _ in 0 .. 30 {
		actor.tick_motion()
		actor.tick_route(mut w, mut rng) or { panic(err) }
		assert actor.state.direction == .down
	}
	actor.tick_motion()
	actor.tick_route(mut w, mut rng) or { panic(err) }
	assert actor.state.direction == .left
	assert actor.state.stop_timer == 0
	for _ in 0 .. 30 {
		actor.tick_motion()
		actor.tick_route(mut w, mut rng) or { panic(err) }
		assert actor.state.direction == .left
	}
	actor.tick_motion()
	actor.tick_route(mut w, mut rng) or { panic(err) }
	assert actor.state.direction == .up
	actor.state.stop_timer = 40
	actor.state.move_route_index = 4
	actor.tick_route(mut w, mut rng) or { panic(err) }
	assert actor.state.move_route_index == 0
	assert actor.state.stop_timer == 40
}

fn test_autonomous_approach_tries_other_axis() {
	mut w := GameWorld{
		tilemap: new_tile_map(14, Vec2{8, 8}) or { panic(err) }
		player:  new_player(999, 88, 56)
	}
	mut e := new_entity(Event{ id: 1, x: 2, y: 2 })
	e.state.ignore_map_collision = false
	e.move_type = 2
	e.move_frequency = 6
	e.state.stop_timer = 1
	w.tilemap.set_solid(Vec2{3, 2})
	mut rng := BarrensRandom{}
	e.tick_route(mut w, mut rng) or { panic(err) }
	assert e.state.direction == .down
	assert e.state.moving
	assert e.state.move_target == tile_center(Vec2{2, 3})
}

fn test_water_sprite_solid_but_animation_through() {
	mut w := GameWorld{
		tilemap: new_tile_map(12, Vec2{8, 8}) or { panic(err) }
	}
	mut e := new_entity(Event{
		id:    33
		x:     3
		y:     3
		pages: [
			EventPage{
				graphic: EventGraphic{
					character_name: 'water_waves_blue'
					direction:      2
					opacity:        255
				}
			},
		]
	})
	e.refresh_page(w) or { panic(err) }
	assert !e.state.ignore_npc_collision
	w.tilemap.register_water_sprite(mut e)
	assert w.tilemap.tile_solid(Vec2{3, 3})
	assert e.state.ignore_npc_collision && e.state.ignore_map_collision
	assert e.event.pages[0].through
}
