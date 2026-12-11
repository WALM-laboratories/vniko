module core

import os

// TilesetEntry is one parsed tilesets/*.tsx: its image source (as written
// by Tiled, e.g. ../../Content/tilesets/green.png), the sheet w/h from
// the <image> tag, derived tile count and what actually exists on disk
// (png is usually absent in this repo — MonoGame ships content/*.xnb).
pub struct TilesetEntry {
pub:
	name         string
	width        int
	height       int
	tiles        int
	image_source string
	resolved     string
	exists_png   bool
	exists_xnb   bool
}

// ResIndex is the atlas description (paths + sizes, no pixels loaded by
// the core). firstgid is per-map and comes from the TMX <tileset firstgid>
// (see parse_tmx); the index only describes the sheets.
pub struct ResIndex {
pub:
	entries       []TilesetEntry
	autotiles_tsx int
	panoramas_xnb int
	lightmaps_xnb int
	tilesets_xnb  int
}

// content_suffix resolves a Tiled image source (relative to the .tsx
// dir, ../../Content/<cat>/<file>) against the real content dir.
// Known-layout rebase: this repo ships game/content/<cat>/ (lowercase).
fn content_suffix(src string, content_dir string) string {
	prefix := '../../Content/'
	if src.starts_with(prefix) {
		return content_dir + '/' + src[prefix.len..]
	}
	return content_dir + '/' + src
}

fn no_ext(path string) string {
	dot := path.last_index('.') or { -1 }
	if dot > 0 {
		return path[..dot]
	}
	return path
}

fn count_glob(dir string, pattern string) int {
	if dir.len == 0 {
		return 0
	}
	files := os.glob(os.join_path(dir, pattern)) or { return 0 }
	return files.len
}

// build_resindex scans gamedata/tilesets/*.tsx (+ content dirs) and
// returns the atlas description. Sizes come from the <image> tag in
// the tsx; nothing is decoded/loaded into memory.
pub fn build_resindex(gamedata_dir string, content_dir string) !ResIndex {
	mut entries := []TilesetEntry{}
	tsx_files := os.glob(os.join_path(gamedata_dir, 'tilesets/*.tsx')) or { []string{} }
	for tsx in tsx_files {
		raw := os.read_file(tsx) or { continue }
		src := attr(raw, 'source') or { '' }
		w := attr_int(raw, 'width') or { 0 }
		h := attr_int(raw, 'height') or { 0 }
		tiles := if w > 0 && h > 0 { (w / 16) * (h / 16) } else { 0 }
		name := os.file_name(no_ext(tsx))
		mut resolved := content_suffix(src, content_dir)
		// repo ships lowercase content/ — normalise the Tiled "Content" case
		resolved_lower := resolved.replace('Content', 'content')
		exists_png := os.is_file(resolved) || os.is_file(resolved_lower)
		xnb_path := no_ext(resolved) + '.xnb'
		xnb_path_lower := no_ext(resolved_lower) + '.xnb'
		exists_xnb := os.is_file(xnb_path) || os.is_file(xnb_path_lower)
		if resolved_lower != resolved {
			resolved = resolved_lower
		}
		entries << TilesetEntry{
			name:         name
			width:        w
			height:       h
			tiles:        tiles
			image_source: src
			resolved:     resolved
			exists_png:   exists_png
			exists_xnb:   exists_xnb
		}
	}
	return ResIndex{
		entries:       entries
		autotiles_tsx: count_glob(gamedata_dir + '/autotiles', '*.tsx')
		panoramas_xnb: count_glob(content_dir + '/panoramas', '*.xnb')
		lightmaps_xnb: count_glob(content_dir + '/lightmaps', '*.xnb')
		tilesets_xnb:  count_glob(content_dir + '/tilesets', '*.xnb')
	}
}
