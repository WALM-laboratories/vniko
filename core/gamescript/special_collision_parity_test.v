module gamescript

fn test_special_pool_children_and_page_conditions() {
	mut world := GameWorld{tilemap: new_tile_map(73, Vec2{80, 80}) or { panic(err) }, player: new_player(999999, 8, 8)}
	mut actor := new_entity(Event{id: 42, name: '!specialpool', x: 37, y: 64, pages: [EventPage{graphic: EventGraphic{character_name: 'blue_pool_special', direction: 2, opacity: 255}, move_type: 3, list: [EventCommand{code: 101}, EventCommand{code: 0}]}, EventPage{condition: EventCondition{switch1_valid: true, switch1_id: 50}, through: true}]})
	mut ids := collision_entity_ids([actor.event, Event{id: 99}])
	mut children := actor.make_special_collision_children(mut ids)
	assert children.len == 6
	assert ids.last == 105
	actor.refresh_page(world) or { panic(err) }
	assert actor.state.ignore_npc_collision
	assert actor.event.pages[0].through
	assert actor.graphic.character_name == 'blue_pool_special'
	assert actor.move_type == 3
	for i, mut child in children {
		child.refresh_page(world) or { panic(err) }
		assert child.state.id == 100 + i
		assert child.special_collision_parent == 42
		assert child.current_tile() == Vec2{37, 64} + special_collision_offsets('!specialpool')[i]
		assert child.graphic.character_name == ''
		assert !child.state.ignore_npc_collision
		assert child.move_type == 0
		assert child.commands == actor.commands
		world.entities[child.state.id] = child
	}
	mut mover := new_entity(Event{id: 9, x: 35, y: 64})
	mover.state.ignore_npc_collision = false
	mover.state.ignore_map_collision = false
	assert !world.passable(mover, Vec2{36,64})
	assert world.passable(mover, Vec2{35,64})
	world.flags.set_flag(50)
	for mut child in children {
		child.refresh_page(world) or { panic(err) }
		assert child.state.ignore_npc_collision
		world.entities[child.state.id] = child
	}
	assert world.passable(mover, Vec2{36,64})
}

fn test_special_collision_layouts_and_diagonal_paths() {
	assert special_collision_offsets('!bed') == [Vec2{0,0},Vec2{0,-1}]
	assert special_collision_offsets('!lens').len == 2
	assert special_collision_offsets('!glitch').len == 2
	assert special_collision_offsets('!vendor').len == 3
	assert special_collision_offsets('!bigpool').len == 0
	mut world := GameWorld{tilemap: new_tile_map(1, Vec2{10,10}) or { panic(err) }, player: new_player(999999, 8,8)}
	mut mover := new_entity(Event{id: 1, x: 3, y: 3})
	mover.state.ignore_map_collision = false
	mover.state.ignore_npc_collision = false
	assert world.diagonal_passable(mover, Vec2{1,1})
	world.tilemap.set_solid(Vec2{4,3})
	assert world.diagonal_passable(mover, Vec2{1,1})
	world.tilemap.set_solid(Vec2{3,4})
	assert !world.diagonal_passable(mover, Vec2{1,1})
	mut cart := new_entity(Event{id: 2, name: '!minecart', x: 6, y: 6})
	cart.state.ignore_npc_collision = false
	world.entities[2] = cart
	assert !world.passable(mover, Vec2{5,6})
	assert world.passable(mover, Vec2{4,6})
}

fn test_pool_sprite_does_not_add_fake_center_collision() {
	mut world := GameWorld{tilemap: new_tile_map(19, Vec2{32,32}) or { panic(err) }}
	for name in ['!bigpool', '!smallpool'] {
		mut actor := new_entity(Event{id: 5, name: name, x: 16, y: 16, pages: [EventPage{}]})
		mut ids := CollisionEntityIds{last: 5}
		assert actor.make_special_collision_children(mut ids).len == 0
		actor.refresh_page(world) or { panic(err) }
		assert actor.state.ignore_npc_collision
		assert actor.state.ignore_map_collision
		assert actor.event.pages[0].through
	}
}

fn test_special_pool_side_interaction_and_player_collision() {
	mut world := GameWorld{tilemap: new_tile_map(73, Vec2{80,80}) or { panic(err) }, player: new_player(999999, 35*16+8,64*16+8)}
	mut pool := new_entity(Event{id: 42, name: '!specialpool', x: 37, y: 64, pages: [EventPage{list: [EventCommand{code: 101},EventCommand{code: 0}]}]})
	mut counter := CollisionEntityIds{last: 42}
	mut children := pool.make_special_collision_children(mut counter)
	mut ids := []int{}
	for mut child in children {
		child.refresh_page(world) or { panic(err) }
		world.entities[child.state.id] = child
		ids << child.state.id
	}
	world.player.entity.state.direction = .right
	selected := world.check_player_interaction(ids, true) or { panic('pool is not interactable from side') }
	assert selected.state.id == 43
	assert selected.commands[0].code == 101
	mut rng := CollisionParityRandom{}
	for _ in 0 .. 20 {
		world.move_player(PlayerInput{right: true}, ids, mut rng) or { panic(err) }
	}
	assert world.player.entity.state.pos == tile_center(Vec2{35,64})
}

struct CollisionParityRandom {}
fn (mut r CollisionParityRandom) next_int(_n int) int { return 0 }
fn (mut r CollisionParityRandom) next_unit() f32 { return 0.5 }
