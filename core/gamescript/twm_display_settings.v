module gamescript

import math

// The exporter advertises implemented capabilities, not platform names.
pub struct TwmCapabilities {
pub:
	keyboard_controls bool = true
	gamepad_controls  bool = true
	fullscreen        bool
	resolution        bool
	vsync             bool
	scaling           bool
	brightness        bool
	music             bool
	sound             bool
	language          bool
}

pub fn twm_desktop_resolution(layout DesktopSaveData) Vec2 {
	legacy := match layout.current_resolution {
		'Res1024x600' { Vec2{1024, 600} }
		'Res1600x900' { Vec2{1600, 900} }
		'Res1920x1080' { Vec2{1920, 1080} }
		else { Vec2{1280, 720} }
	}

	r := layout.resolution(false, legacy)
	if r.x < 960 || r.y < 480 || r.x > 4096 || r.y > 2160 { return Vec2{1280, 720} }
	return Vec2{r.x / 2 * 2, r.y / 2 * 2}
}

pub fn twm_minimized_y(start int, target int, frame int) int {
	t := f32(math.max(0, math.min(30, frame))) / 30
	return start + int(math.round_to_even(f64(f32(target - start) * t * t * t)))
}
