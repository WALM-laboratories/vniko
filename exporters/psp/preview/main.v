module main

import core
import core.gamescript
import encoding.xml
import os

#include "host.h"

@[typedef]
struct C.PspTexture {}

fn C.psp_texture_create(&u32, int, int) &C.PspTexture
fn C.psp_texture_destroy(&C.PspTexture)
fn C.psp_preview_add_tile(&C.PspTexture, int, int, int, int, int, int) int
fn C.psp_preview_show(int, int, int, int) int
fn C.psp_preview_fail(&char)

struct Atlas {
	texture &C.PspTexture = unsafe { nil }
	size    gamescript.Vec2
}

struct PreviewTileset {
	set     gamescript.TileSet
	texture &C.PspTexture = unsafe { nil }
}

fn load_atlas(path string) !Atlas {
	xnb := load_xnb_file(path)!
	texture := C.psp_texture_create(unsafe { &u32(xnb.pixels.data) }, xnb.w, xnb.h)
	if isnil(texture) {
		return error('not enough memory for ${path}')
	}
	return Atlas{texture, gamescript.Vec2{xnb.w, xnb.h}}
}

fn open_tileset(path string, ref core.TilesetRef, mut atlases map[string]Atlas) !PreviewTileset {
	doc := xml.XMLDocument.from_string(os.read_file(path)!.replace('= "', '="'))!
	image := doc.root.get_elements_by_tag('image')[0] or { return error('${path}: no image') }
	xnb := sheet_xnb_path('game/content', path)
	if xnb == '' {
		return error('${path}: could not resolve XNB')
	}
	if xnb !in atlases {
		atlases[xnb] = load_atlas(xnb)!
	}
	atlas := atlases[xnb] or { return error('${path}: missing uploaded atlas') }
	attr := doc.root.attributes.clone()
	size := gamescript.Vec2{attr['tilewidth'].int(), attr['tileheight'].int()}
	set := gamescript.new_tile_set(ref.firstgid, ref.source, size, attr['tilecount'].int(),
		attr['columns'].int(), image.attributes['source'], atlas.size)!
	return PreviewTileset{set, atlas.texture}
}

fn load_preview() ! {
	map_path := 'game/gamedata/maps/map2.tmx'
	events_path := 'game/gamedata/maps/events_map2.json'
	tmx := core.parse_tmx(map_path)!
	events := core.read_map_events(events_path)!
	mut atlases := map[string]Atlas{}
	defer {
		for _, atlas in atlases {
			C.psp_texture_destroy(atlas.texture)
		}
	}
	mut sets := []PreviewTileset{cap: tmx.tilesets.len}
	for tileset in tmx.tilesets {
		sets << open_tileset(os.join_path(os.dir(map_path), tileset.source), tileset, mut atlases)!
	}
	if sets.len == 0 || tmx.layers.len == 0 {
		return error('map2 has no tilesets or layers')
	}
	mut tiles := 0
	for layer in tmx.layers {
		for y, row in layer.data {
			for x, gid in row {
				if gid == 0 {
					continue
				}
				// Tiled firstgid values are ascending. The last one not
				// greater than gid names the tile's original atlas.
				mut index := sets.len - 1
				for index > 0 && gid < sets[index].set.first_id {
					index--
				}
				sheet := sets[index]
				src := sheet.set.source_rect(gid)!
				if C.psp_preview_add_tile(sheet.texture, src.x, src.y, src.w, src.h,
					x * core.tile_size, y * core.tile_size) != 0 {
					return error('not enough memory for map2 tiles')
				}
				tiles++
			}
		}
	}
	println('map2: ${tmx.w}x${tmx.h} layers=${tmx.layers.len} events=${events.events.len} tiles=${tiles}')
	focus := core.niko_spawn(events_path) or {
		return error('${events_path}: no camera focus event')
	}
	if C.psp_preview_show(tmx.w * core.tile_size, tmx.h * core.tile_size,
		focus.x * core.tile_size + core.tile_size / 2,
		focus.y * core.tile_size + core.tile_size / 2) != 0 {
		return error('could not display map2')
	}
}

// map2's original atlas files have uncompressed XNB payloads.
fn decompress_xnb_lzx(_ []u8, _ int) ![]u8 {
	return error('compressed XNB is unavailable in the PSP map preview')
}

fn main() {
	load_preview() or {
		message := err.msg()
		C.psp_preview_fail(&char(message.str))
	}
}
