module main

import core.gamescript
import os
import time

struct TwmControlsView {
mut:
	pad      bool
	scroll   gamescript.SliderControl
	move     gamescript.SliderControl
	mouse    gamescript.SliderControl
	speed    gamescript.SliderControl
	tabs     []gamescript.IconButton
	edits    []gamescript.IconButton
	reset    gamescript.IconButton
	was_held bool
}

struct ControlsDialog {
mut:
	owner   int
	reset   bool
	modal   gamescript.ModalWindow
	capture gamescript.ControlCapture
}

fn controls_actions(pad bool) []string {
	return if pad { gamescript.control_gamepad_actions } else { gamescript.control_keyboard_actions }
}

fn new_twm_controls(mapping gamescript.InputMapping, pad bool, caps gamescript.TwmCapabilities) TwmControlsView {
	mut v := TwmControlsView{
		pad:    caps.gamepad_controls && (pad || !caps.keyboard_controls)
		scroll: gamescript.new_slider_control('', 0, 4, gamescript.Vec2{222, 36}, 164, true, true)
		move:   gamescript.new_slider_control('controls_app_move_deadzone_slider_label', 0, 50, gamescript.Vec2{246, 8},
			200, true, false)
		mouse:  gamescript.new_slider_control('controls_app_mouse_deadzone_slider_label', 0, 50, gamescript.Vec2{246, 48},
			200, true, false)
		speed:  gamescript.new_slider_control('controls_app_mouse_speed_slider_label', 2, 8, gamescript.Vec2{246, 88},
			200, true, false)
		tabs:   [gamescript.IconButton{ area: gamescript.Rect{8, 4, 40, 24} },
			gamescript.IconButton{ area: gamescript.Rect{56, 4, 40, 24} }]
		reset:  gamescript.IconButton{
			area: gamescript.Rect{246, 178, 200, 16}
		}
	}
	v.scroll.scroll_zone = gamescript.Rect{0, 34, 240, 168}
	v.scroll.max = controls_actions(v.pad).len - 5
	v.move.increment = 2
	v.mouse.increment = 2
	for i in 0 .. 5 {
		v.edits << gamescript.IconButton{
			area: gamescript.Rect{188, 34 + i * 34, 32, 32}
		}
	}
	v.sync(mapping)
	return v
}

fn (mut v TwmControlsView) sync(mapping gamescript.InputMapping) {
	v.move.value = mapping.move_deadzone
	v.mouse.value = mapping.mouse_deadzone
	v.speed.value = mapping.mouse_speed
}

fn controls_label(action string) string {
	return 'controls_button_' + action.replace('_', '')
}

fn (mut s GameSession) load_controls(dir string) {
	s.controls_mapping = gamescript.default_input_mapping()
	s.sync_control_runtime()
	text := read_optional_game_file(os.join_path(dir, 'input_mapping_v.json')) or {
		eprintln('TWM: input mapping read failed: ${err}')
		return
	}
	if text == '' {
		legacy := read_optional_game_file(os.join_path(dir, 'input_mapping.dat')) or {
			eprintln('TWM: legacy mapping read failed: ${err}')
			return
		}
		if legacy == '' { return }
		imported := gamescript.decode_legacy_input_mapping(legacy) or {
			eprintln('TWM: legacy mapping rejected: ${err}')
			return
		}
		s.controls_mapping = imported
		s.sync_control_runtime()
		s.controls_dirty = true
		return
	}
	mapping := gamescript.decode_portable_input_mapping(text) or {
		eprintln('TWM: invalid input mapping: ${err}')
		return
	}
	if mapping.control_keys_valid() { s.controls_mapping = mapping }
	s.sync_control_runtime()
}

fn (mut s GameSession) sync_control_runtime() {
	s.logical.move_deadzone = s.controls_mapping.move_deadzone
	s.logical.mouse_deadzone = s.controls_mapping.mouse_deadzone
	s.logical.mouse_speed = s.controls_mapping.mouse_speed
}

