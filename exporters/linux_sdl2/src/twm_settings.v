module main

import core.gamescript
import math
import os
import time

fn C.SDL_RenderSetVSync(renderer voidptr, vsync int) int

fn linux_twm_capabilities(host WmeBootHost) gamescript.TwmCapabilities {
	return gamescript.TwmCapabilities{
		keyboard_controls: true
		gamepad_controls:  host.gamepad_controls
		fullscreen:        !host.headless
		resolution:        !host.headless
		vsync:             !host.headless
		scaling:           true
		brightness:        !host.headless
		music:             true
		sound:             true
		language:          true
	}
}

fn read_startup_desktop(dir string) !gamescript.DesktopSaveData {
	text := read_profile_data(dir, 'desktop.dat', false)!
	if text == '' { return gamescript.DesktopSaveData{} }
	return gamescript.decode_desktop_save(text)
}

fn (mut s GameSession) tick_twm_theme() {
	if mut theme := s.themes[s.layout.current_theme] {
		theme.update()
		s.themes[s.layout.current_theme] = theme
	}
}

struct TwmSettingsControls {
mut:
	brightness gamescript.SliderControl
	music      gamescript.SliderControl
	sound      gamescript.SliderControl
}

fn new_twm_settings_controls(layout gamescript.DesktopSaveData) TwmSettingsControls {
	mut brightness := gamescript.new_slider_control('customize_slider_label_brightness', 50, 150, gamescript.Vec2{244, 8},
		232, true, false)
	brightness.value = layout.gamma
	brightness.suffix = '%'
	mut music := gamescript.new_slider_control('customize_slider_label_musicvolume', 0, 100, gamescript.Vec2{244, 48},
		232, true, false)
	mut sound := gamescript.new_slider_control('customize_slider_label_soundvolume', 0, 100, gamescript.Vec2{244, 88},
		232, true, false)
	music.value = layout.bgm_volume
	sound.value = layout.sfx_volume
	music.suffix = '%'
	sound.suffix = '%'
	return TwmSettingsControls{
		brightness: brightness
		music:      music
		sound:      sound
	}
}

fn twm_setting_area(p gamescript.Vec2, col int, y int) gamescript.Rect {
	return gamescript.Rect{p.x + 4 + 240 * col, p.y + y, 232, 16}
}

fn twm_arrow_hit(area gamescript.Rect, p gamescript.Vec2) bool {
	return gamescript.Rect{area.x, area.y, 16, 16}.is_vec2_in_rect(p)
		|| gamescript.Rect{area.x + area.w - 16, area.y, 16, 16}.is_vec2_in_rect(p)
}

fn (mut s GameSession) tick_twm_settings(w gamescript.TWMWindow, mut controls TwmSettingsControls, pointer gamescript.PointerInput, over bool, mut host WmeBootHost) ! {
	p := w.content_origin()
	caps := s.twm_caps
	if caps.brightness {
		result := controls.brightness.tick(p, pointer, over)
		if result.changed {
			s.layout.gamma = result.value
			s.desktop_changed = true
		}
	}
	if caps.music {
		result := controls.music.tick(p, pointer, over)
		if result.changed {
			s.layout.bgm_volume = result.value
			host.bgm_percent = result.value
			host.apply_song_gain()
			s.desktop_changed = true
		}
	}
	if caps.sound {
		result := controls.sound.tick(p, pointer, over)
		if result.changed {
			s.layout.sfx_volume = result.value
			host.sfx_percent = result.value
			host.audio.set_bgs_gain(f32(host.bgs.volume) * result.value / 10000)
			s.desktop_changed = true
		}
	}
	if !pointer.clicked || !over { return }
	pos := pointer.position
	if caps.vsync && twm_arrow_hit(twm_setting_area(p, 0, 24), pos) {
		value := !s.layout.vsync_enabled
		if C.SDL_RenderSetVSync(host.assets.renderer, if value { 1 } else { 0 }) == 0 {
			s.layout.vsync_enabled = value
			s.desktop_changed = true
		} else {
			eprintln('TWM: renderer refused VSync change')
		}
	} else if twm_arrow_hit(twm_setting_area(p, 0, 64), pos) {
		s.layout.badge_toasts_enabled = !s.layout.badge_toasts_enabled
		s.unlocks.badge_toasts_enabled = s.layout.badge_toasts_enabled
		if s.twm_toasts.count() < 5 {
			icon := if s.layout.badge_toasts_enabled {
				'achievements/unknown'
			} else {
				'achievements/unknown_gray'
			}
			key := if s.layout.badge_toasts_enabled {
				'badge_toasts_enabled_text'
			} else {
				'badge_toasts_disabled_text'
			}
			s.twm_toasts.add(icon, host.locale.twm_text(key))
		}
		s.desktop_changed = true
	} else if caps.scaling && twm_arrow_hit(twm_setting_area(p, 0, 144), pos) {
		s.layout.system_scaling_smooth = !s.layout.system_scaling_smooth
		s.desktop_changed = true
	} else if caps.fullscreen && twm_arrow_hit(twm_setting_area(p, 1, 144), pos) {
		value := !s.layout.fullscreen
		flags := if value { u32(C.SDL_WINDOW_FULLSCREEN_DESKTOP) } else { u32(0) }
		if C.SDL_SetWindowFullscreen(host.window, flags) == 0 {
			s.layout.fullscreen = value
			s.desktop_changed = true
		} else {
			eprintln('TWM: window mode change failed')
		}
	} else if twm_setting_area(p, 0, 168).is_vec2_in_rect(pos) {
		s.twm_hide_ui = true
	} else if caps.resolution && twm_setting_area(p, 0, 104).is_vec2_in_rect(pos) {
		s.open_twm_picker(.resolution, mut host)
	} else if caps.language && twm_setting_area(p, 1, 168).is_vec2_in_rect(pos) {
		if s.oneshot_id != 0 {
			s.delete_window = -1
			s.delete_confirm = false
			s.delete_message = 'cant_change_language_when_oneshot_running'
		} else {
			s.open_twm_picker(.language_confirm, mut host)
		}
	}
}

