module gamescript

fn test_legacy_mapping_and_invalid_values() {
	text := '{"GamepadButtonMap":{"OK":4096,"Cancel":8192,"MashText":8388608,"MainMenu":16,"Inventory":32768,"Left":4,"Up":1,"Right":8,"Down":2,"Run":16384,"MouseButton":4194304,"MoveMouse":128,"Move":64},"KeyboardButtonMap":{"OK":90,"Cancel":88,"MashText":67,"MainMenu":65,"Inventory":83,"Left":37,"Up":38,"Right":39,"Down":40,"Run":160,"FullScreen":70},"MoveStickDeadZone":12,"MouseStickDeadZone":20,"MouseSpeed":6}'
	mapping := decode_legacy_input_mapping(text) or { panic(err) }
	assert mapping.keyboard == default_input_mapping().keyboard
	assert mapping.gamepad == default_input_mapping().gamepad
	assert mapping.move_deadzone == 12
	assert mapping.mouse_deadzone == 20
	assert mapping.mouse_speed == 6
	if _ := decode_legacy_input_mapping(text.replace('"OK":90', '"OK":9999')) { assert false
	 }
	if _ := decode_legacy_input_mapping('{}') { assert false
	 }
}

fn test_brightness_linear_and_clamped() {
	assert brightness_channel(100, 50) == 50
	assert brightness_channel(100, 100) == 100
	assert brightness_channel(100, 150) == 150
	assert brightness_channel(200, 150) == 255
	assert brightness_channel(0, 150) == 0
}

fn test_jukebox_preserves_pause_when_adjusting() {
	mut j := new_jukebox_window([
		MusicPlayerTrack{ track_id: 'test', default_speed: 100 },
	], [
		'test',
	], '', false)
	j.playing = true
	j.paused = true
	j.set_speed(125)
	requests := j.take_audio()
	assert requests.len == 1
	assert requests[0].action == .update_parameters
	assert requests[0].pitch == 1.25
	assert j.paused
	j.set_volume(50)
	volume_requests := j.take_audio()
	assert volume_requests.len == 1
	assert volume_requests[0].action == .update_parameters
	assert volume_requests[0].volume == 0.5
	assert j.paused
	j.set_speed(125)
	assert j.take_audio().len == 0
}

fn test_boot_restart_starts_at_bios_without_replaying_logos() {
	mut b := BootManager{
		step:             .complete
		opacity:          1
		lines:            ['old']
		text_offset:      10
		skipping_console: true
	}
	b.restart()
	assert b.step == .break_before_console
	assert b.opacity == 0
	assert b.lines.len == 0
	assert b.text_offset == 0
	assert !b.skipping_console
}
