module gamescript

pub enum TitleAction {
	none
	cursor
	settings
	close_start
	close_exit
	close_memory
	start
	exit
	memory
}
pub struct TitleInput {
pub:
	up              bool
	down            bool
	confirm         bool
	other_menu_open bool
}

pub struct TitleScreenManager {
pub mut:
	state          MenuState
	fade_opacity   int = 255
	selected       int
	memory_enabled bool
	help_timer     int
	any_selected   bool
	cursor_moved   bool
	show_help      bool
	help_fade      int
}

pub fn (mut t TitleScreenManager) open(memory_flag160 bool, memory_flag152 bool) {
	t.memory_enabled = memory_flag160 && memory_flag152
	t.selected = clamp_int(t.selected, 0, if t.memory_enabled { 3 } else { 2 })
	t.fade_opacity = 255
	t.state = .opening
}

pub fn (t TitleScreenManager) options() []string {
	mut out := ['title_option_start', 'title_option_settings', 'title_option_exit']
	if t.memory_enabled { out << 'title_option_dots' }
	return out
}

pub fn (t TitleScreenManager) help_alpha() u8 {
	return u8(t.help_fade * 180 / 60)
}

pub fn (mut t TitleScreenManager) tick(i TitleInput) []TitleAction {
	mut out := []TitleAction{}
	if !t.any_selected && !t.show_help {
		t.help_timer++
		if (!t.cursor_moved && t.help_timer >= 600) || t.help_timer >= 1200 { t.show_help = true }
	}
	if t.show_help && t.help_fade < 60 { t.help_fade++ }
	match t.state {
		.opening {
			t.fade_opacity -= 5
			if t.fade_opacity <= 0 {
				t.fade_opacity = 0
				t.state = .open
			}
		}
		.closing {
			t.fade_opacity += 5
			if t.fade_opacity >= 255 {
				t.fade_opacity = 255
				t.state = .closed
				match t.selected {
					0 { out << .start }
					2 { out << .exit }
					3 { out << .memory }
					else {}
				}
			}
		}
		.open {
			if i.other_menu_open { return out }
			old := t.selected
			if i.up {
				t.selected = clamp_int(old - 1, 0, t.options().len - 1)
			} else if i.down {
				t.selected = clamp_int(old + 1, 0, t.options().len - 1)
			}
			if t.selected != old {
				t.cursor_moved = true
				out << .cursor
			}
			if i.confirm {
				t.any_selected = true
				if t.selected == 1 {
					out << .settings
				} else {
					t.fade_opacity = 0
					t.state = .closing
					match t.selected {
						0 { out << .close_start }
						2 { out << .close_exit }
						3 { out << .close_memory }
						else {}
					}
				}
			}
		}
		else {}
	}

	return out
}