fn (e Exporter) draw_twm_setting_button(mut assets GameAssets, area gamescript.Rect, text string, arrows bool, theme gamescript.TwmTheme) ! {
	color := if area.is_vec2_in_rect(assets.ui_pointer)
		&& (!arrows || twm_arrow_hit(area, assets.ui_pointer)) {
		theme.primary_variant
	} else {
		theme.primary
	}
	e.fill_twm_rect(area, twm_color(color, 255))
	e.fill_twm_rect(area.shrink(1), twm_color(theme.background, 255))
	if arrows {
		e.draw_twm_small_icon_color(mut assets, 'arrow_left', area.xy(), twm_color(theme.primary,
			255))!
		e.draw_twm_small_icon_color(mut assets, 'arrow_right', gamescript.Vec2{area.x + area.w - 16, area.y}, twm_color(theme.primary,
			255))!
	}
	paint := FontPaint{
		...twm_font
		color: twm_color(color, 255)
	}
	label := assets.fonts.fit_twm(text, .os, 2, area.w - if arrows { 36 } else { 4 })
	assets.fonts.draw_centered(e.renderer, label, area.x + area.w / 2, area.y + 2, paint)
}

fn (e Exporter) draw_twm_slider(mut assets GameAssets, slider gamescript.SliderControl, p gamescript.Vec2, locale gamescript.LanguageManager, theme gamescript.TwmTheme) ! {
	if !slider.active { return }
	area := slider.area.translated(p)
	e.fill_twm_rect(area, twm_color(theme.primary, 255))
	mut remaining := area.shrink(1)
	ratio := if slider.max > slider.min {
		f32(slider.value - slider.min) / (slider.max - slider.min)
	} else {
		f32(0)
	}
	if slider.vertical {
		delta := int(remaining.h * ratio)
		remaining.y += delta
		remaining.h -= delta
	} else {
		delta := int(remaining.w * ratio)
		remaining.x += delta
		remaining.w -= delta
	}
	e.fill_twm_rect(remaining, twm_color(theme.background, 255))
	left := if slider.vertical { 'arrow_up' } else { 'arrow_left' }
	right := if slider.vertical { 'arrow_down' } else { 'arrow_right' }
	e.draw_twm_small_icon_color(mut assets, left, slider.left.area.xy() + p, twm_color(theme.primary,
		255))!
	e.draw_twm_small_icon_color(mut assets, right, slider.right.area.xy() + p, twm_color(theme.primary,
		255))!
	e.draw_twm_small_icon_color(mut assets, 'knob', slider.knob() + p, twm_color(if slider.grabbed {
		theme.primary_variant
	} else {
		theme.primary
	}, 255))!
	if slider.label != '' {
		label := '${locale.twm_text(slider.label)}: ${slider.value}${slider.suffix}'
		assets.fonts.draw_centered(e.renderer, label, p.x + slider.pos.x + slider.length / 2, p.y +
			slider.pos.y + 2, FontPaint{ ...twm_font, color: twm_color(theme.primary, 255) })
	}
}

