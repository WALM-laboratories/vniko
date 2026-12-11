module main

import core
import core.gamescript
import os
import math

fn test_transient_shade_reuses_presented_texture_only() {
 wd := os.dir(os.dir(os.dir(@DIR)))
 os.setenv('SDL_VIDEODRIVER', 'dummy', true)
 mut e := Exporter{}
 e.open(8,8,'Transient shade test')!
 defer { e.close() }
 mut assets := GameAssets{wd:wd, renderer:e.renderer}
 defer { assets.close() }
 name := 'pictures/cg_wake1'
 path := assets.resolve_texture(name)!
 assets.shade_sources[path] = XnbTexture{w:1,h:1,pixels:[u8(39),20,32,255]}
 stable := assets.load_shaded(name, gamescript.GameTone{1,0,0}, 0)!
 assets.transient_shading = true
 a := assets.load_shaded(name, gamescript.GameTone{-1,0,0}, 0)!
 b := assets.load_shaded(name, gamescript.GameTone{-2,0,0}, 0)!
 assert a.texture != b.texture
 assert stable.texture != a.texture
 assert stable.texture != b.texture
 for i in 3 .. 63 {
  e.present()
  assets.trim_shaded()
  tone := gamescript.GameTone{i16(-i), 0, 0}
  tex := assets.load_shaded(name, tone, 0)!
  assert tex.texture == a.texture || tex.texture == b.texture
  assert assets.load_shaded(name, tone, 0)!.texture == tex.texture
  e.clear(core.black)
  draw_game_texture(e.renderer, tex, SdlRect{0,0,1,1}, SdlRect{0,0,1,1}, 255, C.SDL_BLENDMODE_BLEND, 255)
  rect := SdlRect{0,0,1,1}
  mut rgba := []u8{len:4}
  assert C.SDL_RenderReadPixels(e.renderer, voidptr(&rect), C.SDL_PIXELFORMAT_RGBA32, rgba.data, 4) == 0
  assert rgba == [u8(math.max(0,39-i)),20,32,255]
 }
 assert assets.shaded_count == 3
 assert assets.shade_reuses == 60
 assets.transient_shading = false
 assert assets.load_shaded(name, gamescript.GameTone{1,0,0}, 0)!.texture == stable.texture
}

fn test_game_sprite_culling_matches_canvas_boundaries() {
 assert !game_sprite_visible(SdlRect{-32,0,32,32})
 assert game_sprite_visible(SdlRect{-31,0,32,32})
 assert !game_sprite_visible(SdlRect{640,0,32,32})
 assert game_sprite_visible(SdlRect{639,0,32,32})
 assert !game_sprite_visible(SdlRect{0,480,32,32})
 assert game_sprite_visible(SdlRect{0,479,32,32})
 assert !game_sprite_visible(SdlRect{0,0,0,32})
}
