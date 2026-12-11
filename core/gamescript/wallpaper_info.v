// Source: src/TWM/WallpaperInfo.cs. Returns draw parameters, no renderer.
module gamescript

pub const default_wallpapers = ['default', 'barrens', 'glen', 'refuge', 'niko', 'title', 'planet',
	'black']

pub struct WallpaperInfo {
pub:
	data       WallpaperInfoSaveData
	image_size Vec2
}

pub struct WallpaperDrawState {
pub:
	area       Rect
	background ?GameColor
	sprite     ?SpriteDraw
	tiled      ?TiledDraw
}

pub fn (w WallpaperInfo) draw_state(area Rect) !WallpaperDrawState {
	if w.image_size.x <= 0 || w.image_size.y <= 0 { return error('invalid wallpaper dimensions') }
	asset := 'the_world_machine/wallpaper/' + w.data.image_file
	src := Rect{0, 0, w.image_size.x, w.image_size.y}
	match w.data.mode {
		.centered {
			return WallpaperDrawState{
				area:       area
				background: w.data.bg_color
				sprite:     SpriteDraw{
					asset:    asset
					source:   src
					position: Vec2{area.w - w.image_size.x / 2 + area.x, area.h -
						w.image_size.y / 2 + area.y}
				}
			}
		}
		.stretch {
			return WallpaperDrawState{
				area:   area
				sprite: SpriteDraw{
					asset:   asset
					source:  src
					scale_x: f32(area.w) / f32(w.image_size.x) * 2
					scale_y: f32(area.h) / f32(w.image_size.y) * 2
					blend:   .linear_stretch
				}
			}
		}
		.tile_center, .tile_corner {
			offset := if w.data.mode == .tile_center {
				Vec2{-(area.w % w.image_size.x) / 2, -(area.h % w.image_size.y) / 2}
			} else {
				vec2_zero
			}
			return WallpaperDrawState{
				area:  area
				tiled: TiledDraw{
					asset:  asset
					offset: offset
					source: src
					scale:  2
				}
			}
		}
	}
}

pub fn (w WallpaperInfo) get_save_data() WallpaperInfoSaveData {
	return w.data
}
