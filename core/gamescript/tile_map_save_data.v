// Source: src/Map/TileMapSaveData.cs
module gamescript

pub struct TileMapSaveData {
pub mut:
	player_tile_x          f32               @[json: 'playerTileX']
	player_tile_y          f32               @[json: 'playerTileY']
	player_direction       Direction         @[json: 'playerDirection']
	player_sheet           string            @[json: 'playerSheet']
	current_map            int               @[json: 'currentMap']
	entity_save_datas      []EntitySaveData  @[json: 'entitySaveDatas']
	map_ambient_tone       GameTone          @[json: 'mapAmbientTone']
	map_background         string            @[json: 'mapBackground']
	has_firefly_particles  bool              @[json: 'hasFireflyParticles']
	main_event_runner_data ?EventRunnerData  @[json: 'mainEventRunnerData']
	panorama_save_data     ?PanoramaSaveData @[json: 'panoramaSaveData']
	override_step_sounds   [][]string        @[json: 'overrideStepSounds']
}
