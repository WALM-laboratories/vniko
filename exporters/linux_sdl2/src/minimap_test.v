module main

import os

fn test_minimap_draws_rooms_and_current_map_marker() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	mut e := Exporter{}
	os.setenv('SDL_VIDEODRIVER', 'dummy', true)
	e.open(640, 480, 'Minimap test') or { panic(err) }
	defer {
		e.close()
	}

	mut view, assets := load_minimap(wd, '12')
	assert assets.len == 42
	textures := e.upload_minimap(assets)
	assert textures.len == assets.len
	layout := layout_minimap(view, assets)
	assert layout.rooms.len == 9
	assert layout.warps.len == 9
	assert layout.niko.w == 24

	assert handle_minimap_key(mut view, C.SDLK_RIGHT)
	assert view.selected == '14'
	assert view.current_map == '12'
	moved := layout_minimap(view, assets)
	assert moved.selected.x > layout.selected.x
	assert moved.niko == layout.niko

	e.draw_minimap(view, moved, textures, GameFonts{})
	mut pixels := []u8{len: moved.niko.w * moved.niko.h * 4}
	assert C.SDL_RenderReadPixels(e.renderer, &moved.niko, C.SDL_PIXELFORMAT_BGRA32, pixels.data,
		moved.niko.w * 4) == 0
	mut unlisted, _ := load_minimap(wd, '2')
	assert handle_minimap_key(mut unlisted, C.SDLK_RIGHT)
	assert unlisted.selected == view.selected
	without_marker := layout_minimap(unlisted, assets)
	assert without_marker.niko.w == 0
	e.draw_minimap(unlisted, without_marker, textures, GameFonts{})
	mut other_pixels := []u8{len: pixels.len}
	assert C.SDL_RenderReadPixels(e.renderer, &moved.niko, C.SDL_PIXELFORMAT_BGRA32,
		other_pixels.data, moved.niko.w * 4) == 0
	assert pixels != other_pixels
	assert !handle_minimap_key(mut view, C.SDLK_ESCAPE)
}
