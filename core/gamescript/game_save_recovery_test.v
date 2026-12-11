module gamescript

fn valid_recovery_test_save() string {
	return encode_save_data(SaveData{
		flag_data:          []u64{len: 8}
		var_data:           []int{len: 125}
		inventory_data:     []bool{len: 81}
		fast_travel_data:   FastTravelSaveData{}
		sound_save_data:    SoundSaveData{}
		tile_map_save_data: TileMapSaveData{
			current_map: 24
		}
	}) or { panic(err) }
}

fn test_game_save_recovery_checks_contents_and_slot_order() {
	valid := valid_recovery_test_save()
	first := backup_filename('save.dat', 1)
	second := backup_filename('save.dat', 2)
	assert game_save_recovery_plan('save.dat', {
		'save.dat': valid
		first:      valid
	}).source == 'save.dat'
	assert game_save_recovery_plan('save.dat', {
		'save.dat': 'broken'
		first:      valid
		second:     valid
	}).source == first
	plan := game_save_recovery_plan('save.dat', {
		'save.dat': 'broken'
		first:      '{}'
		second:     valid
	})
	assert plan.source == second
	assert plan.data == valid
	assert game_save_recovery_plan('save.dat', {
		'save.dat': '{}'
		first:      'broken'
	}).use_default
	assert game_save_recovery_plan('save.dat', {
		first: valid
	}).use_default
}
