module main

import core
import core.gamescript
import os
import math

fn test_game_sprite_preserves_xnb_channels_and_applies_additive_tone() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	mut e := Exporter{}
	e.open(8, 8, 'Color test')!
	defer {
		e.close()
	}
	mut assets := GameAssets{
		wd:       wd
		renderer: e.renderer
	}
	defer {
		assets.close()
	}
	sprite := gamescript.SpriteDraw{
		asset:  'pictures/cg_wake1'
		source: gamescript.Rect{0, 0, 1, 1}
	}
	rect := SdlRect{0, 0, 1, 1}
	mut pixel := []u8{len: 4}
	e.clear(core.black)
	e.draw_game_sprite(sprite, gamescript.Vec2{}, gamescript.tone_zero, mut assets)!
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&rect), C.SDL_PIXELFORMAT_RGBA32, pixel.data,
		4) == 0
	assert pixel == [u8(39), 20, 32, 255]
	e.clear(core.black)
	e.draw_game_sprite(sprite, gamescript.Vec2{}, gamescript.GameTone{30, -10, 5}, mut assets)!
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&rect), C.SDL_PIXELFORMAT_RGBA32, pixel.data,
		4) == 0
	assert pixel == [u8(69), 10, 37, 255]
	e.clear(core.black)
	e.draw_game_sprite(gamescript.SpriteDraw{ ...sprite, hue: 120 }, gamescript.Vec2{},
		gamescript.tone_zero, mut assets)!
	assert C.SDL_RenderReadPixels(e.renderer, voidptr(&rect), C.SDL_PIXELFORMAT_RGBA32, pixel.data,
		4) == 0
	assert pixel == [u8(32), 39, 20, 255]
}

// Compare every possible channel value against the previous scalar formula.
fn test_zero_hue_lookup_matches_scalar_shader() {
 mut raw := []u8{cap: 1024}
 for i in 0 .. 256 {
  raw << [u8(i), u8(255-i), u8((i*37)%256), u8(i)]
 }
 image := XnbTexture{w: 256, h: 1, pixels: raw}
 for gamma in [50, 73, 100, 113, 150] {
  for tone in [gamescript.GameTone{}, gamescript.GameTone{-255, -90, 20}, gamescript.GameTone{255, 42, -30}] {
   result := shade_xnb_gamma(image, tone, 0, gamma)
   for i in 0 .. 256 {
    for j, offset in [tone.r, tone.g, tone.b] {
     expected := u8(math.clamp(math.round((f64(raw[4*i+j])+offset)*(f64(gamma)/100)),0,255))
     assert result.pixels[4*i+j] == expected
    }
    assert result.pixels[4*i+3] == raw[4*i+3]
   }
  }
 }
}

fn test_shaded_cache_retains_exact_variants_and_evicts_oldest() {
 wd := os.dir(os.dir(os.dir(@DIR)))
 os.setenv('SDL_VIDEODRIVER', 'dummy', true)
 mut e := Exporter{}
 e.open(8,8,'Shade cache test')!
 defer { e.close() }
 mut assets := GameAssets{wd:wd, renderer:e.renderer, gamma:113}
 defer { assets.close() }
 name := 'pictures/cg_wake1'
 path := assets.resolve_texture(name)!
 // A tiny fixture is enough to test real SDL uploads and cache bookkeeping.
 assets.shade_sources[path] = XnbTexture{w:1,h:1,pixels:[u8(39),20,32,255]}
 first := assets.load_shaded(name, gamescript.GameTone{}, 0)!
 second := assets.load_shaded(name, gamescript.GameTone{}, 120)!
 assert first.texture != second.texture
 for _ in 0 .. 1000 {
  assert assets.load_shaded(name, gamescript.GameTone{}, 0)!.texture == first.texture
  assert assets.load_shaded(name, gamescript.GameTone{}, 120)!.texture == second.texture
 }
 assert assets.shade_misses == 2
 assert assets.shade_hits == 2000
 // Keep the first variant hot while adding enough variants to exceed the limit.
 for hue in 1 .. 258 {
  if hue == 120 { continue }
  assets.load_shaded(name, gamescript.GameTone{}, hue)!
 }
 assert assets.load_shaded(name, gamescript.GameTone{}, 0)!.texture == first.texture
 e.present()
 assets.trim_shaded()
 assert assets.shaded_count == shaded_cache_entries
 assert assets.shaded_bytes == i64(shaded_cache_entries * 4)
 assert assets.load_shaded(name, gamescript.GameTone{}, 0)!.texture == first.texture
 before := assets.shade_misses
 assets.load_shaded(name, gamescript.GameTone{}, 120)!
 assert assets.shade_misses == before + 1
}

fn test_map4_door_tone_finishes_before_transfer() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	mut s := GameSession{read_only_profile: true}
	s.init_desktop(wd, os.join_path(os.temp_dir(), 'oneshot-door-tone-${os.getpid()}'))!
	s.open_oneshot()!
	// The door cutscene starts with event 4, page 2, when the sun is equipped.
	s.world.variables.set_variable(4, 3)
	s.world.variables.set_variable(1, 1)
	s.world.items[1] = true
	s.world.self_switches.set_self_switch('map4', 17, 'A')
	mut host := WmeBootHost{wd: wd, headless: true, assets: GameAssets{wd: wd}}
	defer { host.assets.close() }
	s.load_map(4, 15, 7, .down, mut host)!

	mut tones := []gamescript.GameTone{}
	for _ in 0 .. 600 {
		s.tick_game(FrameInput{}, mut host)!
		if s.world.tilemap.map_id != 4 { break }
		if picture := s.pictures.pictures[1] {
			if picture.data.name == 'cg_door2' && picture.tone.r > 0 {
				assert picture.data.opacity == 255
				tones << picture.tone
			}
		}
	}

	assert tones.len >= 220
	assert tones[0] == gamescript.GameTone{1, 1, 1}
	assert tones[109] == gamescript.GameTone{127, 127, 127}
	assert tones[218] == gamescript.GameTone{253, 253, 253}
	assert tones[219] == gamescript.GameTone{255, 255, 255}
	assert s.world.tilemap.map_id == 13
	assert s.world.player_tile() == gamescript.Vec2{16, 16}
}
