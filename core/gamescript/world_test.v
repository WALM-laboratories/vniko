module gamescript

fn test_line_collisions_and_hash() {
	floor := new_map_line(Vec2{0, 4096}, Vec2{8192, 4096}, 1) or { panic(err) }
	assert floor.slope == .floor
	assert floor.hash_indices(Vec2{16, 16}, Vec2{4, 4}) or { panic(err) } == [4, 5, 6]
	hit := floor.collide(Vec2{2048, 3800}, Vec2{2048, 3000}, Rect{-2, -2, 4, 4})
	assert hit.hit
	assert hit.pos.equals(Vec2{2048, 3584})
	assert hit.direction == .down
	assert !floor.collide(Vec2{2048, 1000}, Vec2{2048, 900}, Rect{-2, -2, 4, 4}).hit
	ceiling := new_map_line(Vec2{8192, 4096}, Vec2{0, 4096}, 2) or { panic(err) }
	assert ceiling.collide(Vec2{2048, 4400}, Vec2{2048, 5200}, Rect{-2, -2, 4, 4}).pos.y == 4608
	wall := new_map_line(Vec2{4096, 8192}, Vec2{4096, 0}, 3) or { panic(err) }
	assert wall.collide(Vec2{3800, 2048}, Vec2{3000, 2048}, Rect{-2, -2, 4, 4}).pos.x == 3584
	west := new_map_line(Vec2{4096, 0}, Vec2{4096, 8192}, 4) or { panic(err) }
	assert west.collide(Vec2{4400, 2048}, Vec2{5200, 2048}, Rect{-2, -2, 4, 4}).pos.x == 4608
	mut m := new_tile_map(1, Vec2{4, 4}) or { panic(err) }
	m.set_collision_lines([floor]) or { panic(err) }
	mut e := Entity{
		state:   EntitySaveData{
			pos: Vec2{2048, 3800}
			vel: Vec2{0, 800}
		}
		old_pos: Vec2{2048, 3000}
	}
	// The line spans row 1, which the local collision box overlaps.
	assert m.resolve_map_collision(mut e, Rect{-2, -2, 4, 4}) or { panic(err) } == 1
	assert e.state.pos.y == 3584
	assert e.state.collision_direction == 2
	assert e.state.vel.equals(Vec2{})
}

fn test_tile_collision() {
	mut m := new_tile_map(1, Vec2{4, 4}) or { panic(err) }
	m.set_solid(Vec2{1, 1})
	mut e := Entity{
		state: EntitySaveData{
			pos: Vec2{3900, 6144}
			vel: Vec2{300, 0}
		}
	}
	assert m.resolve_map_collision(mut e, Rect{-2, -2, 4, 4}) or { panic(err) } == 1
	assert e.state.pos.x == 3584
	assert e.state.collision_direction == 8
}

fn test_tileset_and_layer() {
	mut s := new_tile_set(1, 'autotiles/a.tsx', Vec2{16, 16}, 96, 8, '../Content/autotiles/a.png', Vec2{128, 192}) or {
		panic(err)
	}
	mut l := parse_tile_layer('Ground', Vec2{2, 2}, 'csv', '1, 2,\n 0, 3') or { panic(err) }
	assert l.tile_id(1, 0) or { panic(err) } == 2
	assert l.rpgmaker_tile_id(1, 0, [s]) or { panic(err) } == 1
	assert (s.source_rect(2) or { panic(err) }).equals(Rect{16, 0, 16, 16})
	for _ in 0 .. 17 {
		s.tick()
	}
	assert s.frame == 1
	assert (s.source_rect(2) or { panic(err) }).y == 96
	draws := l.visible_tiles([s], Vec2{}, Vec2{16, 16}, false, 0.5) or { panic(err) }
	assert draws.len == 3
	assert draws[0].opacity == 0.5
	l.set_tile_id(0, 0, 0) or { panic(err) }
	assert (l.visible_tiles([s], Vec2{}, Vec2{16, 16}, false, 1) or { panic(err) }).len == 2
}

