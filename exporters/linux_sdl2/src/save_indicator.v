module main

import core.gamescript

// C# MasterSaveManager.Draw is a global overlay AFTER the window manager,
// cursor and boot screen. Desktop coordinates already represent 2x art pixels;
// the boot canvas uses full draw-screen coordinates instead.
fn (e Exporter) draw_save_indicator(mut assets GameAssets, manager gamescript.MasterSaveManager, scale int) ! {
	if manager.alpha == 0 { return }
	mut w, mut h := 0, 0
	C.SDL_RenderGetLogicalSize(e.renderer, &w, &h)
	if w <= 0 || h <= 0 { return }
	pos := manager.bulb_position(gamescript.Vec2{w / scale * 2, h / scale * 2}).scale(scale)
	r := manager.bulb.source
	src := SdlRect{r.x, r.y, r.w, r.h}
	bulb := assets.load('the_world_machine/bulb_anim_24')!
	light := assets.load('the_world_machine/bulb_anim_24_lightmap')!
	dst := SdlRect{pos.x, pos.y, 48 * scale, 48 * scale}
	shadow := SdlRect{pos.x + scale, pos.y + scale, dst.w, dst.h}
	draw_game_texture(e.renderer, bulb, src, shadow, manager.alpha, C.SDL_BLENDMODE_BLEND, 0)
	draw_game_texture(e.renderer, bulb, src, dst, manager.alpha, C.SDL_BLENDMODE_BLEND, 255)
	draw_game_texture(e.renderer, light, src, dst, manager.bulb.light_alpha(manager.alpha),
		C.SDL_BLENDMODE_ADD, 255)
}
