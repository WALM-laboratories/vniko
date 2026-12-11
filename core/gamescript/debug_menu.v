module gamescript

pub enum DebugMenuKind {
	save
	load
	flags
	variables
}

// DebugSaveMenu / DebugFlagMenu / DebugVarMenu: navigation and opacity,
// independent of files, audio and rendering. Selection persists across opens.
pub struct DebugMenu {
pub mut:
	kind           DebugMenuKind
	state          MenuState
	opacity        int
	selected       int
	first          int
	editing        bool
	save_selection int
	save_first     int
	flag_selection int
	var_selection  int
}

pub struct DebugMenuAction {
pub:
	sound string
	slot  int // 1..100 when a save/load is requested
}

pub fn (mut m DebugMenu) open(kind DebugMenuKind) {
	m.kind = kind
	m.state = .opening
	m.opacity = 0
	m.editing = false
	m.selected = match kind {
		.save, .load { m.save_selection }
		.flags { m.flag_selection }
		.variables { m.var_selection }
	}

	m.first = if kind in [.save, .load] { m.save_first } else { m.selected / 20 * 20 }
}

pub fn (mut m DebugMenu) close() {
	m.state = .closing
	m.opacity = 255
	m.editing = false
}

fn debug_repeat(i LogicalInput, b LogicalButton, opposite LogicalButton) bool {
	return i.is_pressed(b) || (i.is_held(b) && !i.is_held(opposite) && i.auto_trigger(b, 20, 4))
}

pub fn (mut m DebugMenu) tick(i LogicalInput, mut w GameWorld) DebugMenuAction {
	match m.state {
		.opening {
			m.opacity += 48
			if m.opacity >= 255 {
				m.opacity = 255
				m.state = .open
			}
			return DebugMenuAction{}
		}
		.closing {
			m.opacity -= 48
			if m.opacity <= 0 {
				m.opacity = 0
				m.state = .closed
			}
			return DebugMenuAction{}
		}
		.open {}
		else {
			return DebugMenuAction{}
		}
	}

	if i.is_pressed(.cancel) {
		if m.editing {
			m.editing = false
		} else {
			m.close()
		}
		return DebugMenuAction{
			sound: 'menu_cancel'
		}
	}
	mut step := 0
	if debug_repeat(i, .down, .up) {
		step = 1
	} else if debug_repeat(i, .up, .down) {
		step = -1
	} else if m.kind in [.flags, .variables] && debug_repeat(i, .left, .right) {
		step = -20
	} else if m.kind in [.flags, .variables] && debug_repeat(i, .right, .left) {
		step = 20
	}
	if step != 0 {
		if m.kind == .variables && m.editing {
			delta := match step {
				1 { -10 }
				-1 { 10 }
				-20 { -1 }
				else { 1 }
			}

			w.variables.set_variable(m.selected, w.variables.get_variable(m.selected) + delta)
		} else {
			count := match m.kind {
				.flags { w.flags.total_flags }
				.variables { w.variables.total_variables }
				else { 100 }
			}

			if count <= 0 { return DebugMenuAction{} }
			m.selected += step
			if m.selected < 0 { m.selected = count - 1 }
			if m.selected >= count { m.selected = 0 }
			match m.kind {
				.save, .load {
					if m.selected < m.first { m.first = m.selected }
					if m.selected >= m.first + 4 { m.first = m.selected - 3 }
					m.save_selection = m.selected
					m.save_first = m.first
				}
				.flags {
					m.first = m.selected / 20 * 20
					m.flag_selection = m.selected
				}
				.variables {
					m.first = m.selected / 20 * 20
					m.var_selection = m.selected
				}
			}
		}
		return DebugMenuAction{
			sound: 'menu_cursor'
		}
	}
	if i.is_pressed(.ok) {
		match m.kind {
			.save, .load { return DebugMenuAction{
					slot: m.selected + 1
				} }
			.flags { w.set_flag(m.selected, !w.flags.is_flag_set(m.selected, w.flag_context)) }
			.variables { m.editing = !m.editing }
		}

		return DebugMenuAction{
			sound: 'menu_decision'
		}
	}
	return DebugMenuAction{}
}
