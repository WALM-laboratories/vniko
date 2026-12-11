module gamescript

pub struct ResolutionSelectModalWindow {
pub mut:
	modal       ModalWindow
	resolutions []Vec2
	selected    int
	hovered     int = -1
	slider      SliderControl
}

pub fn new_resolution_select_modal(lines []string, resolutions []Vec2, current Vec2) ResolutionSelectModalWindow {
	mut m := new_modal_window(.info, lines, false)
	y := lines.len * 12 + 8
	m.window.content_size = Vec2{160, y + 128}
	mut idx := 0
	for i, r in resolutions {
		if r == current {
			idx = i
			break
		}
	}
	mut s := new_slider_control('', 0, clamp_int(resolutions.len - 5, 0, 2147483647), Vec2{140, y},
		100, true, true)
	s.active = resolutions.len > 5
	s.value = clamp_int(idx - 4, 0, s.max)
	s.scroll_zone = Rect{4, y, 132, 100}
	return ResolutionSelectModalWindow{
		modal:       m
		resolutions: resolutions.clone()
		selected:    idx
		slider:      s
	}
}

pub fn (m ResolutionSelectModalWindow) selected_resolution() ?Vec2 {
	return m.resolutions[m.selected] or { return none }
}

pub fn (mut m ResolutionSelectModalWindow) tick(i PointerInput, can_interact bool) {
	m.hovered = -1
	parent := m.modal.window.content_origin()
	enabled := can_interact && !m.modal.window.minimized
	m.slider.tick(parent, i, enabled)
	if !enabled { return }
	for row in 0 .. 5 {
		idx := row + m.slider.value
		if idx >= m.resolutions.len { break
		 }
		area := Rect{parent.x + 4, parent.y + m.modal.lines.len * 12 + 8 + row * 20, 132, 19}
		if area.is_vec2_in_rect(i.position) {
			if i.clicked {
				m.selected = idx
			} else if idx != m.selected {
				m.hovered = idx
			}
			break
		}
	}
}

pub fn (m ResolutionSelectModalWindow) button_positions() []Vec2 {
	y := m.modal.lines.len * 12 + 116
	return [Vec2{20, y}, Vec2{84, y}]
}
