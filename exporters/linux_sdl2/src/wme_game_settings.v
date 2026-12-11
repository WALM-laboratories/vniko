module main

import core
import core.gamescript
import json
import math

const oneshot_settings_labels = [
	'fullscreen',
	'movement',
	'colorblind',
	'vibration',
	'screentear',
	'chromaaberration',
	'fullscreen_scaling',
	'fullscreen_border',
	'automash',
]

struct OneshotSettingsMenu {
mut:
	state    gamescript.MenuState
	opacity  int
	selected int
	offsets  [9]int
	colors   [9]int = [128, 128, 128, 128, 128, 128, 128, 128, 128]!
}

fn (s GameSession) oneshot_setting_hidden(index int) bool {
	return !s.oneshot.window.maximized && index in [6, 7]
}

fn (mut s GameSession) tick_oneshot_settings(mut host WmeBootHost) ! {
	match s.game_settings.state {
		.opening {
			s.game_settings.opacity = math.min(255, s.game_settings.opacity + 20)
			for i in 0 .. oneshot_settings_labels.len {
				if s.game_settings.offsets[i] < 30 {
					s.game_settings.offsets[i] += 6
					return
				}
			}
			if s.game_settings.opacity == 255 {
				s.game_settings.state = .open
			}
		}
		.closing {
			s.game_settings.opacity = math.max(0, s.game_settings.opacity - 20)
			if s.game_settings.opacity == 0 {
				s.game_settings.state = .closed
			}
		}
		.open {
			up, down := s.logical.is_pressed(.up), s.logical.is_pressed(.down)
			if up || down {
				direction := if up { -1 } else { 1 }
				n := oneshot_settings_labels.len
				mut index := (s.game_settings.selected + n + direction) % n
				for s.oneshot_setting_hidden(index) {
					index = (index + n + direction) % n
				}
				s.game_settings.selected = index
				host.play_sfx('menu_cursor', 100, 100)!
			}
			if s.oneshot_setting_hidden(s.game_settings.selected) {
				s.game_settings.selected = 5
			}
			for i in 0 .. oneshot_settings_labels.len {
				if i == s.game_settings.selected {
					s.game_settings.offsets[i] = math.min(50, s.game_settings.offsets[i] + 6)
					s.game_settings.colors[i] = math.min(255, s.game_settings.colors[i] + 10)
				} else {
					s.game_settings.offsets[i] = math.max(30, s.game_settings.offsets[i] - 6)
					s.game_settings.colors[i] = math.max(128, s.game_settings.colors[i] - 10)
				}
			}
			left := s.logical.is_pressed(.left)
			if left || s.logical.is_pressed(.right) || s.logical.is_pressed(.ok) {
				s.change_oneshot_setting(left)
				host.play_sfx('menu_decision', 100, 100)!
			}
			if s.logical.is_pressed(.cancel) {
				if !host.headless && !s.read_only_profile {
					s.write_profile_file(gamescript.new_save_request(gamescript.settings_save_name,
						json.encode(s.saves.settings), true))!
				}
				s.game_settings.state = .closing
				host.play_sfx('menu_cancel', 100, 100)!
			}
		}
		else {}
	}
}

fn (mut s GameSession) change_oneshot_setting(left bool) {
	match s.game_settings.selected {
		0 {
			s.toggle_oneshot_maximize()
		}
		1 {
			s.saves.settings.default_movement_run = !s.saves.settings.default_movement_run
		}
		2 {
			s.saves.settings.colorblind_mode = !s.saves.settings.colorblind_mode
			s.world.flag_context.colorblind_mode = s.saves.settings.colorblind_mode
		}
		3 {
			s.saves.settings.controller_vibration = !s.saves.settings.controller_vibration
		}
		4 {
			s.saves.settings.screen_tear = !s.saves.settings.screen_tear
		}
		5 {
			s.saves.settings.chromatic_aberration = !s.saves.settings.chromatic_aberration
		}
		6 {
			modes := [gamescript.FullscreenScaling.smooth, .sharp, .integer]
			direction := if left { -1 } else { 1 }
			mode := modes[(modes.index(s.fullscreen_game_scaling()) + modes.len + direction) % modes.len]
			s.saves.settings.fullscreen_scaling = mode
		}
		7 {
			s.saves.settings.fullscreen_border = !s.saves.settings.fullscreen_border
		}
		8 {
			s.saves.settings.automash_enabled = !s.saves.settings.automash_enabled
			s.logical.automash_enabled = s.saves.settings.automash_enabled
		}
		else {}
	}
}

fn (e Exporter) draw_oneshot_settings(host WmeBootHost, s GameSession) {
	menu := s.game_settings
	if menu.state == .closed {
		return
	}
	e.fill_screen_alpha(u8(menu.opacity * 180 / 255))
	fonts := host.assets.fonts
	fonts.draw(e.renderer, host.locale.twm_text('settings_title'), 26, 48, FontPaint{
		color: core.Color{255, 255, 255, u8(menu.opacity)}
	})
	settings := s.saves.settings
	enabled := [s.oneshot.window.maximized, settings.default_movement_run, settings.colorblind_mode,
		settings.controller_vibration, settings.screen_tear, settings.chromatic_aberration, false,
		settings.fullscreen_border, settings.automash_enabled]
	mut y := 118
	for i, label in oneshot_settings_labels {
		if s.oneshot_setting_hidden(i) {
			continue
		}
		if i == 8 {
			y += 32
		}
		value := match i {
			1 {
				if enabled[i] { 'run' } else { 'walk' }
			}
			6 {
				'fullscreen_scaling_${s.fullscreen_game_scaling()}'
			}
			else {
				if enabled[i] { 'on' } else { 'off' }
			}
		}

		paint := FontPaint{
			color: core.Color{255, 255, 255, u8(menu.colors[i] * menu.opacity / 255)}
		}
		name := host.locale.twm_text('settings_' + label).replace('@MASHTEXT', 'C')
		clipped := fonts.fit_twm(name, .game, 1, 360)
		fonts.draw(e.renderer, clipped, 30 + menu.offsets[i], y, paint)
		fonts.draw(e.renderer, host.locale.twm_text('settings_' + value), 400 + menu.offsets[i], y,
			paint)
		y += 32
	}
}
