module main

import core.gamescript

struct DesktopBaseKey {
	canvas   gamescript.Vec2
	output   gamescript.Vec2
	asset    string
	mode     gamescript.WallpaperDisplayMode
	bg_color gamescript.GameColor
	gamma    int
}

fn psp_desktop_base_key(canvas gamescript.Vec2, output gamescript.Vec2, asset string, meta gamescript.WallpaperInfoSaveData, gamma int) DesktopBaseKey {
	return DesktopBaseKey{canvas, output, asset, meta.mode, meta.bg_color, gamma}
}
