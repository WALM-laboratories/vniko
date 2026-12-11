module gamescript

struct ActorVisualRandom {}

fn (mut r ActorVisualRandom) next_int(_n int) int {
	return 0
}

fn (mut r ActorVisualRandom) next_unit() f32 {
	return 0
}

fn test_entity_wrap_draw_cameras_preserve_entity_and_y() {
	mut m := new_tile_map(120, Vec2{30, 20})!
	m.camera = Vec2{12, 30}
	assert entity_draw_cameras(m) == [Vec2{12, 30}]
	m.wrapping = true
	assert entity_draw_cameras(m) == [Vec2{12, 30}, Vec2{-468, 30},
		Vec2{492, 30}]
}

fn test_character_aberration_only_en_and_niko_replacement() {
	mut e := Entity{
		graphic: EventGraphic{
			character_name: 'Niko_walk'
		}
	}
	mut rng := ActorVisualRandom{}
	e.tick_character_aberration(false, mut rng)
	assert e.character_aberration.timers[0] == 0
	assert actor_sheet('Niko_walk', true) == 'en_walk'
	assert actor_sheet('NPC_silver', true) == 'npc_silver'
	e.tick_character_aberration(true, mut rng)
	for i in 0 .. 3 {
		assert e.character_aberration.timers[i] == 2
		assert e.character_aberration.offsets[i] == Vec2{-1, -1}
	}
	e.tick_character_aberration(true, mut rng)
	e.tick_character_aberration(true, mut rng)
	assert e.character_aberration.offsets[0] == Vec2{}
	assert e.collectible_aberration.timers[0] == 0
}

fn test_global_parallel_runner_keeps_progress_on_transfer() {
	mut common := new_event_runner([EventCommand{ code: 106, parameters: ['20'] }], 25, -1, -1)
	common.data.wait_timer = 13
	common.data.command_index = 1
	local := new_event_runner([]EventCommand{}, 25, 0, 25)
	kept := keep_global_parallel_runners({
		25:    local
		10025: common
	})
	assert kept.len == 1
	runner := kept[10025] or { panic('missing common runner') }
	assert runner.data.wait_timer == 13
	assert runner.data.command_index == 1
	assert 25 !in kept
}
