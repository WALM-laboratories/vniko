module gamescript

fn test_lens_crate_side_depth() {
	m := new_tile_map(99, Vec2{30, 30})!
	mut crate := new_entity(Event{id: 20, name: 'lenses', x: 14, y: 11})
	crate.graphic = EventGraphic{character_name: 'red_elevator', opacity: 255}
	crate.state.ignore_npc_collision = false
	mut player := new_player(999999, 0, 0).entity
	for side in [-1, 1] {
		for dy in [-4, -1, 0, 1, 4] {
			player.state.pos = crate.state.pos + Vec2{side * 16 * 256, dy * 256}
			assert crate_adjusted_draw_bottom(crate, player, m) <= player.draw_bottom(m)
		}
	}
	// Behind the crate: keep original occlusion. In front: unchanged depth.
	for offset in [Vec2{0, -16}, Vec2{-16, -8}, Vec2{0, 16}, Vec2{40, -1}] {
		player.state.pos = crate.state.pos + offset.scale(256)
		assert crate_adjusted_draw_bottom(crate, player, m) == crate.draw_bottom(m)
	}
	player.state.pos = crate.state.pos + Vec2{-4096, -256}
	other_map := new_tile_map(48, Vec2{80, 80})!
	assert crate_adjusted_draw_bottom(crate, player, other_map) == crate.draw_bottom(other_map)
	crate.always_on_top = true
	assert crate_adjusted_draw_bottom(crate, player, m) == 2147483647
}
