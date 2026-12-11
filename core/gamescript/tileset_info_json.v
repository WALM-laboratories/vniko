// Source: src/Map/TilesetInfoJson.cs
module gamescript

pub struct TilesetInfoJson {
pub mut:
	id            int
	panorama_name string
	step_sounds   [][]string
	step_volumes  []f32
	passages      []u8
	priorities    []u8
	terrain_tags  []u8
}
