module core

// Vec2 is a 2D integer vector (tile/pixel positions).
pub struct Vec2 {
pub:
	x int
	y int
}

pub fn (a Vec2) eq(b Vec2) bool {
	return a.x == b.x && a.y == b.y
}

// Rect is an integer rectangle in pixels.
pub struct Rect {
pub:
	x      int
	y      int
	width  int
	height int
}

// Color is an RGBA8 color, hardware-agnostic.
pub struct Color {
pub:
	r u8
	g u8
	b u8
	a u8
}

pub const white = Color{255, 255, 255, 255}
pub const black = Color{0, 0, 0, 255}
pub const tile_size = 16

// TilesetDef is the parsed form of one entry in oneshot_tilesets.json
// (RPG Maker tileset metadata: passage/priority/terrain per tile id,
// autotile list, panorama binding, step sounds).
pub struct TilesetDef {
pub:
	id             int
	name           string
	tileset_name   string
	autotile_names []string
	panorama_name  string
	panorama_hue   int
	step_sounds    [][]string
	step_volumes   []f64
	passages       []int
	priorities     []int
	terrain_tags   []int
}

// TilesetIndex is the id->def map for all tilesets.
pub type TilesetIndex = map[int]TilesetDef

// MapNameEntry maps a map id to its human-readable name.
pub struct MapNameEntry {
pub:
	id   int
	name string
}

// MapNamesFile is the oneshot_map_names.json envelope.
pub struct MapNamesFile {
pub:
	map_names []MapNameEntry
}

// TilesetsFile is the oneshot_tilesets.json envelope.
pub struct TilesetsFile {
pub:
	tilesets []TilesetDef
}
