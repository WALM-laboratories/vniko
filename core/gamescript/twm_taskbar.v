module gamescript

pub const taskbar_height = 30

pub struct TaskbarEntry {
pub mut:
	window_id int
	width     int
	closed    bool
}

pub struct TaskbarButtonState {
pub:
	window_id int
	area      Rect
	title     string
	icon      string
	active    bool
	minimized bool
	closed    bool
}

pub struct TWMTaskbar {
pub mut:
	area                  Rect
	button_width          int = 100
	entries               []TaskbarEntry
	minimize_all_position Vec2
}

pub fn (mut t TWMTaskbar) resize(screen Vec2, clock_width int, timed_demo bool) {
	t.area = Rect{0, screen.y - 30, screen.x, 30}
	t.button_width = clamp_int((screen.x - 26 - clock_width - if timed_demo { 16 } else { 0 }) / 6 - 4,
		6, 2147483647)
	for mut e in t.entries {
		e.width = t.button_width
	}
	t.minimize_all_position = Vec2{screen.x - 22, screen.y - 22}
}

pub fn (mut t TWMTaskbar) add_window(id int) {
	if t.entries.any(it.window_id == id && !it.closed) { return }
	t.entries << TaskbarEntry{
		window_id: id
		width:     t.button_width
	}
}

pub fn (mut t TWMTaskbar) remove_window(id int) {
	for mut e in t.entries {
		if e.window_id == id { e.closed = true }
	}
}

pub fn (mut t TWMTaskbar) remove_closed() {
	t.entries = t.entries.filter(!it.closed)
}

pub fn (t TWMTaskbar) is_full() bool {
	return t.entries.len >= 6
}

pub fn (t TWMTaskbar) buttons(m WindowManager) []TaskbarButtonState {
	mut out := []TaskbarButtonState{}
	mut x := 2
	for e in t.entries {
		area := Rect{x, t.area.y + 2, e.width, 24}
		idx := m.index(e.window_id)
		if e.closed || idx < 0 {
			out << TaskbarButtonState{
				area:   area
				closed: true
			}
		} else {
			w := m.windows[idx]
			title := if w.window.icon == 'folder' {
				w.window.title.all_after_last('/')
			} else {
				w.window.title
			}
			out << TaskbarButtonState{
				window_id: e.window_id
				area:      area
				title:     title
				icon:      w.window.icon
				active:    m.focused_id() == e.window_id
				minimized: w.window.minimized
			}
		}
		x += e.width + 2
	}
	return out
}

pub fn (mut t TWMTaskbar) tick(mut m WindowManager, mouse Vec2, clicked bool, consumed bool) bool {
	if !consumed && clicked {
		if (Rect{t.minimize_all_position.x, t.minimize_all_position.y, 16, 16}).is_vec2_in_rect(mouse) {
			m.minimize_all()
		} else if m.tutorial in [.unminimize_window, .complete] {
			for b in t.buttons(m) {
				if !b.closed && b.area.is_vec2_in_rect(mouse) {
					m.taskbar_select(b.window_id)
					break
				}
			}
		}
	}
	for mut e in t.entries {
		if e.closed { e.width -= 6 }
	}
	t.entries = t.entries.filter(!it.closed || it.width >= 6)
	return mouse.y >= t.area.y
}
