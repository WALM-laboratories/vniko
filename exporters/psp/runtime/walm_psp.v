module main

// The original WALM intro is an animated WebP decoded with libwebpdemux on
// GNU/Linux. PSPDEV has no WebP decoder, so prepare_walm.py pre-decodes the
// frames at build time and runtime/walm_psp.c plays that stream through the
// GU compositor. The call site, start point and duration are unchanged.

import core.gamescript
import exporters.linux_sdl2.openal

fn C.psp_walm_play(renderer voidptr, logical_width int, logical_height int) int
fn C.psp_gc_collect_after_startup()

fn (mut e Exporter) play_walm_intro(stem string, mut audio openal.AlPlayer, mut input gamescript.LogicalInput) ! {
	_ = stem
	_ = audio
	_ = input
	mut width, mut height := 0, 0
	C.SDL_RenderGetLogicalSize(e.renderer, &width, &height)
	result := C.psp_walm_play(e.renderer, width, height)
	if result < 0 {
		return error('WALM intro stream could not be played')
	}
	if result > 0 {
		e.quit = true
		return
	}
	C.psp_gc_collect_after_startup()
}
