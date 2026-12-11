module gamescript

pub const file_icon_cell = Vec2{84, 72}

pub struct FileIcon {
pub mut:
	file            TWMFileNode
	asset           string
	lines           []string
	text_areas      []Rect
	text_height     int = 12
	label_source    string
	label_font      string
	label_scale     int
	highlight_timer int
	glitch          GlitchEffect
}

pub fn new_file_icon(node TWMFileNode) FileIcon {
	return FileIcon{
		file:  node
		asset: 'the_world_machine/desktop_icons/' + node.icon
		lines: [node.name]
	}
}

// Pass at most two localized, wrapped/truncated lines and their OS font widths (76px max).
pub fn (mut f FileIcon) set_label(lines []string, widths []int) ! {
	if lines.len != widths.len || lines.len > 2 { return error('invalid icon label') }
	f.lines = lines.clone()
	f.text_areas.clear()
	for i, w in widths {
		if w < 0 || w > 76 { return error('invalid icon text width') }
		f.text_areas << Rect{(76 - w) / 2 + 4, 36 + i * 12, w + 2, 12}
	}
	f.text_height = if lines.len > 1 { 24 } else { 12 }
}

pub fn (f FileIcon) is_wallpaper() bool {
	return !f.file.is_folder && f.file.program == .wallpaper
}

pub fn (f FileIcon) is_theme() bool {
	return !f.file.is_folder && f.file.program == .theme
}

pub fn (f FileIcon) click_area(pos Vec2) Rect {
	return Rect{pos.x + 2, pos.y + 2, 80, 42 + f.text_height}
}

pub fn (f FileIcon) image_position(pos Vec2) Vec2 {
	return if f.is_wallpaper() { (pos + Vec2{21, 10}).scale(2) } else { pos + Vec2{26, 6} }
}

pub fn (mut f FileIcon) tick(tutorial TutorialStep) {
	if tutorial != .complete { f.highlight_timer = (f.highlight_timer + 1) % 80 }
}

pub fn (mut f FileIcon) tick_glitch(solstice bool, mut rng RandomSource) {
	if !solstice { return }
	if f.glitch.size.x == 0 {
		size := if f.is_wallpaper() { Vec2{84, 48} } else { Vec2{32, 32} }
		f.glitch = new_glitch_effect(size, 100, 900, 900, 20, mut rng) or { return }
	}
	f.glitch.tick(mut rng)
}

pub fn (f FileIcon) text_alpha(tutorial TutorialStep, alpha u8) u8 {
	dummy := !f.file.is_folder && f.file.program == .dummy_file_for_tutorials
	if tutorial in [.drag_file, .launch_application]
		|| (dummy && tutorial in [.movefile_drag_file, .delete_click_file]) {
		delta := f.highlight_timer - 40
		return u8(f32(alpha) * (f32(if delta < 0 {
			-delta
		} else {
			delta
		}) / 40 * 0.6 + 0.4))
	}
	return alpha
}