fn (mut s GameSession) save_controls(headless bool) {
	if !s.controls_dirty || headless || s.read_only_profile { return }
	request := s.controls_mapping.portable_save_request() or {
		eprintln('TWM: invalid control mapping: ${err}')
		return
	}
	s.write_profile_file(request) or {
		eprintln('TWM: input mapping save failed: ${err}')
		return
	}
	s.controls_dirty = false
}

fn (mut s GameSession) open_controls_dialog(id int, w gamescript.TWMWindow, action string, pad bool, reset bool, mut host WmeBootHost) {
	key := if reset {
		'controls_app_default_controls_confirm_popup'
	} else if !pad {
		'controls_key_assign_prompt'
	} else if action in ['move', 'move_mouse'] {
		'controls_stick_assign_prompt'
	} else {
		'controls_button_assign_prompt'
	}
	message := host.locale.twm_text(key).replace('{0}',
		host.locale.twm_text(controls_label(action))).replace('\\n', '\n')
	mut lines := []string{}
	for line in message.split_into_lines() {
		if line == '' {
			lines << ''
		} else {
			lines << host.assets.fonts.wrap_twm(line, .os, 2, 152)
		}
	}
	kind := if reset {
		gamescript.ModalType.yes_no
	} else if !pad {
		.key_assign
	} else if action in ['move', 'move_mouse'] {
		.stick_assign
	} else {
		.button_assign
	}
	mut modal := gamescript.new_modal_window(kind, lines, false)
	mut parent := w
	modal.window.position = parent.attach_modal(modal.window.content_size, s.windows.screen)
	s.controls_dialog = ControlsDialog{
		owner:   id
		reset:   reset
		modal:   modal
		capture: gamescript.ControlCapture{
			action: action
			pad:    pad
		}
	}
	host.play_sfx(s.modal_noise.next_noise(time.now().unix()), 50, 100) or {
		eprintln('TWM: ${err}')
	}
}

fn (mut s GameSession) tick_controls_dialog(input FrameInput, mut host WmeBootHost) {
	mut done := false
	mut changed := false
	if s.controls_dialog.reset {
		if input.pointer.clicked {
			if twm_modal_button(s.controls_dialog.modal, 0).is_vec2_in_rect(input.pointer.position) {
				s.controls_mapping = gamescript.default_input_mapping()
				changed = true
				done = true
			} else if twm_modal_button(s.controls_dialog.modal, 1).is_vec2_in_rect(input.pointer.position) {
				done = true
			}
		}
	} else {
		p := input.physical
		result := s.controls_dialog.capture.tick(p.keys, p.buttons, p.left, p.right)
		if result.finished {
			done = true
			if result.value != '' {
				changed = s.controls_mapping.rebind_control(s.controls_dialog.capture.action,
					result.value, s.controls_dialog.capture.pad)
			}
		}
	}
	if changed {
		s.sync_control_runtime()
		s.controls_dirty = true
		if mut view := s.desktop_views[s.controls_dialog.owner] {
			view.controls.sync(s.controls_mapping)
			s.desktop_views[s.controls_dialog.owner] = view
		}
		s.save_controls(host.headless)
	}
	if done { s.controls_dialog = ControlsDialog{} }
}

fn (mut s GameSession) tick_twm_controls(id int, w gamescript.TWMWindow, mut v TwmControlsView, input FrameInput, over bool, mut host WmeBootHost) ! {
	p := w.content_origin()
	pointer := input.pointer
	caps := s.twm_caps
	for i in 0 .. v.tabs.len {
		allowed := if i == 0 { caps.gamepad_controls } else { caps.keyboard_controls }
		v.tabs[i].clickable = allowed && v.pad != (i == 0)
		if v.tabs[i].tick(p, pointer, over && allowed).activated {
			v.pad = i == 0
			v.scroll.value = 0
			v.scroll.max = controls_actions(v.pad).len - 5
		}
	}
	v.scroll.tick(p, pointer, over)
	if v.pad {
		if v.move.tick(p, pointer, over).changed {
			s.controls_mapping.move_deadzone = v.move.value
			s.controls_dirty = true
		}
		if v.mouse.tick(p, pointer, over).changed {
			s.controls_mapping.mouse_deadzone = v.mouse.value
			s.controls_dirty = true
		}
		if v.speed.tick(p, pointer, over).changed {
			s.controls_mapping.mouse_speed = v.speed.value
			s.controls_dirty = true
		}
		s.sync_control_runtime()
	}
	if s.controls_dirty && !pointer.held && v.was_held { s.save_controls(host.headless) }
	v.was_held = pointer.held
	actions := controls_actions(v.pad)
	for i in 0 .. v.edits.len {
		if v.edits[i].tick(p, pointer, over).activated {
			if action := actions[v.scroll.value + i] {
				s.open_controls_dialog(id, w, action, v.pad, false, mut host)
			}
			return
		}
	}
	if v.reset.tick(p, pointer, over).activated {
		s.open_controls_dialog(id, w, '', v.pad, true, mut host)
	}
}

