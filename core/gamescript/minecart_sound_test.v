module gamescript

struct MinecartSoundRandom {}

fn (mut r MinecartSoundRandom) next_int(_n int) int { return 0 }
fn (mut r MinecartSoundRandom) next_unit() f32 { return 0.0 }

fn minecart_sound_map() TileMapManager {
	mut m := new_tile_map(1, Vec2{4, 4}) or { panic(err) }
	m.terrain = []u8{len: 16, init: 1}
	m.tileset = TilesetInfoJson{
		step_sounds: [['step_gravel']]
		step_volumes: [f32(0.5)]
	}
	return m
}

fn minecart_next_step(mut p Player, m TileMapManager, flags FlagManager) AudioFile {
	mut rng := MinecartSoundRandom{}
	p.entity.old_pos = p.entity.state.pos - Vec2{256, 0}
	p.entity.state.frame_timer = 9
	return p.tick_walk_animation(PlayerInput{}, m, flags, FlagContext{}, mut rng)
}

fn test_minecart_sound_alternates_and_restores_terrain_steps() {
	mut p := new_player(1, 24, 24)
	m := minecart_sound_map()
	mut flags := new_flag_manager(false)
	assert flags.set_flag(112)
	first := minecart_next_step(mut p, m, flags)
	assert first.name == 'wheel_squeak1'
	assert first.pitch == 120
	assert first.volume == 35
	assert minecart_next_step(mut p, m, flags).name == ''
	second := minecart_next_step(mut p, m, flags)
	assert second.name == 'wheel_squeak1'
	assert second.pitch == 130
	assert second.volume == 35
	assert flags.unset_flag(112)
	assert minecart_next_step(mut p, m, flags).name == ''
	walk := minecart_next_step(mut p, m, flags)
	assert walk.name == 'step_gravel'
	assert walk.pitch == 85
	assert walk.volume == 35
}

fn test_minecart_sound_requires_motion_and_terrain_sample() {
	mut p := new_player(1, 24, 24)
	mut flags := new_flag_manager(false)
	assert flags.set_flag(112)
	mut rng := MinecartSoundRandom{}
	m := minecart_sound_map()
	p.entity.state.frame_timer = 9
	assert p.tick_walk_animation(PlayerInput{}, m, flags, FlagContext{}, mut rng).name == ''
	mut silent_map := minecart_sound_map()
	silent_map.terrain = []u8{len: 16}
	assert minecart_next_step(mut p, silent_map, flags).name == ''
	assert !p.wheel_squeak
}
