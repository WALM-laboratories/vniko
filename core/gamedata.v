module core

import os
import x.json2

// load_tilesets reads gamedata/oneshot_tilesets.json and returns the
// id->def index. Path is resolved relative to the cwd (exporters pass the
// gamedata dir).
pub fn load_tilesets(path string) !TilesetIndex {
	raw := os.read_file(path) or { return error('failed to read tilesets: ${err}') }
	mut tf := json2.decode[TilesetsFile](raw) or {
		return error('failed to decode tilesets: ${err}')
	}
	mut idx := TilesetIndex{}
	for ts in tf.tilesets {
		idx[ts.id] = ts
	}
	return idx
}

// load_map_names reads gamedata/oneshot_map_names.json.
pub fn load_map_names(path string) ![]MapNameEntry {
	raw := os.read_file(path) or { return error('failed to read map names: ${err}') }
	mf := json2.decode[MapNamesFile](raw) or { return error('failed to decode map names: ${err}') }
	return mf.map_names
}

// parse_tmx_tileset_id extracts the <property name="tileset_id"> value
// from raw TMX text (delegates to the real parser in tilemap.v).
pub fn parse_tmx_tileset_id(tmx_raw string) !int {
	return parse_tmx_tileset_id_raw(tmx_raw)
}
