module gamescript

fn test_save_indicator_original_timing() {
	mut m := MasterSaveManager{}
	m.tick()
	assert m.alpha == 0
	m.notify_write()
	assert !m.is_writing()
	for _ in 0 .. 30 {
		m.tick()
	}
	assert m.fade_time == 60
	assert m.alpha == 255
	m.tick()
	assert m.alpha == 59 * 255 / 60
	m.notify_write()
	m.tick()
	assert m.alpha == 255
	for _ in 0 .. 89 {
		m.tick()
	}
	assert m.alpha == 0
	assert m.fade_time == 0
	assert m.bulb_position(Vec2{1920, 1080}) == Vec2{892, 472}
}

fn test_save_indicator_frames_and_light() {
	mut m := MasterSaveManager{}
	m.notify_write()
	for _ in 0 .. 3 {
		m.tick()
	}
	assert m.bulb.source == Rect{48, 0, 48, 48}
	for _ in 3 .. 72 {
		m.tick()
	}
	assert m.bulb.source == Rect{0, 0, 48, 48}
	assert m.bulb.light_alpha(0) == 0
	assert m.bulb.light_alpha(255) == m.bulb.light_opacity
}
