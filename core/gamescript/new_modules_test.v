module gamescript

import json

struct FixedRandom {}

fn (mut r FixedRandom) next_int(upper_exclusive int) int {
	return upper_exclusive / 2
}

fn (mut r FixedRandom) next_unit() f32 {
	return 0.5
}

fn test_music_notes() {
	mut rng := FixedRandom{}
	mut m := MusicNoteManager{}
	m.spawn_note(Vec2{20, 30}, mut rng) or { panic(err) }
	assert m.notes.len == 1
	d := m.draw_state(vec2_zero)
	assert d.len == 2
	assert d[1].position.equals(Vec2{12, 22})
	assert d[0].position.equals(d[1].position + Vec2{1, 1})
	for _ in 0 .. 128 {
		m.update()
	}
	assert m.notes.len == 0
}

fn test_theme() {
	mut t := TwmTheme{
		id:      'rainbow'
		primary: GameColor{255, 0, 0, 100}
	}
	t.update()
	assert t.primary.a == 100
	assert !t.primary.equals(GameColor{255, 0, 0, 100})
	assert t.primary_color(55).a == 55
}

fn test_gallery_and_glyphs() {
	g := json.decode(GalleryInfo, '{"imageId":"a","displayName":"A","displayOrder":1}') or {
		panic(err)
	}
	assert g.scale == 2
	assert !g.has_custom_window_size()
	k := parse_key_glyph_map('{"KeysToGlyphes":{"A":"glyph_a"}}') or { panic(err) }
	assert k.keys_to_glyphes['A'] == 'glyph_a'
	b := parse_button_glyph_map('{"ButtonsToGlyphes":{"A":"glyph_a"}}') or { panic(err) }
	assert b.buttons_to_glyphes['A'] == 'glyph_a'
	assert button_glyph_path(true) == 'button_glyph_map_steamdeck.json'
}

fn test_fast_travel() {
	mut m := FastTravelManager{}
	m.unlock_location(FastTravelLocation{ zone: .blue, map_id: 12 })
	m.unlock_location(FastTravelLocation{ zone: .blue, map_id: 12, tile_pos: Vec2{1, 2} })
	assert m.current_fast_travels().len == 1
	assert m.current_fast_travels()[0].tile_pos == vec2_zero
	m.disable_fast_travel()
	saved := m.get_save_data()
	mut n := FastTravelManager{}
	n.load_save_data(saved)
	assert !n.unlocked
	assert n.current_zone == .blue
	assert n.current_fast_travels().len == 1
}

fn test_wallpaper() {
	w := WallpaperInfo{
		data:       WallpaperInfoSaveData{
			mode:       .tile_center
			image_file: 'niko'
		}
		image_size: Vec2{64, 64}
	}
	d := w.draw_state(Rect{0, 0, 100, 200}) or { panic(err) }
	t := d.tiled or { panic('no tile state') }
	assert t.offset.equals(Vec2{-18, -4})
}

fn test_save_models() {
	// Tests current V schema round trip, not original save compatibility.
	source := SaveData{
		version:               1
		player_name:           'Niko'
		play_time_frame_count: 1234
		tile_map_save_data:    TileMapSaveData{
			current_map:            10
			main_event_runner_data: EventRunnerData{
				event_id: 4
			}
		}
	}
	encoded := json.encode(source)
	decoded := json.decode(SaveData, encoded) or { panic(err) }
	assert decoded.player_name == 'Niko'
	assert decoded.play_time_frame_count == 1234
	t := decoded.tile_map_save_data or { panic('no map data') }
	assert t.current_map == 10
	e := t.main_event_runner_data or { panic('no runner data') }
	assert e.event_id == 4
	assert e.selected_choice == -1
}
