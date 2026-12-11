module gamescript

fn test_twm_saved_resolution_and_minimize_curve() {
	assert twm_desktop_resolution(DesktopSaveData{}) == Vec2{1280, 720}
	assert twm_desktop_resolution(DesktopSaveData{ current_resolution: 'Res1920x1080' }) == Vec2{1920, 1080}
	assert twm_desktop_resolution(DesktopSaveData{ draw_resolution: Vec2{1920, 1080} }).div(2) == Vec2{960, 540}
	assert twm_desktop_resolution(DesktopSaveData{ draw_resolution: Vec2{100000, 100000} }) == Vec2{1280, 720}
	assert twm_minimized_y(100, 540, 0) == 100
	assert twm_minimized_y(100, 540, 15) == 155
	assert twm_minimized_y(100, 540, 30) == 540
	assert twm_minimized_y(100, 540, 40) == 540
	assert !TwmCapabilities{}.brightness
}
