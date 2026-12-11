module core

import os

// TilesetRef is one <tileset firstgid="N" source="..."> reference in a TMX.
// firstgid is map-scoped (gid->sheet mapping lives here, not in the .tsx).
pub struct TilesetRef {
pub:
	firstgid int
	source   string
}

// Tilemap is one parsed TMX map (orthogonal 16x16 layout from Tiled).
// Layers hold tile ids (firstgid-relative after the exporter resolves
// tileset offsets); core keeps them raw from the file.
pub struct Tilemap {
pub:
	w          int
	h          int
	tileset_id int
	tilesets   []TilesetRef
	layers     []TileLayer
}

// TileLayer is one <layer> of a TMX map (CSV-encoded tile ids).
pub struct TileLayer {
pub:
	id   int
	name string
	data [][]int
}

pub fn empty_tilemap() Tilemap {
	empty_layer := TileLayer{
		id:   0
		name: ''
		data: [][]int{}
	}
	return Tilemap{
		w:          0
		h:          0
		tileset_id: 0
		tilesets:   []TilesetRef{}
		layers:     [empty_layer]
	}
}

// px_size returns map size in pixels (tile_size px per tile).
pub fn (m Tilemap) px_size() (int, int) {
	return m.w * tile_size, m.h * tile_size
}

// parse_csv_grid flattens Tiled CSV <data> text into a w*h grid of
// tile ids. Trailing commas, blank tokens and \r\n line ends are
// tolerated. All 263 shipped maps use encoding="csv" (verified).
pub fn parse_csv_grid(text string, w int, h int) ![][]int {
	if w <= 0 || h <= 0 || i64(w) * h > 10000000 {
		return error('invalid CSV grid size')
	}
	need := w * h
	mut grid := [][]int{len: h, init: []int{len: w}}
	mut count := 0
	mut start := 0
	// Scan delimiters in-place. No flat intermediate array or split strings.
	for i := 0; i <= text.len; i++ {
		if i < text.len && text[i] !in [u8(`,`), `\n`] { continue }
		mut lo := start
		mut hi := i
		start = i + 1
		for lo < hi && text[lo] in [u8(` `), `\t`, `\r`, `\v`, `\f`] { lo++ }
		for hi > lo && text[hi - 1] in [u8(` `), `\t`, `\r`, `\v`, `\f`] { hi-- }
		if lo == hi { continue }
		// The old parser ignored surplus fields after w*h.
		if count >= need { break }
		mut value := 0
		mut decimal := hi - lo <= 9
		for j := lo; j < hi && decimal; j++ {
			c := text[j]
			if c < `0` || c > `9` { decimal = false; break }
			value = value * 10 + int(c - `0`)
		}
		if !decimal { value = text[lo..hi].replace('\r', '').int() }
		grid[count / w][count % w] = value
		count++
	}
	if count < need { return error('csv grid too short: need ${need}, got ${count}') }
	return grid
}

fn attr(raw string, name string) ?string {
	key := name + '="'
	pos := raw.index(key) or { return none }
	after := raw[pos + key.len..]
	end := after.index('"') or { return none }
	return after[..end]
}

fn attr_int(raw string, name string) ?int {
	v := attr(raw, name) or { return none }
	return v.int()
}

// parse_tmx_tileset_id_raw extracts the <property name="tileset_id">
// value from raw TMX text.
pub fn parse_tmx_tileset_id_raw(tmx_raw string) !int {
	key := 'property name="tileset_id"'
	pos := tmx_raw.index(key) or { return error('tmx: no tileset_id property') }
	after := tmx_raw[pos..]
	vk := 'value="'
	vp := after.index(vk) or { return error('tmx: tileset_id has no value') }
	val := after[vp + vk.len..]
	end := val.index('"') or { return error('tmx: tileset_id value unterminated') }
	return val[..end].int()
}

// parse_tmx reads maps/map<ID>.tmx and returns a Tilemap (CSV layers).
pub fn parse_tmx(path string) !Tilemap {
	raw := os.read_file(path) or { return error('tmx read ${path}: ${err}') }
	return parse_tmx_raw(raw)
}

// parse_tmx_raw parses raw TMX text into a Tilemap (CSV layers only;
// base64/compressed data is not produced by the shipped gamedata).
pub fn parse_tmx_raw(tmx_raw string) !Tilemap {
	w := attr_int(tmx_raw, 'width') or { 0 }
	h := attr_int(tmx_raw, 'height') or { 0 }
	tileset_id := parse_tmx_tileset_id_raw(tmx_raw) or { 0 }
	mut tilesets := []TilesetRef{}
	mut rest := tmx_raw
	for {
		start := rest.index('<tileset') or { break }
		rest = rest[start..]
		tend := rest.index('>') or { break }
		head := rest[..tend]
		fg := attr_int(head, 'firstgid') or { 0 }
		src := attr(head, 'source') or { '' }
		tilesets << TilesetRef{
			firstgid: fg
			source:   src
		}
		rest = rest[tend..]
	}
	mut layers := []TileLayer{}
	rest = tmx_raw
	mut id := 0
	for rest.len > 0 {
		start := rest.index('<layer') or { break }
		rest = rest[start..]
		end := rest.index('</layer>') or { break }
		block := rest[..end]
		rest = rest[end..]
		name := attr(block, 'name') or { 'layer${id}' }
		dstart := block.index('<data') or { continue }
		after_data := block[dstart..]
		bstart := after_data.index('>') or { continue }
		dtext := after_data[bstart + 1..]
		dend := dtext.index('</data>') or { 0 }
		body := if dend > 0 { dtext[..dend] } else { dtext }
		grid := parse_csv_grid(body, w, h) or { continue }
		layers << TileLayer{
			id:   id
			name: name
			data: grid
		}
		id++
	}
	return Tilemap{
		w:          w
		h:          h
		tileset_id: tileset_id
		tilesets:   tilesets
		layers:     layers
	}
}