fn (e Exporter) draw_twm_settings(mut assets GameAssets, w gamescript.TWMWindow, controls TwmSettingsControls, layout gamescript.DesktopSaveData, caps gamescript.TwmCapabilities, locale gamescript.LanguageManager, theme gamescript.TwmTheme) ! {
	p := w.content_origin()
	paint := FontPaint{
		...twm_font
		color: twm_color(theme.primary, 255)
	}
	for i, label in ['vsync', 'badgetoasts', 'resolution', 'system_scaling', 'fullscreen'] {
		if (i == 0 && !caps.vsync) || (i == 2 && !caps.resolution) || (i == 3 && !caps.scaling) || (i == 4 && !caps.fullscreen) { continue
		 }
		col := if i == 4 { 1 } else { 0 }
		y := if i == 4 { 144 } else { 24 + i * 40 }
		mut text := locale.twm_text('customize_chooser_label_' + label)
		if i == 2 {
			r := gamescript.twm_desktop_resolution(layout)
			text += ': ${r.x}x${r.y}'
		}
		assets.fonts.draw_centered(e.renderer, text, p.x + 120 + col * 240, p.y + y - 18, paint)
		value := match i {
			0 {
				if layout.vsync_enabled { 'settings_on' } else { 'settings_off' }
			}
			1 {
				if layout.badge_toasts_enabled { 'settings_on' } else { 'settings_off' }
			}
			2 {
				'change_resolution_button'
			}
			3 {
				if layout.system_scaling_smooth {
					'customize_system_scaling_smooth'
				} else {
					'customize_system_scaling_sharp'
				}
			}
			else {
				if layout.fullscreen { 'settings_on' } else { 'settings_off' }
			}
		}

		e.draw_twm_setting_button(mut assets, twm_setting_area(p, col, y), locale.twm_text(value),
			i != 2, theme)!
	}
	if caps.brightness { e.draw_twm_slider(mut assets, controls.brightness, p, locale, theme)! }
	if caps.music { e.draw_twm_slider(mut assets, controls.music, p, locale, theme)! }
	if caps.sound { e.draw_twm_slider(mut assets, controls.sound, p, locale, theme)! }
	e.draw_twm_setting_button(mut assets, twm_setting_area(p, 0, 168),
		locale.twm_text('customize_view_wallpaper_button'), false, theme)!
	if caps.language {
		e.draw_twm_setting_button(mut assets, twm_setting_area(p, 1, 168),
			locale.twm_text('change_language_button'), false, theme)!
	}
}

enum TwmPickerKind {
	none
	resolution
	language_confirm
	language
}
struct TwmSettingsPicker {
mut:
	kind         TwmPickerKind
	resolution   gamescript.ResolutionSelectModalWindow
	language     gamescript.LanguageSelectModalWindow
	confirmation gamescript.ModalWindow
}

fn (mut s GameSession) open_twm_picker(kind TwmPickerKind, mut host WmeBootHost) {
	mut picker := TwmSettingsPicker{
		kind: kind
	}
	match kind {
		.resolution {
			lines := host.assets.fonts.wrap_twm(host.locale.twm_text('select_resolution_modal_window'),
				.os, 2, 152)
			mut resolutions := [gamescript.Vec2{1280, 720}, gamescript.Vec2{1600, 900},
				gamescript.Vec2{1920, 1080}, gamescript.Vec2{960, 720},
				gamescript.Vec2{1200, 900}, gamescript.Vec2{1440, 1080},
				gamescript.Vec2{1280, 800}]
			current := gamescript.twm_desktop_resolution(s.layout)
			if current !in resolutions { resolutions << current }
			picker.resolution = gamescript.new_resolution_select_modal(lines, resolutions, current)
			picker.resolution.modal.window.position = (s.windows.screen -
				picker.resolution.modal.window.content_size - gamescript.Vec2{4, 28}).div(2)
		}
		.language_confirm {
			lines := host.assets.fonts.wrap_twm(host.locale.twm_text('change_language_yesno'), .os,
				2, 152)
			picker.confirmation = gamescript.new_modal_window(.yes_no, lines, false)
			picker.confirmation.window.position = (s.windows.screen -
				picker.confirmation.window.content_size - gamescript.Vec2{4, 28}).div(2)
		}
		.language {
			lines := host.assets.fonts.wrap_twm(host.locale.twm_text('select_language_modal_window'),
				.os, 2, 152)
			options := host.locale.options()
			picker.language = gamescript.new_language_select_modal(lines, options,
				host.locale.current.lang_code)
			picker.language.modal.window.position = (s.windows.screen -
				picker.language.modal.window.content_size - gamescript.Vec2{4, 28}).div(2)
		}
		else {}
	}

	s.twm_picker = picker
	if kind != .none {
		host.play_sfx(s.modal_noise.next_noise(time.now().unix()), 50, 100) or {
			eprintln('TWM: ${err}')
		}
	}
}

