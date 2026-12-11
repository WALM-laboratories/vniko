module gamescript

pub struct ManagedWindow {
pub mut:
	id          int
	program     LaunchableWindowType
	content_key string
	window      TWMWindow
}

pub struct WindowManager {
pub mut:
	windows           []ManagedWindow // front first
	screen            Vec2
	capacity          int          = 8 // supplied by host from taskbar geometry
	tutorial          TutorialStep = .complete
	previous_active   []int
	restore_available bool
	pending_removal   []int
	playthrough_timer i64
	timer_active      bool
mut:
	next_id int = 1
}

pub fn (m WindowManager) index(id int) int {
	for i, w in m.windows {
		if w.id == id { return i }
	}
	return -1
}

pub fn (m WindowManager) focused_id() int {
	for w in m.windows {
		if !w.window.minimized { return w.id }
	}
	return -1
}

// The journal is a draggable overlay, not a keyboard-driven application.
// Keep the actual window focus for taskbar selection and clover alignment.
pub fn (m WindowManager) keyboard_focused_id() int {
	for w in m.windows {
		if !w.window.minimized && w.program != .journal { return w.id }
	}
	return -1
}

// Front-to-back order for drawing and pointer hit testing. The journal must
// stay above the game without stealing its keyboard focus. Other applications
// retain their relative order. Modal dialogs and fullscreen take precedence.
pub fn (m WindowManager) display_order() []ManagedWindow {
	mut order := m.windows.clone()
	mut game, mut journal := -1, -1
	for i, w in order {
		if w.window.minimized { continue }
		if w.program == .oneshot && !w.window.modal_open && !w.window.maximized { game = i }
		if w.program == .journal { journal = i }
	}
	if game >= 0 && journal > game {
		w := order[journal]
		order.delete(journal)
		order.insert(game, w)
	}
	return order
}

pub fn (mut m WindowManager) bring_to_front(id int) {
	i := m.index(id)
	if i <= 0 { return }
	w := m.windows[i]
	m.windows.delete(i)
	m.windows.insert(0, w)
}

pub fn (mut m WindowManager) toggle_minimize(id int) bool {
	i := m.index(id)
	if i < 0 { return false }
	if m.tutorial !in [.minimize_window, .complete] && !(m.tutorial == .unminimize_window
		&& m.windows[i].window.minimized) {
		return false
	}
	m.windows[i].window.toggle_minimize(m.screen)
	if !m.windows[i].window.minimized { m.bring_to_front(id) }
	return true
}

pub fn (mut m WindowManager) taskbar_select(id int) {
	i := m.index(id)
	if i < 0 { return }
	if m.windows[i].window.minimized || m.focused_id() == id {
		m.toggle_minimize(id)
	} else {
		m.bring_to_front(id)
	}
}

pub fn (mut m WindowManager) add_window(program LaunchableWindowType, content_key string, w TWMWindow) !int {
	for existing in m.windows {
		if existing.program == program && existing.content_key == content_key {
			if existing.window.minimized {
				m.toggle_minimize(existing.id)
			} else {
				m.bring_to_front(existing.id)
			}
			return existing.id
		}
	}
	if m.windows.len >= m.capacity { return error('error_too_many_windows') }
	mut window := w
	window.position = Vec2{clamp_int((m.screen.x - w.content_size.x) / 2 - 2, 0, 2147483647), clamp_int((
		m.screen.y - w.content_size.y - 56) / 2, 0, 2147483647)}
	for {
		mut overlaps := false
		for e in m.windows {
			dx := window.position.x - e.window.position.x
			dy := window.position.y - e.window.position.y
			if (dx > -12 && dx < 12) || (dy > -12 && dy < 12) {
				overlaps = true
				break
			}
		}
		if !overlaps { break
		 }
		window.position = window.position + Vec2{13, 13}
	}
	id := m.next_id
	m.next_id++
	m.windows.insert(0, ManagedWindow{
		id:          id
		program:     program
		content_key: content_key
		window:      window
	})
	return id
}

pub fn (mut m WindowManager) request_close(id int) {
	if m.index(id) >= 0 && id !in m.pending_removal { m.pending_removal << id }
}

pub fn (mut m WindowManager) flush_removals() {
	for id in m.pending_removal {
		i := m.index(id)
		if i >= 0 { m.windows.delete(i) }
	}
	m.pending_removal.clear()
}

pub fn (mut m WindowManager) minimize_all() {
	if m.tutorial !in [.minimize_window, .complete] { return }
	active := m.windows.filter(!it.window.minimized).map(it.id)
	if active.len > 0 {
		for id in active {
			m.toggle_minimize(id)
		}
		m.previous_active = active.clone()
		m.restore_available = true
		return
	}
	if m.restore_available {
		for id in m.previous_active.reverse() {
			i := m.index(id)
			if i >= 0 && m.windows[i].window.minimized { m.toggle_minimize(id) }
		}
	}
	m.previous_active.clear()
	m.restore_available = false
}

pub fn (m WindowManager) unminimize_enabled() bool {
	return m.focused_id() == -1 && m.restore_available
}

pub fn (m WindowManager) is_open(program LaunchableWindowType) bool {
	return m.windows.any(it.program == program)
}

pub fn (m WindowManager) is_oneshot_maximized() bool {
	return m.windows.any(it.program == .oneshot && it.window.maximized)
}

pub fn (mut m WindowManager) resize_screen(size Vec2) ! {
	if size.x <= 0 || size.y <= 0 || m.screen.x <= 0 || m.screen.y <= 0 {
		return error('invalid screen dimensions')
	}
	for mut w in m.windows {
		w.window.resize_screen(m.screen, size)!
	}
	m.screen = size
}

pub fn (mut m WindowManager) update_window(id int, input WindowInput) WindowUpdate {
	i := m.index(id)
	if i < 0 { return WindowUpdate{} }
	action := m.windows[i].window.update(input)
	if action.close { m.request_close(id) }
	if action.minimize { m.toggle_minimize(id) }
	if action.maximize {
		j := m.index(id)
		if j >= 0 { m.windows[j].window.toggle_maximize() }
	}
	if action.focus { m.bring_to_front(id) }
	return action
}

pub fn (mut m WindowManager) tick() {
	if m.timer_active && m.playthrough_timer <= 999999999 { m.playthrough_timer++ }
	m.flush_removals()
}

pub fn (mut m WindowManager) reset_timer() {
	m.timer_active = false
	m.playthrough_timer = 0
}