fn (e Exporter) draw_twm_controls(mut assets GameAssets, w gamescript.TWMWindow, v TwmControlsView, mapping gamescript.InputMapping, caps gamescript.TwmCapabilities, locale gamescript.LanguageManager, theme gamescript.TwmTheme, frame_count i64) ! {
	p := w.content_origin()
	primary := twm_color(theme.primary, 255)
	variant := twm_color(theme.primary_variant, 255)
	e.fill_twm_rect(gamescript.Rect{p.x, p.y + 32, 240, 2}, primary)
	e.fill_twm_rect(gamescript.Rect{p.x + 240, p.y, 2, 202}, primary)
	for i, name in ['gamepad_tab', 'keyboard_tab'] {
		if (i == 0 && !caps.gamepad_controls) || (i == 1 && !caps.keyboard_controls) { continue
		 }
		selected := v.pad == (i == 0)
		icon := if selected { name + '_selected' } else { name }
		e.draw_twm_small_icon_color(mut assets, icon, p + v.tabs[i].area.xy(), if
			v.tabs[i].hovering && !selected {
			variant
		} else {
			primary
		})!
	}
	e.draw_twm_slider(mut assets, v.scroll, p, locale, theme)!
	actions := controls_actions(v.pad)
	paint := FontPaint{
		...twm_font
		color: primary
	}
	for i in 0 .. 5 {
		action := actions[v.scroll.value + i] or { break }
		row := p + gamescript.Vec2{0, 34 + i * 34}
		label := assets.fonts.fit_twm(locale.twm_text(controls_label(action)), .os, 2, 150)
		assets.fonts.draw(e.renderer, label, row.x + 150 -
			assets.fonts.measure_twm_line(label, .os, 2), row.y + 12, paint)
		binding := if v.pad { mapping.gamepad[action] } else { mapping.keyboard[action] }
		glyph := if v.pad {
			'glyphs/' + gamescript.control_pad_glyph(binding)
		} else {
			'glyphs/keys/' + gamescript.control_key_glyph(binding)
		}
		if tex := assets.load(glyph) {
			// GraphicsManager.TextBlitWithGlyphs: OS font scaling cancels out
			// for glyph positions.
			dst := SdlRect{row.x + 154, row.y, tex.w, tex.w}
			draw_twm_icon_slice(e.renderer, tex, input_glyph_source(tex, frame_count), dst, primary)
		} else {
			assets.fonts.draw_centered(e.renderer, binding, row.x + 169, row.y + 12, paint)
		}
		e.draw_twm_small_icon_color(mut assets, 'edit', p + v.edits[i].area.xy(), if v.edits[i].hovering {
			variant
		} else {
			primary
		})!
		if i != 4 { e.fill_twm_rect(gamescript.Rect{row.x + 2, row.y + 32, 218, 2}, variant) }
	}
	if v.pad {
		for slider in [v.move, v.mouse, v.speed] {
			e.draw_twm_slider(mut assets, slider, p, locale, theme)!
		}
	}
	e.draw_twm_setting_button(mut assets, v.reset.area.translated(p),
		locale.twm_text('controls_app_default_controls_button_label'), false, theme)!
}
