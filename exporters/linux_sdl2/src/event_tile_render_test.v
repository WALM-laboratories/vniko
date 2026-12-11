module main

import core.gamescript

fn test_event_tile_uses_last_tileset_rpg_mapping() {
	set_a := gamescript.new_tile_set(1, 'tilesets/a.tsx', gamescript.Vec2{16, 16}, 200, 10,
		'Content/Tilesets/a.png', gamescript.Vec2{160, 320}) or { panic(err) }
	set_b := gamescript.new_tile_set(1001, 'tilesets/b.tsx', gamescript.Vec2{16, 16}, 200, 10,
		'Content/Tilesets/b.png', gamescript.Vec2{160, 320}) or { panic(err) }
	draw := resolve_event_tile_sprite([set_a, set_b], 421, gamescript.Vec2{32, 48}, 0.5) or {
		panic(err)
	}
	assert draw.asset == 'Tilesets/b'
	assert draw.source == gamescript.Rect{96, 48, 16, 16}
	assert draw.position == gamescript.Vec2{48, 80}
	assert draw.opacity == f32(0.5)
}

fn test_event_tile_requires_loaded_tileset() {
	resolve_event_tile_sprite([]gamescript.TileSet{}, 421, gamescript.Vec2{}, 1) or {
		assert err.msg().contains('no tilesets loaded')
		return
	}
	assert false
}
