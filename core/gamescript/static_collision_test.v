module gamescript

fn test_static_collision_tile_and_never_hash() {
	mut w := GameWorld{
		tilemap: new_tile_map(240, Vec2{20, 20}) or { panic(err) }
		player:  new_player(999999, 8, 8)
	}
	mut e := new_entity(Event{
		id:    1
		name:  'water'
		x:     5
		y:     5
		pages: [
			EventPage{
				graphic: EventGraphic{
					character_name: 'water_waves_green2'
				}
				trigger: 4
				list:    [EventCommand{ code: 355 }, EventCommand{ code: 0 }]
			},
		]
	})
	e.refresh_page(w) or { panic(err) }
	assert !e.state.ignore_npc_collision
	w.tilemap.register_static_collision(mut e)
	assert w.tilemap.tile_solid(Vec2{5, 5})
	assert e.never_hash && e.static_tile_collision && e.state.ignore_npc_collision
		&& e.state.ignore_map_collision
	assert e.state.active && e.commands.len == 2
	e.refresh_page(w) or { panic(err) }
	assert e.state.ignore_npc_collision
}

fn test_static_collision_keeps_interaction_and_movement() {
	mut w := GameWorld{
		tilemap: new_tile_map(27, Vec2{20, 20}) or { panic(err) }
	}
	for pg in [
		EventPage{
			trigger: 0
			list:    [EventCommand{ code: 101 }, EventCommand{ code: 0 }]
		},
		EventPage{
			move_type: 1
		},
		EventPage{
			move_type:  3
			move_route: MoveRoute{
				list: [MoveCommand{ code: 1 }]
			}
		},
		EventPage{
			condition: EventCondition{
				switch1_valid: true
				switch1_id:    50
			}
		},
	] {
		mut e := new_entity(Event{ id: 1, x: 5, y: 5, pages: [pg] })
		e.refresh_page(w) or { panic(err) }
		w.tilemap.register_static_collision(mut e)
		assert !e.never_hash
		assert !w.tilemap.tile_solid(Vec2{5, 5})
	}
}

fn test_static_through_no_new_wall() {
	mut w := GameWorld{
		tilemap: new_tile_map(1, Vec2{20, 20}) or { panic(err) }
	}
	mut e := new_entity(Event{
		id:    1
		x:     5
		y:     5
		pages: [EventPage{ through: true }]
	})
	e.refresh_page(w) or { panic(err) }
	w.tilemap.register_static_collision(mut e)
	assert e.never_hash && !e.static_tile_collision
	assert !w.tilemap.tile_solid(Vec2{5, 5})
}

fn test_static_collision_restore_old_save_at_spawn() {
	mut w := GameWorld{
		tilemap: new_tile_map(240, Vec2{20, 20}) or { panic(err) }
	}
	mut e := new_entity(Event{ id: 1, x: 5, y: 5, pages: [EventPage{}] })
	e.refresh_page(w) or { panic(err) }
	old := e.state
	w.tilemap.register_static_collision(mut e)
	e.restore(old, 1, false) or { panic(err) }
	assert e.state.ignore_map_collision && e.state.ignore_npc_collision
	mut forcing := old
	forcing.move_route_forcing = true
	e.restore(forcing, 1, false) or { panic(err) }
	assert !e.state.ignore_map_collision && !e.state.ignore_npc_collision
}
