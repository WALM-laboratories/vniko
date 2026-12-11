module main

import core.gamescript

struct PspTitleFrameKey {
	language string
	gamma int
	selected int
	memory_enabled bool
	help_alpha u8
	pad_help bool
	bindings [5]string
}

fn psp_title_frame_key(title gamescript.TitleScreenManager, settings gamescript.MenuState, language string, gamma int, glyph_mode gamescript.LogicalGlyphMode, input gamescript.InputMapping) ?PspTitleFrameKey {
	help := title.help_alpha()
	if title.state != .open || title.fade_opacity != 0 || settings != .closed
		|| (help != 0 && help != 180) {
		return none
	}
	mut bindings := [5]string{}
	pad_help := help != 0 && glyph_mode == .gamepad
	if help != 0 {
		if pad_help {
			bindings[0] = input.gamepad['move']
			bindings[1] = input.gamepad['ok']
		} else {
			bindings = [input.keyboard['up'], input.keyboard['down'], input.keyboard['left'],
				input.keyboard['right'], input.keyboard['ok']]!
		}
	}
	return PspTitleFrameKey{language, gamma, title.selected, title.memory_enabled, help, pad_help, bindings}
}
