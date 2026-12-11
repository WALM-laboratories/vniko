module gamescript

pub struct MainMenuInput {
pub:
	left                 bool
	right                bool
	confirm              bool
	cancel               bool
	inventory            bool
	in_script            bool
	fast_travel_unlocked bool
}

pub struct MainMenuAction {
pub:
	sound        string
	menu         string
	common_event int
}

pub struct MainMenu {
pub mut:
	state        MenuState
	opacity      int
	cursor_timer int
	cursor_alpha f32 = 0.5
	index        int
}

pub fn (mut m MainMenu) open() MainMenuAction {
	m.state = .opening
	m.opacity = 0
	m.cursor_alpha = 0.5
	return MainMenuAction{
		sound: 'menu_decision'
	}
}

pub fn (mut m MainMenu) close() {
	m.state = .closing
	m.opacity = 255
}

pub fn (mut m MainMenu) tick(i MainMenuInput) []MainMenuAction {
	mut out := []MainMenuAction{}
	match m.state {
		.opening {
			m.opacity += 48
			if m.opacity >= 255 {
				m.opacity = 255
				m.state = .open
			}
		}
		.closing {
			m.opacity -= 48
			if m.opacity <= 0 {
				m.opacity = 0
				m.state = .closed
			}
		}
		.open {
			m.cursor_timer = (m.cursor_timer + 1) % 32
			d := 16 - m.cursor_timer
			m.cursor_alpha = 0.5 + f32(if d < 0 { -d } else { d }) / 32
			if i.in_script { return out }
			old := m.index
			if i.left {
				m.index = clamp_int(old - 1, 0, 2)
			} else if i.right {
				m.index = clamp_int(old + 1, 0, 2)
			}
			if m.index != old { out << MainMenuAction{
					sound: 'menu_cursor'
				} }
			if i.confirm {
				match m.index {
					0 {
						if i.fast_travel_unlocked {
							out << MainMenuAction{
								menu:  'fast_travel'
								sound: 'menu_decision'
							}
						} else {
							out << MainMenuAction{
								common_event: 4
								sound:        'menu_buzzer'
							}
						}
					}
					1 {
						out << MainMenuAction{
							common_event: 15
						}
						m.close()
					}
					2 {
						out << MainMenuAction{
							menu:  'settings'
							sound: 'menu_decision'
						}
					}
					else {}
				}
			} else if i.cancel {
				out << MainMenuAction{
					sound: 'menu_cancel'
				}
				m.close()
			} else if i.inventory {
				m.close()
				out << MainMenuAction{
					menu: 'inventory'
				}
			}
		}
		else {}
	}

	return out
}
