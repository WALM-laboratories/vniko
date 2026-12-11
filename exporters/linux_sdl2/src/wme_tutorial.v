module main

import core.gamescript
import math

struct TwmGuideBackup {
	files gamescript.FilesystemSaveData
	icons gamescript.IconGrid
}

struct TwmTutorial {
mut:
	hint          gamescript.HintBox
	pages         []string
	next          ?gamescript.TutorialStep
	pointer       gamescript.Vec2
	start_pointer gamescript.Vec2
	start_window  gamescript.Vec2
	flash         gamescript.FlashManager
	backup        ?TwmGuideBackup
	guide         gamescript.LaunchableWindowType
	fade          int
	returning     bool
	after_fade    gamescript.TutorialStep
}

fn (t TwmTutorial) fade_alpha() u8 {
	return u8(math.min(90, math.abs(t.fade)) * 255 / 90)
}

fn (mut s GameSession) finish_headless_desktop() ! {
	if s.windows.tutorial != .complete {
		s.world.filesystem.create_documents_folder()
		s.world.filesystem.create_oneshot_file()!
		s.complete_twm_tutorial()!
		s.refresh_desktop()!
	}
}

fn (mut s GameSession) complete_twm_tutorial() ! {
	s.world.filesystem.create_tutorial_complete_files(s.unlocks.wallpapers, s.unlocks.themes)!
	s.windows.tutorial = .complete
	s.layout.tutorial_completed = true
	s.tutorial.hint = gamescript.HintBox{}
	s.desktop_changed = true
}

fn (mut s GameSession) start_twm_guide(program gamescript.LaunchableWindowType, host WmeBootHost) ! {
	s.save_desktop(host.headless)!
	s.tutorial.backup = TwmGuideBackup{
		files: s.world.filesystem.get_save_data()
		icons: gamescript.IconGrid{
			...s.icons
			entries: s.icons.entries.clone()
		}
	}
	s.tutorial.guide = program
	s.tutorial.fade = 1
	s.windows.tutorial = .wait
}

fn (mut s GameSession) tick_twm_guide_fade(host WmeBootHost) ! {
	s.tutorial.fade++
	if s.tutorial.fade == 0 {
		s.begin_twm_step(s.tutorial.after_fade, host)
	}
	if s.tutorial.fade != 90 {
		return
	}
	s.tutorial.fade = -90
	s.windows.windows.clear()
	s.taskbar.entries.clear()
	s.desktop_views.clear()
	s.dragged_file = none
	s.tutorial.hint = gamescript.HintBox{}
	if s.tutorial.returning {
		backup := s.tutorial.backup or { return error('TWM guide has no desktop to restore') }
		s.world.filesystem.load_save_data(backup.files)!
		s.icons = backup.icons
		s.icons.finish_drag()
		s.tutorial.backup = none
		s.tutorial.returning = false
		s.desktop_changed = false
		s.tutorial.after_fade = .complete
		return
	}
	s.world.filesystem.create_default_files()
	s.icons.refresh(s.desktop_icon_size(), mut s.world.filesystem)!
	match s.tutorial.guide {
		.tutorial_delete_file {
			s.world.filesystem.create_delete_tutorial_files()!
			s.open_twm_folder(gamescript.folder_mydocuments)!
			s.tutorial.after_fade = .delete_click_file
		}
		.tutorial_move_file {
			s.world.filesystem.create_move_tutorial_files()!
			right := s.open_twm_folder(gamescript.folder_movefile_folder2)!
			left := s.open_twm_folder(gamescript.folder_movefile_folder1)!
			middle := (s.windows.screen.y - browser_size.y) / 2
			s.windows.windows[s.windows.index(right)].window.position = gamescript.Vec2{
				s.windows.screen.x - browser_size.x - 10, middle - 50}
			s.windows.windows[s.windows.index(left)].window.position = gamescript.Vec2{10, middle}
			s.tutorial.after_fade = .movefile_drag_file
		}
		else {
			s.tutorial.after_fade = .begin
		}
	}
}

fn (mut s GameSession) twm_hint(text string, host WmeBootHost) {
	fonts := host.assets.fonts
	// Mouse bindings stay as original glyphs, including in localized guides.
	value := text.replace('@MOVEMOUSE', '\ue000').replace('@CLICK', '\ue001')
	lines := fonts.wrap_twm(value, .os, 2, 400)
	width := fonts.measure_twm_line(lines[0], .os, 2)
	s.tutorial.hint = gamescript.new_hint_box(s.windows.screen.div(2), lines, width)
}