fn test_follower_chain() {
	mut m := FollowerManager{}
	start := FollowerState{0, Vec2{}, .right}
	m.add(.alula, 11, start)
	m.add(.rue, 12, start)
	m.add(.rue, 13, start)
	assert m.party.len == 2
	assert m.active[1].target_id == 11
	for i in 0 .. 40 {
		m.tick(FollowerState{1, Vec2{i * 512, 0}, .right})
	}
	assert m.active[0].state.pos.x > 0
	assert m.active[0].state.pos.x > m.active[1].state.pos.x
	m.remove(.alula)
	assert m.active[0].target_id == -1
	assert !m.in_party(.alula)
	assert m.in_party(.rue)
	m.load([.proto, .cedric])
	m.spawn([21, 22], start) or { panic(err) }
	assert m.active[1].target_id == 21
}

fn test_panorama() {
	mut p := new_panorama('panoramas/green_water', Vec2{320, 240}) or { panic(err) }
	assert p.kind == .animated_water
	for _ in 0 .. 86 {
		p.tick()
	}
	assert p.front == 'panoramas/green_water2'
	assert p.back == 'panoramas/green_water1'
	assert p.alpha == 3
	layers := p.draw_layers(Vec2{10, 20}, Vec2{}, Vec2{1, 1}, Vec2{16, 16}, GameTone{}) or {
		panic(err)
	}
	assert layers.len == 2
	assert layers[0].offset.equals(Vec2{-10, -20})
	assert p.save().name == 'panoramas/green_water'
}

fn test_small_animations() {
	mut f := new_footprint(.up, Vec2{2560, 5120})
	assert f.source.y == 64
	assert f.draw(Vec2{}).source.y == 0
	for _ in 0 .. 64 {
		f.tick()
	}
	assert f.dead
	mut s := new_footsplash(.left, Vec2{})
	assert s.pos.equals(Vec2{1024, 1536})
	for _ in 0 .. 43 {
		s.tick()
	}
	assert s.dead
	assert s.frame == 20
	mut b := new_moodbubble(.frustration, Vec2{}, 32)
	for _ in 0 .. 4 {
		b.tick(Vec2{256, 0})
	}
	assert b.offset_y == -37
	assert b.source.y == 48
	for _ in 0 .. 37 {
		b.tick(Vec2{})
	}
	assert b.dead
	mut n := TWMNiko{}
	for _ in 0 .. 16 {
		n.tick(100)
	}
	assert n.pos.y == 8
	assert n.draw()[0].asset.ends_with('niko2')
	assert n.draw()[1].blend == .additive
}

struct WorldTestRandom {}

fn (mut r WorldTestRandom) next_int(n int) int {
	return 0
}

fn (mut r WorldTestRandom) next_unit() f32 {
	return 0
}

fn test_document_letter() {
	mut rng := WorldTestRandom{}
	mut d := new_document_letter('A', 8, true, [`Z`], mut rng)
	assert d.display == 'Z'
	assert d.timer == 15
	for _ in 0 .. 15 {
		d.tick([`Q`], mut rng)
	}
	assert d.display == 'Q'
	assert d.width == 8
	space := new_document_letter(' ', 5, true, [`X`], mut rng)
	assert !space.glitched
}

fn test_diagonal_line_and_tile_corner() {
	line := new_map_line(Vec2{0, 0}, Vec2{8192, 4096}, 9) or { panic(err) }
	result := line.collide(Vec2{4096, 2200}, Vec2{4096, 1200}, Rect{-2, -2, 4, 4})
	assert result.hit
	assert result.pos.x > 4096
	assert result.pos.y < 2200
	mut m := new_tile_map(1, Vec2{4, 4}) or { panic(err) }
	m.set_solid(Vec2{1, 1})
	m.set_solid(Vec2{1, 0})
	mut e := Entity{
		state: EntitySaveData{
			pos: Vec2{3900, 3900}
			vel: Vec2{400, 300}
		}
	}
	assert m.resolve_tile_collision(Rect{4096, 4096, 4096, 4096}, mut e, Rect{-2, -2, 4, 4}, Vec2{1, 1},
		true)
	assert e.state.pos.x == 3584
	assert e.state.collision_direction == 8
}