fn twm_picker_button(w gamescript.TWMWindow, p gamescript.Vec2) gamescript.Rect {
	return gamescript.Rect{w.content_origin().x + p.x, w.content_origin().y + p.y, 56, 16}
}

fn (mut s GameSession) tick_twm_picker(input FrameInput, mut host WmeBootHost) ! {
	if s.logical.is_pressed(.cancel) {
		s.twm_picker = TwmSettingsPicker{}
		return
	}
	pointer := input.pointer
	match s.twm_picker.kind {
		.resolution {
			mut m := &s.twm_picker.resolution
			m.tick(pointer, true)
			for i, p in m.button_positions() {
				if pointer.clicked
					&& twm_picker_button(m.modal.window, p).is_vec2_in_rect(pointer.position) {
					if i == 0 {
						if size := m.selected_resolution() {
							s.layout.set_resolution(size, false)
							if !host.headless && !s.layout.fullscreen {
								C.SDL_SetWindowSize(host.window, size.x, size.y)
							}
							s.desktop_changed = true
						}
					}
					s.twm_picker = TwmSettingsPicker{}
					return
				}
			}
		}
		.language_confirm {
			response := s.twm_picker.confirmation.pointer_response(pointer)
			if response == .yes {
				s.open_twm_picker(.language, mut host)
			} else if response == .no {
				s.twm_picker = TwmSettingsPicker{}
			}
		}
		.language {
			mut m := &s.twm_picker.language
			m.chooser.tick(m.modal.window.content_origin(), pointer, true)
			for i, p in m.button_positions() {
				if pointer.clicked
					&& twm_picker_button(m.modal.window, p).is_vec2_in_rect(pointer.position) {
					if i == 0 {
						if lang := m.selected_language() {
							s.restart_language = lang
							s.restart_ticks = 1
						}
					}
					s.twm_picker = TwmSettingsPicker{}
					return
				}
			}
		}
		else {}
	}
}

fn (e Exporter) draw_twm_picker(mut assets GameAssets, picker TwmSettingsPicker, locale gamescript.LanguageManager, theme gamescript.TwmTheme) ! {
	if picker.kind == .language_confirm {
		e.draw_twm_modal(mut assets, picker.confirmation, locale, theme)!
		return
	}
	m := if picker.kind == .resolution { picker.resolution.modal } else { picker.language.modal }
	w := m.window
	e.draw_twm_window_frame(mut assets, w, locale, theme, .complete)!
	p := w.content_origin()
	paint := FontPaint{
		...twm_font
		raw_os: true
		color:  twm_color(theme.primary, 255)
	}
	for i, line in m.lines {
		assets.fonts.draw_centered(e.renderer, line, p.x + 80, p.y + 1 + i * 12, paint)
	}
	if picker.kind == .resolution {
		r := picker.resolution
		for row in 0 .. 5 {
			idx := row + r.slider.value
			if idx >= r.resolutions.len { break
			 }
			area := gamescript.Rect{p.x + 4, p.y + m.lines.len * 12 + 8 + row * 20, 132, 19}
			if idx == r.selected || idx == r.hovered {
				e.fill_twm_rect(area, twm_color(theme.primary_variant, 255))
			}
			size := r.resolutions[idx]
			assets.fonts.draw_centered(e.renderer, '${size.x}x${size.y}', area.x + 66, area.y + 2,
				paint)
		}
		e.draw_twm_slider(mut assets, r.slider, p, locale, theme)!
	} else {
		c := picker.language.chooser
		if item := c.value() {
			area := c.area.translated(p)
			e.draw_twm_setting_button(mut assets, area, '', true, theme)!
			tex := assets.load('the_world_machine/languages/' + item.key)!
			draw_game_texture(e.renderer, tex, SdlRect{0, 0, tex.w, tex.h}, SdlRect{area.x +
				(area.w - tex.w) / 2, area.y + (area.h - tex.h) / 2, tex.w, tex.h}, 255,
				C.SDL_BLENDMODE_BLEND, 255)
		}
	}
	buttons := if picker.kind == .resolution {
		picker.resolution.button_positions()
	} else {
		picker.language.button_positions()
	}
	for i, point in buttons {
		key := if i == 0 { 'dialog_ok' } else { 'dialog_cancel' }
		e.draw_twm_setting_button(mut assets, twm_picker_button(w, point), locale.twm_text(key),
			false, theme)!
	}
}
