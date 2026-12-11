module gamescript

struct FastTravelVisualRandom {}

fn (mut r FastTravelVisualRandom) next_int(upper int) int {
	return 0
}

fn (mut r FastTravelVisualRandom) next_unit() f32 {
	return 0.0
}

fn test_fast_travel_visuals_respect_solstice_and_channel_timers() {
	mut rng := FastTravelVisualRandom{}
	mut m := FastTravelMenu{
		state: .open
		minimap: [MinimapInfo{map_id: -1}, MinimapInfo{map_id: 12, image: 'barrens_12'}]
		image_sizes: {'barrens_12': Vec2{24, 36}}
	}
	m.init_visuals(mut rng) or { panic(err) }
	assert m.minimap_glitches.len == 2
	assert m.minimap_glitches[0].size == Vec2{16, 16}
	assert m.minimap_glitches[1].size == Vec2{24, 36}
	assert m.minimap_glitches[1].strength == 24
	m.tick_visuals(false, mut rng)
	assert m.channel_offsets() == [Vec2{-1, -1}, Vec2{-1, -1}, Vec2{-1, -1}]
	assert m.minimap_glitches[1].remaining == 0
	m.tick_visuals(true, mut rng)
	assert m.minimap_glitches[1].remaining == 20
	m.tick_visuals(true, mut rng)
	assert m.channel_offsets() == [Vec2{}, Vec2{}, Vec2{}]
	m.tick_visuals(true, mut rng)
	assert m.channel_offsets() == [Vec2{-2, -2}, Vec2{-2, -2}, Vec2{-2, -2}]
	assert m.minimap_glitches[1].slices(Vec2{}).len > 1
	m.state = .closed
	before := m.minimap_glitches[1].remaining
	m.tick_visuals(true, mut rng)
	assert m.minimap_glitches[1].remaining == before
}
