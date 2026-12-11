module gamescript

fn test_contacts_animation_never_reads_fifth_column() {
	mut c := new_contacts_window([CharProfileInfo{unlock_id: 'prophet', walksprite_id: 'blue_npc_prophet'}], ['prophet'])
	for i in 0 .. 150 {
		assert c.walk_timer == i % 48
		sprites := c.walk_sprites(Vec2{64, 128})
		assert sprites.len == 4
		for j, sprite in sprites {
			assert sprite.source.x == (i % 48 / 12) * 16
			assert sprite.source.x + sprite.source.w <= 64
			assert sprite.source.y == j * 32
		}
		c.tick_animation()
	}
	assert contacts_face_area == Rect{6, 222, 48, 48}
	assert contacts_chooser_area == Rect{4, 6, 416, 16}
}

fn test_player_footprints_timing_surface_and_expiration() {
	mut w := GameWorld{tilemap: new_tile_map(14, Vec2{4, 4}) or { panic(err) }, player: new_player(999, 24, 24)}
	w.tilemap.counters[5] = true
	w.player.entity.old_pos = w.player.entity.state.pos - Vec2{256, 0}
	w.player.entity.state.direction = .right
	for _ in 0 .. 15 { w.tick_player_footprints(PlayerInput{}) }
	assert w.footprints.len == 0
	w.tick_player_footprints(PlayerInput{})
	assert w.footprints.len == 1
	assert w.footprints[0].source == Rect{0, 32, 16, 16}
	assert w.footprints[0].pos == w.player.entity.state.pos
	for _ in 0 .. 7 { w.tick_player_footprints(PlayerInput{run: true}) }
	assert w.footprints.len == 1
	w.tick_player_footprints(PlayerInput{run: true})
	assert w.footprints.len == 2
	actor := w.player.entity
	w.flags.set_flag(101)
	w.emit_footprint(actor)
	assert w.footprints.len == 2
	w.flags.unset_flag(101)
	w.flags.set_flag(111)
	w.emit_footprint(actor)
	assert w.footprints.len == 2
	w.flags.unset_flag(111)
	w.tilemap.counters[5] = false
	w.emit_footprint(actor)
	assert w.footprints.len == 2
	w.player.entity.old_pos = w.player.entity.state.pos
	w.player.footprint_timer = 7
	w.tick_player_footprints(PlayerInput{run: true})
	assert w.player.footprint_timer == 0
	for _ in 0 .. 63 { w.tick_footprints() }
	assert w.footprints.len == 2
	assert w.footprints[0].opacity == 3
	w.tick_footprints()
	assert w.footprints.len == 0
}
