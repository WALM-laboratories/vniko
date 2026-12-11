module core

import os

// Autotile3x3 is the 3x3 sub-rect layout for one 16px autotile slot.
// RPG Maker VX/VX Ace autotiles pack each 32x32 "tile" into a 128x96 sheet
// as 48 slots of 16x16; the 3x3 sub-rect rule (VX reference) says: for a
// given autotile index i (0..47), the 3x3 corner/edge cells live at fixed
// offsets inside the 32x32 block. We expose the src-rect math only; the
// exporter owns pixels.
pub struct Autotile3x3 {
pub:
	idx    int // 0..47 slot index on the sheet
	across int // sheet tiles per row (w/16)
	// src rects for the 9 cells, in order TL T TR / ML M MR / BL B BR.
	// Each cell is 16x16. When the sheet is a plain grid (no sub-rect
	// packing) all 9 cells collapse to the same 16x16 slot — that is the
	// shipped autotile reality (verified: autotile sheets are 128x96,
	// 8x6=48 tiles, no 3x3 packing on disk).
	src [9]Sint16Rect
}

// Sint16Rect is a 16-bit SDL_Rect stand-in (keeps core pixel-agnostic; the
// exporter casts to SdlRect). x,y,w,h are tile coordinates (16px units).
pub struct Sint16Rect {
pub:
	x int
	y int
	w int
	h int
}

// autotile_3x3 returns the 3x3 src-rect layout for slot idx on a sheet
// with `across` tiles per row. For the shipped plain-grid autotiles this
// is the identity mapping: all 9 cells point to the same 16x16 slot.
// The function exists so the renderer can emit 9 quads per autotile
// without re-deriving the rule; when real 3x3 packing appears in gamedata
// the offsets below are the only thing to change.
pub fn autotile_3x3(idx int, across int) Autotile3x3 {
	mut src := [9]Sint16Rect{}
	col := idx % across
	row := idx / across
	for i in 0 .. 9 {
		src[i] = Sint16Rect{
			x: col * 16
			y: row * 16
			w: 16
			h: 16
		}
	}
	return Autotile3x3{
		idx:    idx
		across: across
		src:    src
	}
}

// autotile_sheets resolves the per-map tileset refs to concrete sheets.
// Returns one AutotileSheet per ref.source (unique by xnb_path).
pub struct AutotileSheet {
pub:
	firstgid int
	source   string // tsx path relative to map dir
	xnb_path string // resolved absolute xnb path (lowercase content/)
	w        int    // sheet width px (from tsx <image>)
	h        int    // sheet height px
	across   int    // w / tile_size
	down     int    // h / tile_size
	tiles    int    // across * down
}

pub fn autotile_sheets(map_dir string, refs []TilesetRef, content_dir string) []AutotileSheet {
	mut out := []AutotileSheet{}
	mut seen := map[string]bool{}
	for ref in refs {
		if ref.firstgid <= 0 || ref.source.len == 0 {
			continue
		}
		tsx_abs := os.join_path(map_dir, ref.source)
		xnb_path := sheet_xnb_path(content_dir, tsx_abs)
		if xnb_path.len == 0 || seen[xnb_path] {
			continue
		}
		seen[xnb_path] = true
		w, h := tsx_image_size(tsx_abs)
		across := if w > 0 { w / tile_size } else { 8 }
		down := if h > 0 { h / tile_size } else { 6 }
		out << AutotileSheet{
			firstgid: ref.firstgid
			source:   ref.source
			xnb_path: xnb_path
			w:        w
			h:        h
			across:   across
			down:     down
			tiles:    across * down
		}
	}
	return out
}

// tsx_image_size reads width/height from the <image> tag of a .tsx.
// Falls back to 128x96 (the shipped autotile default) when absent.
fn tsx_image_size(tsx_abs string) (int, int) {
	raw := os.read_file(tsx_abs) or { return 128, 96 }
	_ = attr(raw, 'image source') or { return 128, 96 }
	w := attr_int(raw, 'image width') or { 128 }
	h := attr_int(raw, 'image height') or { 96 }
	return w, h
}

// sheet_xnb_path resolves a tsx path to its content/*.xnb (lowercase cat).
// Mirrors exporter/linux_sdl2/src/xnb.v:sheet_xnb_path so core stays pure.
fn sheet_xnb_path(content_dir string, tsx_abs string) string {
	base := os.file_name(tsx_abs)
	base_no_ext := if base.ends_with('.tsx') { base[..base.len - 4] } else { base }
	for cat in ['tilesets', 'autotiles', 'panoramas', 'lightmaps'] {
		cand := os.join_path(content_dir, cat, base_no_ext + '.xnb')
		if os.is_file(cand) {
			return cand
		}
	}
	return ''
}
