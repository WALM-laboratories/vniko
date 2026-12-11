module gamescript

struct RoombaTestRandom {}

fn (mut r RoombaTestRandom) next_int(n int) int {
	return 0
}

fn (mut r RoombaTestRandom) next_unit() f32 {
	return 0.0
}

fn roomba_test_world() GameWorld {
	mut w := GameWorld{
		tilemap: new_tile_map(130, Vec2{20, 20}) or { panic(err) }
		player: new_player(999999, 56, 56)
	}
	w.flags.set_flag(flag_on_roomba)
	w.player.entity.state.direction = .right
	return w
}

fn test_roomba_turns_after_six_blocked_ticks_and_leaves_wall() {
	mut w := roomba_test_world()
	mut rng := RoombaTestRandom{}
	w.tilemap.set_solid(Vec2{4, 3})
	start := w.player.entity.state.pos
	w.move_player(PlayerInput{}, [], mut rng) or { panic(err) }
	assert w.player.entity.state.pos == start
	assert w.player.roomba_blocked(.right)
	for _ in 0 .. 5 {
		w.move_player(PlayerInput{}, [], mut rng) or { panic(err) }
		assert w.player.entity.state.direction == .right
	}
	w.move_player(PlayerInput{}, [], mut rng) or { panic(err) }
	assert w.player.entity.state.direction == .up
	assert w.player.entity.state.pos == start
	w.move_player(PlayerInput{}, [], mut rng) or { panic(err) }
	assert w.player.entity.state.pos == start + Vec2{0, -512}
}

fn test_roomba_random_turn_in_open_space() {
	mut w := roomba_test_world()
	mut rng := RoombaTestRandom{}
	start := w.player.entity.state.pos
	for _ in 0 .. 30 {
		w.move_player(PlayerInput{}, [], mut rng) or { panic(err) }
		assert w.player.entity.state.direction == .right
	}
	w.move_player(PlayerInput{}, [], mut rng) or { panic(err) }
	assert w.player.entity.state.direction == .up
	assert w.player.entity.state.pos == start + Vec2{31 * 512, 0}
	w.move_player(PlayerInput{}, [], mut rng) or { panic(err) }
	assert w.player.entity.state.pos == start + Vec2{31 * 512, -512}
}

fn test_roomba_manual_steering_pause_and_dismount() {
	mut w := roomba_test_world()
	mut rng := RoombaTestRandom{}
	for _ in 0 .. 40 {
		w.move_player(PlayerInput{down: true}, [], mut rng) or { panic(err) }
		assert w.player.entity.state.direction == .down
		assert w.player.roomba_auto_timer == 1
	}
	start := w.player.entity.state.pos
	for input in [PlayerInput{in_script: true}, PlayerInput{menu_open: true}, PlayerInput{map_transition: true}] {
		w.move_player(input, [], mut rng) or { panic(err) }
		assert w.player.entity.state.pos == start
		assert w.player.roomba_auto_timer == 1
	}
	w.flags.set_flag(11)
	w.move_player(PlayerInput{}, [], mut rng) or { panic(err) }
	assert w.player.entity.state.pos == start
	w.flags.unset_flag(11)
	w.flags.unset_flag(flag_on_roomba)
	w.move_player(PlayerInput{}, [], mut rng) or { panic(err) }
	assert w.player.entity.state.pos == start
	w.move_player(PlayerInput{right: true}, [], mut rng) or { panic(err) }
	assert w.player.entity.state.pos == start + Vec2{256, 0}
}
