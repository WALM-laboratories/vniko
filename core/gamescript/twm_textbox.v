module gamescript

// Host supplies wrapped text, using the original OS font and requested widths.
pub struct TWMTextbox {
pub mut:
	area       Rect
	row_height int = 12
	margin     int
	lines      []string
	offset     int
	slider     SliderControl
}

pub fn new_twm_textbox(area Rect, row_height int, margin int) !TWMTextbox {
	if row_height <= 0 || area.h < 2 * margin + row_height {
		return error('invalid textbox dimensions')
	}
	mut s := new_slider_control('', 0, 1, area.xy() + Vec2{area.w - 16, 0}, area.h, true, true)
	s.scroll_zone = area
	s.active = false
	return TWMTextbox{
		area:       area
		row_height: row_height
		margin:     margin
		slider:     s
	}
}

pub fn (b TWMTextbox) visible_count() int {
	return (b.area.h - 2 * b.margin) / b.row_height
}

pub fn (b TWMTextbox) wrap_width(scrollbar bool) int {
	return b.area.w - 2 * b.margin - 2 - if scrollbar {
		16
	} else {
		0
	}
}

pub fn (mut b TWMTextbox) set_lines(lines []string) {
	b.lines = lines.clone()
	b.offset = 0
	b.slider.value = 0
	b.slider.active = lines.len > b.visible_count()
	b.slider.max = if b.slider.active { lines.len - b.visible_count() } else { 0 }
}

pub fn (mut b TWMTextbox) tick(parent Vec2, i PointerInput, can_interact bool) bool {
	r := b.slider.tick(parent, i, can_interact)
	b.offset = r.value
	return r.consumed
}

pub fn (b TWMTextbox) visible_lines() []string {
	start := clamp_int(b.offset, 0, b.lines.len)
	end := clamp_int(start + b.visible_count(), start, b.lines.len)
	return b.lines[start..end].clone()
}
