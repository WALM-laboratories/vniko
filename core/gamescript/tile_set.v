// Source: src/Map/TileSet.cs. Host supplies parsed TSX metadata and texture dimensions.
module gamescript

pub struct TileSet {
pub mut:
	first_id    int
	source_file string
	tile_size   Vec2
	columns     int
	tiles       []TileInfo
	image       string
	anim_frames int
	anim_timer  int
	frame       int
}

pub fn new_tile_set(first_id int, source string, size Vec2, total int, columns int, image_source string, texture_size Vec2) !TileSet {
	if first_id < 1 || size.x <= 0 || size.y <= 0 || total < 1 || total > 10000000 || columns < 1 {
		return error('invalid tileset metadata')
	}
	if !source.contains('tilesets/') && !source.contains('autotiles/') {
		return error('invalid tileset path')
	}
	if !image_source.contains('Content/') || !image_source.contains('.png') {
		return error('invalid tileset image path')
	}
	image := image_source.all_after_first('Content/').split('.png')[0]
	frames := if source.contains('autotiles/') && texture_size.y > 96 {
		texture_size.y / 96
	} else {
		0
	}
	return TileSet{
		first_id:    first_id
		source_file: source
		tile_size:   size
		columns:     columns
		tiles:       []TileInfo{len: total}
		image:       image
		anim_frames: frames
	}
}

pub fn (mut s TileSet) tick() {
	if s.anim_frames == 0 { return }
	s.anim_timer++
	if s.anim_timer > 16 {
		s.anim_timer = 0
		s.frame = (s.frame + 1) % s.anim_frames
	}
}

pub fn (s TileSet) tile(id int) !TileInfo {
	index := id - s.first_id
	if index < 0 || index >= s.tiles.len { return error('tile out of range: ${id}') }
	return s.tiles[index]
}

pub fn (s TileSet) source_rect(id int) !Rect {
	index := id - s.first_id + s.frame * 6 * s.columns
	if index < 0 || index >= s.tiles.len || s.columns <= 0 {
		return error('animated tile out of range: ${id}')
	}
	return Rect{index % s.columns * s.tile_size.x, index / s.columns * s.tile_size.y, s.tile_size.x, s.tile_size.y}
}