fn (mut s GameSession) begin_twm_step(step gamescript.TutorialStep, host WmeBootHost) {
	s.windows.tutorial = step
	key := match step {
		.preamble {
			if s.tutorial.backup != none { 'tutorial_redo_preamble' } else { 'tutorial_preamble' }
		}
		.wrap_up {
			if s.tutorial.backup != none { 'tutorial_redo_wrap_up' } else { 'tutorial_wrap_up' }
		}
		.launch_application {
			'tutorial_launch_application'
		}
		.delete_click_delete {
			'tutorial_delete_click_delete_button'
		}
		.delete_confirm_deletion {
			'tutorial_delete_confirm_delete'
		}
		.begin, .wait, .complete, .wait_for_hintbox_fadeout {
			return
		}
		else {
			'tutorial_${step}'
		}
	}

	s.tutorial.pages = host.locale.twm_text(key).split('\n')
	s.next_twm_hint(host)
}

fn (mut s GameSession) next_twm_hint(host WmeBootHost) {
	s.twm_hint(s.tutorial.pages[0], host)
	s.tutorial.pages.delete(0)
}

fn (mut s GameSession) advance_twm_step(next gamescript.TutorialStep) {
	s.tutorial.next = next
	s.tutorial.hint.fade_out = true
	s.windows.tutorial = .wait_for_hintbox_fadeout
}

fn (mut s GameSession) tick_twm_tutorial(pointer gamescript.PointerInput, mut host WmeBootHost) ! {
	if pointer.position.x >= 0 && pointer.position.y >= 0 {
		s.tutorial.pointer = pointer.position
	}
	s.tutorial.flash.update()
	if s.tutorial.fade != 0 {
		s.tick_twm_guide_fade(host)!
		return
	}
	step := s.windows.tutorial
	if step == .complete {
		return
	}
	if step == .begin {
		s.begin_twm_step(.preamble, host)
	}
	if next := s.tutorial.next {
		s.tutorial.hint.tick(s.tutorial_target(), s.windows.screen)
		if s.tutorial.hint.alpha == 0 {
			s.tutorial.next = none
			if s.tutorial.pages.len > 0 && next in [.preamble, .wrap_up, .oneshot_appears] {
				s.windows.tutorial = next
				s.next_twm_hint(host)
				return
			}
			match next {
				.move_cursor {
					s.tutorial.start_pointer = s.tutorial.pointer
				}
				.drag_file {
					s.world.filesystem.create_documents_folder()
				}
				.oneshot_appears {
					s.tutorial.flash.start_flash(gamescript.GameColor{0, 255, 255, 64}, 20)
					host.play_sfx('pc_granted', 80, 150)!
					s.world.filesystem.create_oneshot_file()!
				}
				.complete {
					if s.tutorial.backup != none {
						s.tutorial.returning = true
						s.tutorial.fade = 1
						s.windows.tutorial = .wait
					} else {
						s.complete_twm_tutorial()!
					}
					return
				}
				else {}
			}

			s.begin_twm_step(next, host)
		}
		return
	}
	ready := s.tutorial.hint.fade_in_complete()
	pressed := ready && (s.logical.is_pressed(.ok) || s.logical.is_pressed(.cancel)
		|| pointer.clicked)
	front := s.windows.windows[0] or { gamescript.ManagedWindow{} }
	match step {
		.preamble, .wrap_up, .oneshot_appears, .delete_congratulations, .movefile_congratulations {
			if pressed {
				next := if s.tutorial.pages.len > 0 {
					step
				} else {
					match step {
						.preamble {
							gamescript.TutorialStep.move_cursor
						}
						.wrap_up {
							if s.tutorial.backup == none {
								gamescript.TutorialStep.oneshot_appears
							} else {
								gamescript.TutorialStep.complete
							}
						}
						else {
							gamescript.TutorialStep.complete
						}
					}
				}
				s.advance_twm_step(next)
			}
		}
		.move_cursor {
			delta := s.tutorial.pointer - s.tutorial.start_pointer
			if math.abs(delta.x) > 80 || math.abs(delta.y) > 80 {
				s.advance_twm_step(.drag_file)
			}
		}
		.drag_file {
			if s.dragged_file != none { s.advance_twm_step(.launch_application) }
		}
		.launch_application {
			if front.id > 0 {
				s.tutorial.start_window = front.window.position
				s.advance_twm_step(.move_window)
			}
		}
		.move_window {
			delta := front.window.position - s.tutorial.start_window
			if math.abs(delta.x) > 80 || math.abs(delta.y) > 80 {
				s.advance_twm_step(.minimize_window)
			}
		}
		.minimize_window {
			if front.window.minimized { s.advance_twm_step(.unminimize_window) }
		}
		.unminimize_window {
			if !front.window.minimized { s.advance_twm_step(.close_window) }
		}
		.close_window {
			if front.id == 0 { s.advance_twm_step(.wrap_up) }
		}
		.delete_click_file, .delete_click_delete {
			view := s.desktop_views[front.id] or { TwmWindowView{} }
			chosen := twm_selected_file(view.grid) or { gamescript.TWMFileNode{} }
			if step == .delete_click_file && chosen.program == .dummy_file_for_tutorials {
				s.advance_twm_step(.delete_click_delete)
			} else if step == .delete_click_delete {
				if chosen.program != .dummy_file_for_tutorials {
					s.advance_twm_step(.delete_click_file)
				} else if s.delete_window != 0 {
					s.advance_twm_step(.delete_confirm_deletion)
				}
			}
		}
		.delete_confirm_deletion {
			if s.delete_window == 0 {
				path := gamescript.folder_mydocuments + gamescript.tutorial_dummy_file_name
				s.advance_twm_step(if s.world.filesystem.file_exists(path) {
					.delete_click_file
				} else {
					.delete_congratulations
				})
			}
		}
		.movefile_drag_file {
			if s.dragged_file != none { s.advance_twm_step(.movefile_drop_file) }
		}
		.movefile_drop_file {
			if s.world.filesystem.file_exists(gamescript.folder_movefile_folder2 +
				gamescript.tutorial_dummy_file_name)
			{
				s.advance_twm_step(.movefile_congratulations)
			} else if s.dragged_file == none {
				s.advance_twm_step(.movefile_drag_file)
			}
		}
		else {}
	}

	s.tutorial.hint.tick(s.tutorial_target(), s.windows.screen)
}

