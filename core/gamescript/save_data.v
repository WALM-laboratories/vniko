// Source: src/SaveData.cs; embedded models from PictureManager and FollowerManager.
module gamescript

pub struct PictureSaveData {
pub mut:
	name          string
	pos           Vec2
	is_pos_center bool @[json: 'isPosCenter']
	x_scale       f32  @[json: 'xScale']
	y_scale       f32  @[json: 'yScale']
	opacity       int
	blend_mode    BlendMode = .normal @[json: 'blendMode']
	id            int
}

@[json_as_number]
pub enum FollowerType {
	niko   = 1
	alula  = 2
	rue    = 3
	plight = 6
	cedric = 7
	proto  = 8
}
pub struct SaveData {
pub mut:
	version                        ?int
	player_name                    string                 @[json: 'playerName']
	current_overriding_wallpaper   ?WallpaperInfoSaveData @[json: 'currentOverridingWallpaper']
	play_time_frame_count          i64                    @[json: 'playTimeFrameCount']
	plight_brute_force_start_frame ?i64                   @[json: 'plightBruteForceStartFrame']
	// Original DateTime represented by a supplied ISO-8601 string, no system clock.
	plight_time_start  ?string             @[json: 'plightTimeStart']
	flag_data          []u64               @[json: 'flagData']
	var_data           []int               @[json: 'varData']
	picture_data       []PictureSaveData   @[json: 'pictureData']
	sound_save_data    ?SoundSaveData      @[json: 'soundSaveData']
	inventory_data     []bool              @[json: 'inventoryData']
	self_switch_data   []string            @[json: 'selfSwitchData']
	fast_travel_data   ?FastTravelSaveData @[json: 'fastTravelData']
	tile_map_save_data ?TileMapSaveData    @[json: 'tileMapSaveData']
	followers          []FollowerType
}
