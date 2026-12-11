module main

import core.gamescript
import math

fn C.psp_sdl_load_ground_page(renderer voidptr, path &char, offset int, w int, h int, palette &u8) voidptr
fn C.psp_sdl_draw_ground_page(renderer voidptr, texture voidptr, sx int, sy int, cols int, rows int, dx int, dy int)

struct PspGroundPage {
mut:
	offset  int
	texture voidptr
	palette []u8
	frame   u64
	tone    gamescript.GameTone
	gamma   int
}

// A 320x240 logical viewport intersects at most four 512x512 blocks. No page
// handles enter the immutable prepared-map cache, and the GE owns no new VRAM.
struct PspGroundCache {
mut:
	pages [4]PspGroundPage
	shade []u8
}

fn (mut cache PspGroundCache) trim(frame u64, all bool) {
	for mut page in cache.pages {
		if page.offset != 0 && (all || page.frame != frame) {
			if page.texture != 0 { C.SDL_DestroyTexture(page.texture) }
			page = PspGroundPage{}
		}
	}
}

fn (mut cache PspGroundCache) texture(renderer voidptr, path string, block PspGroundBlock, frame u64, tone gamescript.GameTone, gamma int) voidptr {
	mut slot := -1
	for i, page in cache.pages {
		if page.offset == block.offset { slot = i; break }
		if page.offset == 0 || (slot < 0 && page.frame != frame) { slot = i }
	}
	if slot < 0 { return unsafe { nil } }
	mut page := &cache.pages[slot]
	if page.offset != block.offset {
		if page.texture != 0 { C.SDL_DestroyTexture(page.texture) }
		page.palette = []u8{len: 1024}
		page.texture = C.psp_sdl_load_ground_page(renderer, path.str, block.offset,
			block.area.w * 16, block.area.h * 16, page.palette.data)
		page.offset = block.offset
		page.tone = gamescript.tone_zero
		page.gamma = 100
	}
	page.frame = frame
	if page.texture != 0 && (!page.tone.equals(tone) || page.gamma != gamma) {
		shade_xnb_gamma_into(XnbTexture{pixels: page.palette}, tone, 0, gamma, mut cache.shade)
		if C.psp_sdl_update_indexed_palette(page.texture, cache.shade.data) != 0 { return unsafe { nil } }
		page.tone = tone
		page.gamma = gamma
	}
	return page.texture
}

fn (e Exporter) psp_draw_ground_cell(s &GameSession, x int, y int, tone gamescript.GameTone, mut assets GameAssets, mut batch PspTileBatch) ! {
	m := s.world.tilemap
	pos := gamescript.Vec2{x * 16 - m.camera.x, y * 16 - m.camera.y}
	for layer in s.loaded.layers[0] {
		if psp_tile_can_skip(layer.tiles[y * m.size.x + x], s.loaded.psp_clear_gids) { continue }
		sprite := layer.draw_tile(pos, x, y, s.loaded.sets, 0, 1)!
		batch.draw(e, sprite, pos, tone, mut assets)!
	}
}

// Draw each visible cell exactly once: either from the page, or from its live
// stack. A missing page falls back for its own grid block before any submission.
fn (e Exporter) psp_draw_ground(s &GameSession, tone gamescript.GameTone, mut assets GameAssets, mut batch PspTileBatch) ! {
	m := s.world.tilemap
	index := s.loaded.psp_ground
	x0, y0 := math.max(0, m.camera.x / 16), math.max(0, m.camera.y / 16)
	x1, y1 := math.min(m.size.x - 1, (m.camera.x + 319) / 16), math.min(m.size.y - 1, (m.camera.y + 239) / 16)
	if x0 > x1 || y0 > y1 { return }
	for by in y0 / psp_ground_side .. y1 / psp_ground_side + 1 {
		for bx in x0 / psp_ground_side .. x1 / psp_ground_side + 1 {
			block := index.blocks[by * index.columns + bx]
			left, top := bx * psp_ground_side, by * psp_ground_side
			a := block.area
			x, y := math.max(x0, a.x), math.max(y0, a.y)
			cols, rows := math.min(x1 + 1, a.x + a.w) - x, math.min(y1 + 1, a.y + a.h) - y
			dx, dy := (x * 16 - m.camera.x) * 2, (y * 16 - m.camera.y) * 2
			if cols > 0 && rows > 0 && C.psp_sdl_sprite_visible(e.renderer, dx, dy, cols * 32, rows * 32) != 0 {
				texture := assets.psp_ground_cache.texture(e.renderer, index.path, block,
					assets.psp_texture_clock, tone, assets.gamma)
				if texture == 0 {
					for cy in math.max(y0, top) .. math.min(y1 + 1, top + psp_ground_side) {
						for cx in math.max(x0, left) .. math.min(x1 + 1, left + psp_ground_side) {
							e.psp_draw_ground_cell(s, cx, cy, tone, mut assets, mut batch)!
						}
					}
					continue
				}
				C.psp_sdl_draw_ground_page(e.renderer, texture, (x - a.x) * 16, (y - a.y) * 16, cols, rows, dx, dy)
			}
			for local in block.live {
				cx, cy := left + int(local) % psp_ground_side, top + int(local) / psp_ground_side
				if cx >= x0 && cx <= x1 && cy >= y0 && cy <= y1 {
					e.psp_draw_ground_cell(s, cx, cy, tone, mut assets, mut batch)!
				}
			}
		}
	}
}
