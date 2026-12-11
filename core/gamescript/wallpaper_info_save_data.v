// Source: src/TWM/WallpaperInfoSaveData.cs
module gamescript

@[json_as_number]
pub enum WallpaperDisplayMode {
	centered
	stretch
	tile_corner
	tile_center
}
pub struct WallpaperInfoSaveData {
pub mut:
	image_file   string @[json: 'imageFile']
	display_name string @[json: 'displayName']
	mode         WallpaperDisplayMode
	bg_color     GameColor = color_black @[json: 'bgColor']
}