fn (s GameSession) tutorial_target() gamescript.Vec2 {
	switch_step := s.windows.tutorial
	if switch_step in [.drag_file, .launch_application] {
		for entry in s.icons.entries {
			if entry.icon.file.name == 'docs_foldername' {
				return s.icons.cell_position(entry.cell) + gamescript.Vec2{42, 22}
			}
		}
	}
	front := s.windows.windows[0] or { gamescript.ManagedWindow{} }
	return match switch_step {
		.move_window {
			front.window.position + gamescript.Vec2{180, 0}
		}
		.minimize_window {
			twm_window_button(front.window, 1).xy()
		}
		.close_window {
			twm_window_button(front.window, 0).xy()
		}
		.unminimize_window {
			gamescript.Vec2{0, s.windows.screen.y}
		}
		.delete_click_delete {
			twm_browser_toolbar(front.window, true).xy()
		}
		.delete_confirm_deletion {
			if s.desktop_modal.kind == .yes_no {
				twm_modal_button(s.desktop_modal, 0).xy() + gamescript.Vec2{28, 8}
			} else {
				s.windows.screen.div(2)
			}
		}
		.delete_click_file, .movefile_drag_file {
			front.window.content_origin() + gamescript.Vec2{46, 48}
		}
		.movefile_drop_file, .movefile_congratulations {
			mut target := s.windows.screen.div(2)
			for w in s.windows.windows {
				if w.content_key == gamescript.folder_movefile_folder2 {
					target = w.window.content_origin() + w.window.content_size.div(2)
				}
			}
			target
		}
		else {
			s.tutorial.pointer
		}
	}
}

fn (fonts GameFonts) measure_twm_line(text string, role FontRole, scale int) int {
	plain := text.replace('\ue000', '').replace('\ue001', '')
	glyphs := text.count('\ue000') + text.count('\ue001')
	width := fonts.measure(plain, role, scale)
	return if role == .os { fonts.os_logical_width(plain) + glyphs * 16 } else { width }
}

fn (e Exporter) draw_twm_hint(mut assets GameAssets, hint gamescript.HintBox, theme gamescript.TwmTheme, screen gamescript.Vec2, mapping gamescript.InputMapping, pad bool) ! {
	if hint.alpha == 0 || hint.lines.len == 0 {
		return
	}
	mut area := hint.bounds()
	area.y = math.max(8, math.min(area.y, screen.y - area.h - 8))
	e.fill_twm_rect(area, twm_color(theme.primary, hint.alpha))
	e.fill_twm_rect(area.shrink(2), twm_color(theme.background, hint.alpha))
	paint := FontPaint{
		...twm_font
		color: twm_color(theme.primary, hint.alpha)
	}
	for i, line in hint.lines {
		mut x := area.x + 6
		y := area.y + 12 + i * 32
		mut text := ''
		for r in line.runes() {
			if r !in [`\ue000`, `\ue001`] {
				text += r.str()
				continue
			}
			assets.fonts.draw(e.renderer, text, x, y, paint)
			x += assets.fonts.measure_twm_line(text, .os, 2)
			text = ''
			key := if r == `\ue000` { 'mouse_move' } else { 'mouse_leftclick' }
			path := if pad { 'glyphs/' +
					gamescript.control_pad_glyph(mapping.gamepad[if r == `\ue000` { 'move_mouse' } else { 'mouse_button' }])
			 } else { 'glyphs/keys/' + key
			 }
			tex := assets.load(path)!
			frames := math.max(1, tex.h / tex.w)
			src := SdlRect{0, (hint.drift_timer / 20 % frames) * tex.w, tex.w, tex.w}
			dst := SdlRect{x, y - 2, 16, 16}
			draw_game_texture(e.renderer, tex, src, dst, hint.alpha, C.SDL_BLENDMODE_BLEND, 255)
			x += 16
		}
		assets.fonts.draw(e.renderer, text, x, y, paint)
	}
}
