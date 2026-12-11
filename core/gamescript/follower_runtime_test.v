module gamescript

struct FollowerTestRandom {}
fn (mut r FollowerTestRandom) next_int(n int) int { return 0 }
fn (mut r FollowerTestRandom) next_unit() f32 { return 0 }

fn test_follower_party_command_creates_visible_alula_and_removes_her() {
	mut w := GameWorld{player: new_player(999999, 24, 40)}
	mut rng := FollowerTestRandom{}
	mut runner := new_event_runner([EventCommand{code: 129, parameters: ['2', '0']}, EventCommand{code: 129, parameters: ['2', '0']}], 5, 0, 5)
	runner.tick(mut w, EventInput{}, mut rng, 100) or { panic(err) }
	assert w.followers == [2]
	assert w.follower_manager.active.len == 1
	actor := w.follower_manager.active[0].draw_entity() or { panic('missing Alula') }
	assert actor.graphic.character_name == 'green_npc_alula'
	assert actor.graphic.opacity == 255
	assert actor.state.active && actor.never_hash
	assert actor.state.ignore_map_collision && actor.state.ignore_npc_collision
	assert actor.state.pos == w.player.entity.state.pos
	assert w.entities.len == 0
	mut remove := new_event_runner([EventCommand{code: 129, parameters: ['2', '1']}], 5, 0, 5)
	remove.tick(mut w, EventInput{}, mut rng, 100) or { panic(err) }
	assert w.followers.len == 0
	assert w.follower_manager.active.len == 0
}

fn test_follower_runtime_tracks_player_and_resets_after_transfer() {
	mut w := GameWorld{player: new_player(999999, 24, 40), followers: [2, 3, 6, 7, 8]}
	w.spawn_followers() or { panic(err) }
	assert w.follower_manager.active.len == 5
	for i in 0 .. 100 {
		w.player.entity.state.pos.x += 512
		w.player.entity.state.frame_index = i % 4
		w.player.entity.state.direction = .right
		w.tick_followers()
	}
	assert w.follower_manager.active[0].state.pos.x > 24 * 256
	assert w.follower_manager.active[0].state.pos.x < w.player.entity.state.pos.x
	assert w.follower_manager.active[0].state.pos.x > w.follower_manager.active[1].state.pos.x
	w.change_follower(2, false) or { panic(err) }
	assert w.follower_manager.active[0].kind == .rue
	assert w.follower_manager.active[0].target_id == -1
	w.player.entity.state.pos = Vec2{10000, 20000}
	w.spawn_followers() or { panic(err) }
	assert w.followers == [3, 6, 7, 8]
	for f in w.follower_manager.active {
		assert f.state.pos == w.player.entity.state.pos
		assert f.tracked.len == 0
	}
}

fn test_follower_runtime_restores_party_without_changing_save_ids() {
	mut w := GameWorld{player: new_player(999999, 24, 40), followers: [2, 7]}
	w.spawn_followers() or { panic(err) }
	w.followers = [8]
	w.spawn_followers() or { panic(err) }
	assert w.followers == [8]
	assert w.follower_manager.active.len == 1
	actor := w.follower_manager.active[0].draw_entity() or { panic('missing Proto') }
	assert actor.graphic.character_name == 'blue_npc_prototype'
	assert actor.state.pos == w.player.entity.state.pos
}
