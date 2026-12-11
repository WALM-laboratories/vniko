module main

import core
import core.gamescript
import math
import os
import time

fn C.SDL_ShowCursor(toggle int) int

const browser_toolbar = 22
const browser_size = gamescript.Vec2{360, 200}
const twm_clock_width = 60
const twm_font = FontPaint{
	role:    .os
	scale:   2
	density: 2
}

fn modal_cursor_state(m gamescript.ModalWindow, point gamescript.Vec2) gamescript.CursorState {
	if m.window.held { return .holding }
	for i, _ in m.button_positions() {
		if twm_modal_button(m, i).is_vec2_in_rect(point) { return .clickable }
	}
	w := m.window
	if (gamescript.Rect{w.position.x + 2, w.position.y + 2, w.content_size.x, 20}).is_vec2_in_rect(point) {
		return .grabbable
	}
	return .normal
}

fn slider_cursor_state(slider gamescript.SliderControl, point gamescript.Vec2) gamescript.CursorState {
	if !slider.active { return .normal }
	if slider.grabbed { return .holding }
	k := slider.knob()
	if (gamescript.Rect{k.x, k.y, 16, 16}).is_vec2_in_rect(point) { return .grabbable }
	if slider.use_buttons
		&& (slider.left.area.is_vec2_in_rect(point) || slider.right.area.is_vec2_in_rect(point)) {
		return .clickable
	}
	return .normal
}

fn (s GameSession) twm_cursor_state(point gamescript.Vec2, fonts GameFonts, locale gamescript.LanguageManager) gamescript.CursorState {
	if s.controls_dialog.owner != 0 { return modal_cursor_state(s.controls_dialog.modal, point) }
	if s.delete_window != 0 { return modal_cursor_state(s.desktop_modal, point) }
	if s.twm_picker.kind == .language_confirm {
		return modal_cursor_state(s.twm_picker.confirmation, point)
	}
	if s.twm_picker.kind == .resolution {
		m := s.twm_picker.resolution
		for p in m.button_positions() {
			if twm_picker_button(m.modal.window, p).is_vec2_in_rect(point) { return .clickable }
		}
		p := point - m.modal.window.content_origin()
		state := slider_cursor_state(m.slider, p)
		if state != .normal { return state }
		if (gamescript.Rect{4, m.modal.lines.len * 12 + 8, 132, 95}).is_vec2_in_rect(p) {
			return .clickable
		}
		return modal_cursor_state(m.modal, point)
	}
	if s.twm_picker.kind == .language {
		m := s.twm_picker.language
		for p in m.button_positions() {
			if twm_picker_button(m.modal.window, p).is_vec2_in_rect(point) { return .clickable }
		}
		if twm_arrow_hit(m.chooser.area.translated(m.modal.window.content_origin()), point) {
			return .clickable
		}
		return modal_cursor_state(m.modal, point)
	}
	if s.oneshot.window.maximized {
		if s.collectible_cursor_hover() { return .clickable }
		return if oneshot_maximize_button(s.windows.screen).is_vec2_in_rect(point) {
			.clickable
		} else {
			.normal
		}
	}
	if s.dragged_file != none { return .move }
	if s.windows.windows.any(it.window.held) { return .holding }
	if s.taskbar.area.is_vec2_in_rect(point) {
		if s.taskbar.buttons(s.windows).any(!it.closed && it.area.is_vec2_in_rect(point))|| (gamescript.Rect{s.windows.screen.x - 22, s.taskbar.area.y, 22, s.taskbar.area.h}).is_vec2_in_rect(point) {
			return .clickable
		}
		return .normal
	}
	for managed in s.windows.display_order() {
		w := managed.window
		if w.minimized { continue
		 }
		if managed.id == s.oneshot_id && s.dialog.kind == 'modal'
			&& s.dialog.modal.window.bounds().is_vec2_in_rect(point) {
			return modal_cursor_state(s.dialog.modal, point)
		}
		if !w.bounds().is_vec2_in_rect(point) { continue
		 }
		for i, _ in w.buttons {
			if twm_window_button(w, i).is_vec2_in_rect(point) { return .clickable }
		}
		if (gamescript.Rect{w.position.x + 2, w.position.y + 2, w.content_size.x, 20}).is_vec2_in_rect(point) {
			return .grabbable
		}
		if managed.id == s.oneshot_id && s.collectible_cursor_hover() {
			return .clickable
		}
		if view := s.desktop_views[managed.id] {
			if picture := view.story_picture {
				if picture.held { return .holding }
				if picture.hit(w, point) { return .grabbable }
				if w.show_background { return .normal }
				continue
			}
			p := point - w.content_origin()
			if view.grid.browser {
				if view.grid.hit(p - gamescript.Vec2{0, browser_toolbar}) != none
					|| (view.browser.path != '/'
					&& twm_browser_toolbar(w, false).is_vec2_in_rect(point))
					|| (view.grid.selected != ''
					&& twm_browser_toolbar(w, true).is_vec2_in_rect(point)) {
					return .clickable
				}
				if twm_breadcrumbs(view.browser.path, w.content_origin(), locale, fonts).any(it.area.is_vec2_in_rect(point)) {
					return .clickable
				}
				mut slider := view.browser_slider
				slider.active = view.grid.rows > view.grid.visible_rows
				slider.max = math.max(0, view.grid.rows - view.grid.visible_rows)
				slider.value = view.grid.row_start
				return slider_cursor_state(slider, p)
			}
			if w.icon == 'controls' {
				v := view.controls
				if v.reset.area.is_vec2_in_rect(p)
					|| v.edits.any(it.area.is_vec2_in_rect(p))
					|| v.tabs.any(it.clickable && it.area.is_vec2_in_rect(p)) {
					return .clickable
				}
				for slider in [v.scroll, v.move, v.mouse, v.speed] {
					if slider.label != '' && !v.pad { continue
					 }
					state := slider_cursor_state(slider, p)
					if state != .normal { return state }
				}
			}
			if w.icon == 'customize' {
				caps := s.twm_caps
				for i, slider in [view.settings.brightness, view.settings.music, view.settings.sound] {
					if ![caps.brightness, caps.music, caps.sound][i] { continue
					 }
					state := slider_cursor_state(slider, p)
					if state != .normal { return state }
				}
				origin := w.content_origin()
				if (caps.vsync && twm_arrow_hit(twm_setting_area(origin, 0, 24), point))
					|| twm_arrow_hit(twm_setting_area(origin, 0, 64), point)
					|| (caps.resolution && twm_setting_area(origin, 0, 104).is_vec2_in_rect(point))
					|| (caps.scaling && twm_arrow_hit(twm_setting_area(origin, 0, 144), point))
					|| (caps.fullscreen && twm_arrow_hit(twm_setting_area(origin, 1, 144), point))
					|| twm_setting_area(origin, 0, 168).is_vec2_in_rect(point)
					|| (caps.language && twm_setting_area(origin, 1, 168).is_vec2_in_rect(point)) {
					return .clickable
				}
			}
			if doc := view.document { return slider_cursor_state(doc.slider, p) }
			if c := view.contacts {
				if twm_arrow_hit(gamescript.contacts_chooser_area, p)
					|| gamescript.contacts_face_area.is_vec2_in_rect(p) { return .clickable }
				return slider_cursor_state(c.textbox.slider, p)
			}
			if j := view.jukebox {
				if j.tracks.len == 0 { return .normal }
				for slider in [view.jukebox_controls.speed, view.jukebox_controls.volume] {
					state := slider_cursor_state(slider, p)
					if state != .normal { return state }
				}
				if twm_arrow_hit(gamescript.Rect{6, 122, 308, 16}, p)
					|| (gamescript.Rect{106, 182, 108, 32}).is_vec2_in_rect(p) {
					return .clickable
				}
			}
		}
		return .normal
	}
	return if s.icons.hit(point) != none { .clickable } else { .normal }
}

fn (mut s GameSession) tick_twm_cursor(pointer gamescript.PointerInput, mut host WmeBootHost) ! {
	s.cursor.hidden = pointer.position.x < 0 || pointer.position.y < 0
	s.cursor.position = pointer.position
	s.cursor.set_state(if s.cursor.hidden {
		gamescript.CursorState.normal
	} else {
		s.twm_cursor_state(pointer.position, host.assets.fonts, host.locale)
	})
	cursor_input := gamescript.CursorInput{
		screen_size: s.windows.screen.scale(2)
		pressed:     pointer.clicked
		held:        pointer.held
	}
	for sound in s.cursor.tick(cursor_input) {
		host.play_sfx(sound, 100, 100)!
	}
}

fn (e Exporter) draw_twm_cursor(mut assets GameAssets, s GameSession) ! {
	layers := s.cursor.layers(false)
	if layers.len == 0 {
		return
	}
	tex := assets.load('the_world_machine/cursor')!
	for layer in layers {
		r, p := layer.source, layer.position
		shade := if layer.tint.r == 0 { u8(0) } else { u8(255) }
		draw_game_texture(e.renderer, tex, SdlRect{r.x, r.y, r.w, r.h}, SdlRect{p.x, p.y, r.w, r.h},
			255, C.SDL_BLENDMODE_BLEND, shade)
	}
}

struct TwmWindowView {
mut:
	story_picture ?StoryPictureView
	browser           gamescript.BrowserWindow
	grid              gamescript.IconGrid
	lines             []string
	row               int
	settings          TwmSettingsControls
	controls          TwmControlsView
	document          ?gamescript.DocumentWindow
	document_alphabet []rune
	browser_slider    gamescript.SliderControl
	browser_hover     int = -1
	jukebox           ?gamescript.JukeboxWindow
	jukebox_controls  TwmJukeboxControls
	contacts          ?gamescript.ContactsWindow
	gallery           ?gamescript.GalleryWindow
	gallery_catalog   []gamescript.GalleryInfo
}

fn (s GameSession) desktop_icon_size() gamescript.Vec2 {
	return s.windows.screen - gamescript.Vec2{0, gamescript.taskbar_height}
}

fn (mut s GameSession) resize_desktop(size gamescript.Vec2) ! {
	if s.windows.screen == size {
		return
	}
	s.windows.resize_screen(size)!
	for mut managed in s.windows.windows {
		if managed.program != .gallery { continue }
		mut view := s.desktop_views[managed.id] or { continue }
		if mut gallery := view.gallery {
			gallery.window = managed.window
			if gallery.window.maximized {
				gallery.window.position = gamescript.Vec2{}
				gallery.configure(gallery.image_size, size)!
				gallery.window.title = managed.window.title
				managed.window = gallery.window
			}
			view.gallery = gallery
			s.desktop_views[managed.id] = view
		}
	}
	s.taskbar.resize(size, twm_clock_width, false)
	s.icons.refresh(s.desktop_icon_size(), mut s.world.filesystem)!
	s.tutorial.hint.screen_center = size.div(2)
}

fn (mut s GameSession) refresh_desktop() ! {
	events := s.world.filesystem.take_events()
	if events.any(it.path == '/') {
		s.icons.refresh(s.desktop_icon_size(), mut s.world.filesystem)!
	}
	if events.any(it.kind == .move_documents_to_top_left) {
		for entry in s.icons.entries {
			if entry.icon.file.name == 'docs_foldername' {
				s.icons.reposition(entry.icon.file, gamescript.Vec2{4, 4})
				break
			}
		}
	}
	for id, mut view in s.desktop_views {
		if view.grid.browser && events.any(it.path == view.grid.path) {
			view.grid.refresh(view.grid.bounds, mut s.world.filesystem)!
			view.browser.selected = twm_selected_file(view.grid)
			s.desktop_views[id] = view
		}
	}
}

fn (mut s GameSession) open_twm_folder(path string) !int {
	mut browser := gamescript.BrowserWindow{}
	browser.navigate(s.world.filesystem, path)!
	browser.window.title = if path == '/' { 'desktop_foldername' } else { path.trim_right('/') }
	id := s.windows.add_window(.document, path, browser.window)!
	if id !in s.desktop_views {
		s.desktop_views[id] = TwmWindowView{
			browser:        browser
			grid:           gamescript.new_icon_grid(path,
				browser_size - gamescript.Vec2{0, browser_toolbar}, true, mut s.world.filesystem)!
			browser_slider: new_browser_slider()
		}
		s.taskbar.add_window(id)
	}
	return id
}

fn (mut s GameSession) open_twm_text(key string, title string, icon string, lines []string) ! {
	id := s.windows.add_window(.document, key, gamescript.TWMWindow{
		title:        title
		icon:         icon
		content_size: gamescript.Vec2{450, 232}
		buttons:      [gamescript.TWMWindowButtonType.close, .minimize]
	})!
	s.desktop_views[id] = TwmWindowView{
		lines: lines
	}
	s.taskbar.add_window(id)
}

fn (mut s GameSession) launch_twm_file(action gamescript.IconGridAction, mut host WmeBootHost) !bool {
	node := action.node
	if node.is_folder {
		s.open_twm_folder(action.path)!
		return false
	}
	match node.program {
		.oneshot {
			if s.windows.windows.any(it.program == .jukebox) {
				s.delete_window = -1
				s.delete_confirm = false
				s.delete_message = 'error_launch_oneshot_musicbox_open'
				return false
			}
			return true
		}
		.jukebox {
			s.open_jukebox(mut host)!
		}
		.contacts {
			s.open_contacts(mut host)!
		}
		.gallery {
			s.open_gallery(mut host)!
		}
		.photo { s.open_story_photo(node, mut host)! }
		.journal { s.open_story_journal(mut host)! }
		.author_profile, .niko_profile, .fromniko_wallpaper { s.open_story_gift(node, mut host)! }
		.document {
			name := node.argument[0] or { return false }
			s.open_twm_document(node.name, name, node.argument[1] or { '' }, mut host)!
		}
		.controls {
			id := s.windows.add_window(.document, 'controls', gamescript.TWMWindow{
				title:        node.name
				icon:         'controls'
				content_size: gamescript.Vec2{450, 202}
				buttons:      [.close, .minimize]
			})!
			if id !in s.desktop_views {
				s.desktop_views[id] = TwmWindowView{
					controls: new_twm_controls(s.controls_mapping,
						s.logical.glyph_mode == .gamepad, s.twm_caps)
				}
				s.taskbar.add_window(id)
			}
		}
		.customize {
			id := s.windows.add_window(.document, 'customize', gamescript.TWMWindow{
				title:        node.name
				icon:         'customize'
				content_size: gamescript.Vec2{480, 204}
				buttons:      [.close, .minimize]
			})!
			s.desktop_views[id] = TwmWindowView{
				settings: new_twm_settings_controls(s.layout)
			}
			s.taskbar.add_window(id)
		}
		.timer {
			timer := gamescript.TimerWindow{}
			id := s.windows.add_window(.timer, '', timer.window)!
			s.desktop_views[id] = TwmWindowView{}
			s.taskbar.add_window(id)
		}
		.shutdown {
			s.delete_window = -1
			s.delete_confirm = s.oneshot_id == 0
			s.delete_message = if s.delete_confirm {
				'do_you_really_want_to_shut_down'
			} else {
				'cant_shutdown_while_oneshot_running'
			}
		}
		.tutorial_intro_file, .tutorial_delete_file, .tutorial_move_file {
			if s.oneshot_id == 0 {
				s.start_twm_guide(node.program, host)!
			} else {
				s.delete_window = -1
				s.delete_confirm = false
				s.delete_message = host.locale.twm_text('error_launch_when_oneshot_open').replace('{0}',
					host.locale.twm_text(node.name))
			}
		}
		.wallpaper {
			if s.world.wallpaper_override != none { return false }
			s.layout.current_wallpaper = node.argument[0] or { 'default' }
			s.desktop_changed = true
		}
		.theme {
			s.layout.current_theme = node.argument[0] or { gamescript.default_theme }
			s.desktop_changed = true
		}
		else {
			eprintln('WME: app ${node.program} has no Linux view')
		}
	}

	return false
}

fn twm_window_button(window gamescript.TWMWindow, index int) gamescript.Rect {
	p := window.position + window.button_position(index)
	return gamescript.Rect{p.x, p.y, 16, 16}
}

fn twm_browser_toolbar(window gamescript.TWMWindow, delete bool) gamescript.Rect {
	p := window.content_origin()
	x := if delete { p.x + window.content_size.x - 20 } else { p.x + 4 }
	return gamescript.Rect{x, p.y + 3, 16, 16}
}

fn (mut s GameSession) tick_desktop(input FrameInput, mut host WmeBootHost) !bool {
	s.twm_frame_count++
	if s.restart_ticks > 0 {
		s.restart_ticks++
		return false
	}
	s.tick_twm_theme()
	s.tick_twm_apps(mut host)!
	s.sync_song_unlock(host)
	s.tick_twm_documents()
	s.align_story_journal()
	if !input.pointer.held && !input.pointer.clicked { s.release_story_pictures() }
	s.twm_toasts.update()
	s.icons.tick_icons(s.windows.tutorial, s.desktop.in_solstice, mut s.rng)
	refresh_icon_labels(mut s.icons, host.locale, host.assets.fonts)
	for id, mut view in s.desktop_views {
		if view.grid.browser {
			view.grid.tick_icons(s.windows.tutorial, s.desktop.in_solstice, mut s.rng)
			refresh_icon_labels(mut view.grid, host.locale, host.assets.fonts)
			s.desktop_views[id] = view
		}
	}
	if s.controls_dialog.owner != 0 {
		s.tick_controls_dialog(input, mut host)
		return false
	}
	if s.twm_hide_ui {
		if input.pointer.clicked || input.confirm || input.cancel || input.inventory || input.run {
			s.twm_hide_ui = false
		}
		return false
	}
	if s.twm_picker.kind != .none {
		s.tick_twm_picker(input, mut host)!
		return false
	}
	if s.shutdown_ticks > 0 {
		s.shutdown_ticks++
		return false
	}
	if s.tutorial.fade != 0 {
		s.tick_twm_tutorial(input.pointer, mut host)!
		return false
	}
	if s.delete_window != 0 {
		s.prepare_twm_modal(mut host)!
		s.tick_twm_delete(input.pointer, host.headless)!
		s.tick_twm_tutorial(input.pointer, mut host)!
		return false
	}
	pointer := input.pointer
	if s.dialog.kind == 'modal' && s.oneshot_id != 0 && s.windows.keyboard_focused_id() == s.oneshot_id {
		if s.dialog.modal.window.bounds().is_vec2_in_rect(pointer.position)
			|| s.dialog.modal.pressed_button >= 0 || s.dialog.modal.window.held {
			response := s.dialog.modal.pointer_response(pointer)
			if response != .none_value { s.dialog.modal.respond(response, false) }
			return false
		}
	}
	if s.oneshot_id != 0 && s.oneshot.window.maximized {
		if s.logical.is_pressed(.fullscreen) || (pointer.clicked
			&& oneshot_maximize_button(s.windows.screen).is_vec2_in_rect(pointer.position)) {
			s.toggle_oneshot_maximize()
		}
		return false
	}
	if gallery_id := s.maximized_gallery_id() {
		index := s.windows.index(gallery_id)
		s.tick_twm_window(gallery_id, s.windows.windows[index].window, input, mut host)!
		return false
	}
	mut action := gamescript.IconGridAction{}
	mut consumed := pointer.position.y >= s.taskbar.area.y
	if s.dragged_file == none {
		s.taskbar.tick(mut s.windows, pointer.position, pointer.clicked, false)
	}
	// Work from a snapshot; a click can reorder the live list.
	for managed in s.windows.display_order() {
		w := managed.window
		mut button := ?gamescript.TWMWindowButtonType(none)
		if !w.minimized && !consumed && pointer.clicked && s.dragged_file == none {
			for i, kind in w.buttons {
				if twm_window_button(w, i).is_vec2_in_rect(pointer.position)
					&& (kind != .close || s.windows.tutorial in [.close_window, .complete]) {
					button = kind
					break
				}
			}
		}
		if kind := button {
			if managed.id == s.oneshot_id && kind in [.close, .maximize] {
				if kind == .close {
					s.game_close_requested = true
				} else {
					s.toggle_oneshot_maximize()
				}
				consumed = true
				continue
			}
			if managed.program == .gallery && kind == .maximize {
				s.toggle_gallery(managed.id)!
				break
			}
		}
		result := s.windows.update_window(managed.id, gamescript.WindowInput{
			mouse:             pointer.position
			clicked:           pointer.clicked
			held:              pointer.held
			consumed:          (consumed && !w.held) || s.dragged_file != none
			tutorial_complete: s.windows.tutorial == .complete
			allow_drag:        s.windows.tutorial in [.move_window, .complete]
			button:            button
		})
		if w.held {
			j := s.windows.index(managed.id)
			pos := s.windows.windows[j].window.position
			s.windows.windows[j].window.position = gamescript.Vec2{math.max(48 - w.content_size.x, math.min(pos.x,
				s.windows.screen.x - 48)), math.max(0, math.min(pos.y, s.taskbar.area.y - 24))}
		}
		if !consumed && !w.minimized && action.kind == .none && s.dragged_file == none
			&& managed.id in s.desktop_views && !w.held && button == none {
			action = s.tick_twm_window(managed.id, w, input, mut host)!
		}
		if !consumed && !w.minimized && !w.held && button == none && s.dragged_file == none {
			consumed = s.tick_story_picture(managed.id, pointer) || consumed
		}
		consumed = consumed || result.consumed
	}
	s.windows.flush_removals()
	if j := s.oneshot_window_index() {
		s.oneshot.window = s.windows.windows[j].window
		if s.windows.keyboard_focused_id() == s.oneshot_id && s.logical.is_pressed(.fullscreen) {
			s.toggle_oneshot_maximize()
		}
	}
	for id in s.desktop_views.keys() {
		if s.windows.index(id) < 0 {
			if s.controls_dirty { s.save_controls(host.headless) }
			if view := s.desktop_views[id] {
				if view.jukebox != none { host.play_song('', 100, 100)! }
			}
			s.desktop_views.delete(id)
			s.taskbar.remove_window(id)
		}
	}
	if s.dragged_file == none && action.kind == .none {
		action = s.icons.tick(gamescript.Vec2{}, pointer, consumed, s.windows.tutorial, s.windows.tutorial in [
			.launch_application,
			.complete,
		])
	}
	match action.kind {
		.begin_drag {
			s.dragged_file = action.node
		}
		.launch, .open_folder {
			launch_game := s.launch_twm_file(action, mut host) or {
				eprintln('WME: ${err}')
				s.delete_window = -1
				s.delete_confirm = false
				s.delete_message = err.msg()
				false
			}
			if launch_game {
				if s.oneshot_id == 0 {
					return true
				}
				if j := s.oneshot_window_index() {
					if s.windows.windows[j].window.minimized {
						s.windows.toggle_minimize(s.oneshot_id)
					}
					s.windows.bring_to_front(s.oneshot_id)
				}
			}
		}
		else {}
	}

	if dragged := s.dragged_file {
		if !pointer.held {
			s.drop_twm_file(dragged, pointer.position)
		}
	}
	s.tick_twm_tutorial(pointer, mut host)!
	if s.delete_window != 0 {
		s.prepare_twm_modal(mut host)!
	}
	s.refresh_desktop()!
	if s.desktop_changed && s.windows.tutorial == .complete && !input.pointer.held {
		s.save_desktop(host.headless) or {
			eprintln('TWM settings save: ${err}')
			return false
		}
		s.desktop_changed = false
	}
	return false
}

// BrowserWindow.NavigateTo replaces the grid in the existing window.
fn (mut s GameSession) navigate_twm_folder(id int, mut view TwmWindowView, path string) ! {
	j := s.windows.index(id)
	if j < 0 { return error('browser window not found') }
	view.browser.navigate(s.world.filesystem, path)!
	view.grid = gamescript.new_icon_grid(path, view.grid.bounds, true, mut s.world.filesystem)!
	view.browser_slider = new_browser_slider()
	view.browser_hover = -1
	s.windows.windows[j].content_key = path
	s.windows.windows[j].window.title = if path == '/' { 'desktop_foldername' } else { path.trim_right('/') }
}

fn (mut s GameSession) tick_twm_window(id int, w gamescript.TWMWindow, input FrameInput, mut host WmeBootHost) !gamescript.IconGridAction {
	mut view := s.desktop_views[id] or { return gamescript.IconGridAction{} }
	pointer := input.pointer
	over := w.bounds().is_vec2_in_rect(pointer.position)
	mut action := gamescript.IconGridAction{}
	if view.grid.browser {
		view.browser_slider.max = math.max(0, view.grid.rows - view.grid.visible_rows)
		view.browser_slider.active = view.browser_slider.max > 0
		view.browser_slider.value = view.grid.row_start
		view.browser_slider.tick(w.content_origin(), gamescript.PointerInput{
			...pointer
			scroll: input.wheel * 120
		}, over)
		view.grid.row_start = view.browser_slider.value
		view.browser_hover = -1
		crumbs := twm_breadcrumbs(view.browser.path, w.content_origin(), host.locale,
			host.assets.fonts)
		for i, crumb in crumbs {
			if over && crumb.area.is_vec2_in_rect(pointer.position) {
				view.browser_hover = i
				if pointer.clicked && s.windows.tutorial == .complete
					&& crumb.path != view.browser.path {
					s.navigate_twm_folder(id, mut view, crumb.path)!
					s.desktop_views[id] = view
					return action
				}
			}
		}
		offset := w.content_origin() + gamescript.Vec2{0, browser_toolbar}
		action = view.grid.tick(offset, pointer, !over, s.windows.tutorial,
			s.windows.tutorial == .complete)
		if action.kind == .open_folder {
			s.navigate_twm_folder(id, mut view, action.path)!
			s.desktop_views[id] = view
			return gamescript.IconGridAction{}
		}
		if pointer.clicked && over {
			if twm_browser_toolbar(w, false).is_vec2_in_rect(pointer.position)
				&& s.windows.tutorial == .complete {
				parent := gamescript.twm_parent_path(view.grid.path)
				if parent != '' {
					s.navigate_twm_folder(id, mut view, parent)!
				}
			} else if twm_browser_toolbar(w, true).is_vec2_in_rect(pointer.position)
				&& s.windows.tutorial in [.delete_click_delete, .complete] {
				view.browser.selected = twm_selected_file(view.grid)
				request := view.browser.delete_request()
				s.delete_window = id
				s.delete_confirm = request.kind == 'modal_confirm'
				s.delete_message = request.args[0]
			}
		}
	} else if mut j := view.jukebox {
		s.tick_jukebox_controls(mut j, mut view.jukebox_controls, w, pointer, over)
		view.jukebox = j
	} else if mut c := view.contacts {
		p := w.content_origin()
		if over && pointer.clicked && c.profiles.len > 0 {
			area := gamescript.Rect{p.x + 4, p.y + 6, 416, 16}
			if twm_arrow_hit(area, pointer.position) {
				index := (c.index + c.profiles.len + if pointer.position.x < area.x + 16 {
					-1
				} else {
					1
				}) % c.profiles.len
				if c.select(index) { refresh_contact_text(mut c, host.locale, host.assets.fonts) }
			} else if (gamescript.Rect{p.x + 6, p.y + 222, 48, 48}).is_vec2_in_rect(pointer.position) {
				c.next_face()
			}
		}
		c.textbox.tick(p, gamescript.PointerInput{ ...pointer, scroll: input.wheel * 120 }, over)
		view.contacts = c
	} else if mut gallery := view.gallery {
		gallery.window = w
		p := if w.maximized { gamescript.Vec2{} } else { w.content_origin() }
		if w.maximized && pointer.clicked && gallery.exit_fullscreen_area().is_vec2_in_rect(pointer.position) {
			s.toggle_gallery(id)!
			return action
		}
		area := gallery.chooser_area().translated(p)
		if (over || w.maximized) && pointer.clicked && gallery.images.len > 0
			&& twm_arrow_hit(area, pointer.position) {
			delta := if pointer.position.x < area.x + 16 { -1 } else { 1 }
			if gallery.select((gallery.index + gallery.images.len + delta) % gallery.images.len) {
				configure_gallery(mut gallery, s.windows.screen, mut host)!
				s.windows.windows[s.windows.index(id)].window = gallery.window
			}
		}
		gallery.horizontal.tick(p, pointer, over || w.maximized)
		gallery.vertical.tick(p, gamescript.PointerInput{...pointer, scroll: input.wheel * 120},
			over || w.maximized)
		view.gallery = gallery
	} else if w.icon == 'controls' {
		s.tick_twm_controls(id, w, mut view.controls, input, over, mut host)!
	} else if w.icon == 'customize' {
		s.tick_twm_settings(w, mut view.settings, pointer, over, mut host)!
	} else if w.icon == 'doc' {
		wheel_pointer := gamescript.PointerInput{
			...pointer
			scroll: input.wheel * 120
		}
		if mut doc := view.document {
			doc.slider.tick(w.content_origin(), wheel_pointer, over)
			view.document = doc
		}
	} else if over {
		view.row = math.max(0, math.min(view.row - input.wheel, view.lines.len - 12))
	}
	s.desktop_views[id] = view
	return action
}

fn (mut s GameSession) drop_twm_file(node gamescript.TWMFileNode, position gamescript.Vec2) {
	mut handled := false
	for managed in s.windows.windows {
		if managed.window.minimized || !managed.window.bounds().is_vec2_in_rect(position) {
			continue
		}
		if mut view := s.desktop_views[managed.id] {
			if view.grid.browser
				&& s.windows.tutorial in [.complete, .movefile_drag_file, .movefile_drop_file, .wait_for_hintbox_fadeout] {
				p := position - managed.window.content_origin() -
					gamescript.Vec2{0, browser_toolbar}
				if p.x >= 0 && p.y >= 0 && p.x < view.grid.bounds.x && p.y < view.grid.bounds.y {
					s.desktop_changed =
						view.grid.drop(mut s.world.filesystem, node, p, s.windows.tutorial).moved
						|| s.desktop_changed
				}
			}
		}
		handled = true
		break
	}
	if !handled && position.y < s.taskbar.area.y {
		if s.windows.tutorial == .complete {
			s.desktop_changed =
				s.icons.drop(mut s.world.filesystem, node, position, s.windows.tutorial).moved
				|| s.desktop_changed
		}
		s.desktop_changed = s.icons.reposition(node, position) || s.desktop_changed
	}
	s.icons.finish_drag()
	for id, mut view in s.desktop_views {
		view.grid.finish_drag()
		s.desktop_views[id] = view
	}
	s.dragged_file = none
}

fn (mut s GameSession) prepare_twm_modal(mut host WmeBootHost) ! {
	if s.desktop_modal.lines.len == 0 {
		mut message := host.locale.twm_text(s.delete_message).replace('\\n', '\n')
		if view := s.desktop_views[s.delete_window] {
			if node := view.browser.selected {
				message = message.replace('{0}', host.locale.twm_text(node.name))
			}
		}
		kind := if s.delete_confirm { gamescript.ModalType.yes_no } else { .error_message }
		lines := host.assets.fonts.wrap_twm(message, .os, 2, 152)
		s.desktop_modal = gamescript.new_modal_window(kind, lines, false)
		sound := s.modal_noise.next_noise(time.now().unix())
		host.play_sfx(sound, 50, 100)!
		size := s.desktop_modal.window.content_size
		i := s.windows.index(s.delete_window)
		s.desktop_modal.window.position = if i >= 0 {
			mut parent := s.windows.windows[i].window
			parent.attach_modal(size, s.windows.screen)
		} else {
			s.windows.screen.div(2) - size.div(2) - gamescript.Vec2{2, 0}
		}
	}
}

fn twm_modal_button(modal gamescript.ModalWindow, index int) gamescript.Rect {
	position := modal.window.content_origin() + modal.button_positions()[index]
	return gamescript.Rect{position.x, position.y, 56, 16}
}

fn twm_selected_file(grid gamescript.IconGrid) ?gamescript.TWMFileNode {
	icon := grid.selected_icon() or { return none }
	return icon.file
}

fn (mut s GameSession) tick_twm_delete(pointer gamescript.PointerInput, headless bool) ! {
	response := s.desktop_modal.pointer_response(pointer)
	accept := response in [.yes, .ok]
	cancel := s.windows.tutorial != .delete_confirm_deletion
		&& (s.logical.is_pressed(.cancel) || response == .no)
	if !accept && !cancel && !(s.logical.is_pressed(.ok) && !s.delete_confirm) {
		return
	}
	if accept && s.delete_confirm {
		if s.delete_window == -1 {
			s.save_desktop(headless)!
			s.shutdown_ticks = 1
		}
		if mut view := s.desktop_views[s.delete_window] {
			view.browser.confirm_delete(mut s.world.filesystem, .yes)
			s.desktop_changed = true
		}
	}
	s.delete_window = 0
	s.desktop_modal = gamescript.ModalWindow{}
	s.refresh_desktop()!
}

fn twm_color(c gamescript.GameColor, alpha u8) core.Color {
	return core.Color{c.r, c.g, c.b, alpha}
}

fn (s GameSession) twm_theme() gamescript.TwmTheme {
	return s.themes[s.layout.current_theme] or { s.themes[gamescript.default_theme] }
}

fn (mut e Exporter) draw_desktop_frame(mut host WmeBootHost, s GameSession, game_frame GameTexture) ! {
	e.set_scene_gamma(mut host.assets, s.layout.gamma)
	canvas := s.windows.screen
	size := canvas.scale(2)
	if host.desktop_frame.w != size.x || host.desktop_frame.h != size.y {
		texture := C.SDL_CreateTexture(e.renderer, C.SDL_PIXELFORMAT_RGBA32,
			C.SDL_TEXTUREACCESS_TARGET, size.x, size.y)
		if texture == 0 {
			return error('SDL could not allocate the desktop frame')
		}
		if host.desktop_frame.texture != 0 {
			C.SDL_DestroyTexture(host.desktop_frame.texture)
		}
		host.desktop_frame = GameTexture{texture, size.x, size.y}
	}
	if C.SDL_SetRenderTarget(e.renderer, host.desktop_frame.texture) != 0 {
		return error('SDL could not select the desktop frame')
	}
	e.render_desktop_target(mut host, s, game_frame) or {
		C.SDL_SetRenderTarget(e.renderer, unsafe { nil })
		return err
	}
	if C.SDL_SetRenderTarget(e.renderer, unsafe { nil }) != 0 {
		return error('SDL could not restore the window viewport')
	}
	C.SDL_SetTextureScaleMode(host.desktop_frame.texture, if s.layout.system_scaling_smooth {
		C.SDL_ScaleModeLinear
	} else {
		C.SDL_ScaleModeNearest
	})
	C.SDL_RenderCopy(e.renderer, host.desktop_frame.texture, unsafe { nil }, unsafe { nil })
}

fn (mut e Exporter) render_desktop_target(mut host WmeBootHost, s GameSession, game_frame GameTexture) ! {
	e.set_canvas(s.windows.screen)!
	e.clear(core.black)
	host.assets.ui_pointer = s.cursor.position
	e.draw_wme_desktop(mut host.assets, s, host.locale, s.windows.screen, game_frame)!
	e.draw_twm_cursor(mut host.assets, s)!
}

fn (e Exporter) draw_wme_desktop(mut assets GameAssets, s GameSession, locale gamescript.LanguageManager, canvas gamescript.Vec2, game_frame GameTexture) ! {
	wallpaper := if s.layout.current_wallpaper == '' {
		'default'
	} else {
		s.layout.current_wallpaper
	}
	meta := s.world.wallpaper_override or { s.desktop.wallpapers[wallpaper] or { s.desktop.wallpapers['default'] } }
	asset := 'the_world_machine/wallpaper/' + meta.image_file
	tex := assets.load(asset) or {
		if s.world.wallpaper_override != none { return err }
		assets.load('the_world_machine/wallpaper/default')!
	}
	// The model uses TWM coordinates and gives centered offsets in 2x pixels.
	state :=
		gamescript.WallpaperInfo{meta, gamescript.Vec2{tex.w, tex.h}}.draw_state(gamescript.Rect{0, 0, canvas.x, canvas.y})!
	if bg := state.background {
		e.fill_twm_rect(gamescript.Rect{0, 0, canvas.x, canvas.y}, twm_color(bg, 255))
	}
	if sprite := state.sprite {
		dst := if meta.mode == .stretch {
			SdlRect{0, 0, canvas.x, canvas.y}
		} else {
			SdlRect{sprite.position.x / 2, sprite.position.y / 2, tex.w / 2, tex.h / 2}
		}
		C.SDL_SetTextureScaleMode(tex.texture, if meta.mode == .stretch {
			C.SDL_ScaleModeLinear
		} else {
			C.SDL_ScaleModeNearest
		})
		draw_game_texture(e.renderer, tex, SdlRect{0, 0, tex.w, tex.h}, dst, 255,
			C.SDL_BLENDMODE_BLEND, 255)
	}
	if tiled := state.tiled {
		for y := tiled.offset.y; y < canvas.y; y += tex.h {
			for x := tiled.offset.x; x < canvas.x; x += tex.w {
				draw_game_texture(e.renderer, tex, SdlRect{0, 0, tex.w, tex.h}, SdlRect{x, y, tex.w, tex.h},
					255, C.SDL_BLENDMODE_BLEND, 255)
			}
		}
	}
	if s.twm_hide_ui { return }
	theme := s.twm_theme()
	pointer := s.cursor.position
	modal_open := s.delete_window != 0 || s.twm_picker.kind != .none || s.controls_dialog.owner != 0
	full_gallery := s.maximized_gallery_id() or { -1 }
	desktop_hover := !modal_open && !s.windows.windows.any(!it.window.minimized
		&& it.window.bounds().is_vec2_in_rect(pointer)) && !s.taskbar.area.is_vec2_in_rect(pointer)
	if full_gallery < 0 {
		e.draw_twm_icons(mut assets, s.icons, gamescript.Vec2{}, locale, theme, s.windows.tutorial, if desktop_hover {
			pointer
		} else {
			gamescript.Vec2{-1, -1}
		}, s.themes, s.desktop.in_solstice)!
	}
	for managed in s.windows.display_order().reverse() {
		if full_gallery >= 0 && managed.id != full_gallery { continue }
		mut w := managed.window
		if w.minimized_frames >= 30 {
			continue
		}
		if w.minimized_frames > 0 {
			w.position.y = gamescript.twm_minimized_y(w.position.y, canvas.y, w.minimized_frames)
		}
		assets.ui_pointer = if !modal_open && managed.id == s.windows.focused_id() {
			pointer
		} else {
			gamescript.Vec2{-1, -1}
		}
		if managed.program == .oneshot {
			if game_frame.texture != 0 {
				e.draw_twm_window_frame(mut assets, w, locale, theme, s.windows.tutorial)!
				p := w.content_origin()
				C.SDL_SetTextureScaleMode(game_frame.texture, C.SDL_ScaleModeNearest)
				draw_game_texture(e.renderer, game_frame, SdlRect{0, 0, game_frame.w, game_frame.h}, SdlRect{p.x, p.y, w.content_size.x, w.content_size.y},
					255, C.SDL_BLENDMODE_NONE, 255)
			}
			if s.dialog.kind == 'modal' {
				assets.ui_pointer = if !modal_open && managed.id == s.windows.focused_id() {
					pointer
				} else {
					gamescript.Vec2{-1, -1}
				}
				e.draw_twm_modal(mut assets, s.dialog.modal, locale, theme)!
			}
		} else if mut view := s.desktop_views[managed.id] {
			if managed.program == .timer {
				timer := gamescript.timer_display(s.windows.playthrough_timer, s.world.frame_count,
					s.windows.timer_active)
				view.lines = [timer.text]
			}
			assets.ui_pointer = if !modal_open && managed.id == s.windows.focused_id() {
				pointer
			} else {
				gamescript.Vec2{-1, -1}
			}
			e.draw_twm_window(mut assets, w, view, locale, theme, s.windows.tutorial, s.layout,
				s.twm_caps, s.controls_mapping, s.themes, if !modal_open
				&& managed.id == s.windows.focused_id() {
				pointer
			} else {
				gamescript.Vec2{-1, -1}
			}, s.desktop.in_solstice, s.twm_frame_count, s.logical.glyph_mode)!
		}
	}
	assets.ui_pointer = pointer
	e.draw_twm_toasts(mut assets, s.twm_toasts, theme, canvas)!
	if full_gallery < 0 { e.draw_twm_taskbar(mut assets, s, locale, theme)! }
	if s.tutorial.fade_alpha() > 0 {
		e.fill_twm_rect(gamescript.Rect{0, 0, canvas.x, canvas.y}, core.Color{0, 0, 0, s.tutorial.fade_alpha()})
	}
	if dragged := s.dragged_file {
		icon := gamescript.new_file_icon(dragged)
		image := assets.load(icon.asset)!
		point := s.tutorial.pointer
		draw_game_texture(e.renderer, image, SdlRect{0, 0, image.w, image.h}, SdlRect{point.x - image.w / 2, point.y - image.h / 2, image.w, image.h},
			220, C.SDL_BLENDMODE_BLEND, 255)
	}
	if s.delete_window != 0 {
		if s.delete_window < 0 {
			e.fill_twm_rect(gamescript.Rect{0, 0, canvas.x, canvas.y}, core.Color{0, 0, 0, 128})
		}
		e.draw_twm_modal(mut assets, s.desktop_modal, locale, theme)!
	}
	if s.twm_picker.kind != .none {
		e.fill_twm_rect(gamescript.Rect{0, 0, canvas.x, canvas.y}, core.Color{0, 0, 0, 128})
		e.draw_twm_picker(mut assets, s.twm_picker, locale, theme)!
	}
	if s.controls_dialog.owner != 0 {
		e.fill_twm_rect(gamescript.Rect{0, 0, canvas.x, canvas.y}, core.Color{0, 0, 0, 128})
		e.draw_twm_modal(mut assets, s.controls_dialog.modal, locale, theme)!
	}
	e.draw_twm_hint(mut assets, s.tutorial.hint, theme, canvas, s.controls_mapping,
		s.logical.glyph_mode == .gamepad)!
	if n := s.desktop_niko { e.draw_desktop_niko(mut assets, n)! }
	if flash := s.tutorial.flash.draw_state() {
		e.fill_twm_rect(gamescript.Rect{0, 0, canvas.x, canvas.y}, twm_color(flash.color,
			flash.color.a))
	}
	if s.restart_ticks > 0 {
		alpha := u8(128 + math.min(120, s.restart_ticks) * 127 / 120)
		e.fill_twm_rect(gamescript.Rect{0, 0, canvas.x, canvas.y}, core.Color{0, 0, 0, alpha})
	}
	if s.shutdown_ticks > 0 {
		alpha := u8(128 + math.min(120, s.shutdown_ticks) * 127 / 120)
		e.fill_twm_rect(gamescript.Rect{0, 0, canvas.x, canvas.y}, core.Color{0, 0, 0, alpha})
	}
}

fn refresh_icon_labels(mut grid gamescript.IconGrid, locale gamescript.LanguageManager, fonts GameFonts) {
	for mut entry in grid.entries {
		name := if entry.icon.is_wallpaper() {
			locale.get('wallpaper', entry.icon.file.name, entry.icon.file.name)
		} else if entry.icon.is_theme() {
			locale.get('theme', entry.icon.file.name, entry.icon.file.name)
		} else {
			locale.twm_text(entry.icon.file.name)
		}
		if entry.icon.label_source == name && entry.icon.label_font == fonts.os_name
			&& entry.icon.label_scale == fonts.os_scale && entry.icon.text_areas.len > 0 {
			continue
		}
		lines := fonts.wrap_twm(name, .os, 2, 76)
		labels := lines[..math.min(2, lines.len)].map(fonts.fit_twm(it.trim_space(), .os, 2, 76))
		widths := labels.map(fonts.measure_twm_line(it, .os, 2))
		entry.icon.set_label(labels, widths) or { continue }
		entry.icon.label_source = name
		entry.icon.label_font = fonts.os_name
		entry.icon.label_scale = fonts.os_scale
	}
}

fn (e Exporter) draw_twm_icons(mut assets GameAssets, grid gamescript.IconGrid, offset gamescript.Vec2, locale gamescript.LanguageManager, theme gamescript.TwmTheme, tutorial gamescript.TutorialStep, pointer gamescript.Vec2, themes map[string]gamescript.TwmTheme, solstice bool) ! {
	selected := grid.selected_icon()
	for entry in grid.entries {
		if entry.cell.y < grid.row_start || entry.cell.y >= grid.row_start + grid.visible_rows {
			continue
		}
		position := offset + grid.cell_position(entry.cell)
		mut colors := theme
		if entry.icon.is_theme() && entry.icon.file.argument.len > 0 {
			colors = themes[entry.icon.file.argument[0]] or { theme }
		}
		mut focus := false
		if chosen := selected {
			focus = chosen.file.name == entry.icon.file.name
				&& chosen.file.program == entry.icon.file.program
		}
		border := if focus { colors.primary } else { colors.primary_variant }
		if focus || entry.icon.click_area(position).is_vec2_in_rect(pointer) {
			e.fill_twm_rect(entry.icon.click_area(position), twm_color(border, 127))
			e.fill_twm_rect(entry.icon.click_area(position).shrink(2), twm_color(colors.background,
				127))
		}
		icon := assets.load(entry.icon.asset)!
			alpha := entry.icon.text_alpha(tutorial, 255)
		wallpaper := entry.icon.is_wallpaper()
		image_pos := if wallpaper {
			entry.icon.image_position(position).div(2)
		} else {
			entry.icon.image_position(position)
		}
		image_size := if wallpaper {
			gamescript.Vec2{icon.w / 2, icon.h / 2}
		} else {
			gamescript.Vec2{icon.w, icon.h}
		}
		paint := if wallpaper {
			core.Color{255, 255, 255, 255}
		} else {
			twm_color(colors.primary, alpha)
		}
		if solstice && entry.icon.glitch.remaining > 0
			&& entry.icon.glitch.size == gamescript.Vec2{icon.w, icon.h} {
			divisor := if wallpaper { 2 } else { 1 }
			slices := entry.icon.glitch.slices(gamescript.Vec2{})
			for slice in slices {
				if slice.source.w == 0 { continue
				 }
				r := slice.source
				pos := image_pos + slice.position.div(divisor)
				dst := SdlRect{pos.x, pos.y, r.w / divisor, r.h / divisor}
				draw_twm_icon_slice(e.renderer, icon, SdlRect{r.x, r.y, r.w, r.h}, SdlRect{dst.x + 1,
					dst.y + 1, dst.w, dst.h}, twm_color(colors.background, 255))
				draw_twm_icon_slice(e.renderer, icon, SdlRect{r.x, r.y, r.w, r.h}, dst, core.Color{u8(int(paint.r) * int(slice.tint.r) / 255), u8(int(paint.g) * int(slice.tint.g) / 255), u8(int(paint.b) * int(slice.tint.b) / 255), paint.a})
			}
		} else {
			src := SdlRect{0, 0, icon.w, icon.h}
			dst := SdlRect{image_pos.x, image_pos.y, image_size.x, image_size.y}
			draw_twm_icon_slice(e.renderer, icon, src, SdlRect{dst.x + 1, dst.y + 1, dst.w, dst.h}, twm_color(colors.background,
				255))
			draw_twm_icon_slice(e.renderer, icon, src, dst, gamma_color(paint, assets.gamma))
		}
		for i, label in entry.icon.lines {
			if i >= entry.icon.text_areas.len { break
			 }
			area := entry.icon.text_areas[i].translated(position + gamescript.Vec2{-1, 4})
			e.fill_twm_rect(area, core.black)
			assets.fonts.draw(e.renderer, label, area.x + 1, area.y, FontPaint{
				...twm_font
				color: twm_color(colors.primary, alpha)
			})
		}
	}
}

fn draw_twm_icon_slice(renderer voidptr, icon GameTexture, src SdlRect, dst SdlRect, paint core.Color) {
	C.SDL_SetTextureBlendMode(icon.texture, C.SDL_BLENDMODE_BLEND)
	C.SDL_SetTextureAlphaMod(icon.texture, paint.a)
	C.SDL_SetTextureColorMod(icon.texture, paint.r, paint.g, paint.b)
	C.SDL_RenderCopy(renderer, icon.texture, voidptr(&src), voidptr(&dst))
}

fn (e Exporter) draw_twm_window_frame(mut assets GameAssets, w gamescript.TWMWindow, locale gamescript.LanguageManager, theme gamescript.TwmTheme, tutorial gamescript.TutorialStep) ! {
	area := w.bounds()
	e.fill_twm_rect(if w.show_background { area } else { gamescript.Rect{area.x, area.y, area.w, 24} }, twm_color(theme.primary, 255))
	header := gamescript.Rect{area.x + 2, area.y + 2, w.content_size.x, 20}
	e.fill_twm_rect(header, twm_color(theme.background, 255))
	p := w.content_origin()
	if w.show_background {
		e.fill_twm_rect(gamescript.Rect{p.x, p.y, w.content_size.x, w.content_size.y}, twm_color(theme.background, 255))
	}
	if tutorial == .move_window && w.icon == 'folder' {
		e.fill_twm_rect(header, twm_color(theme.primary, twm_highlight(w.highlight_timer)))
	}
	title := assets.fonts.fit_twm(twm_window_title(w.title, locale), .os, 2, w.title_width())
	assets.fonts.draw(e.renderer, title, area.x + 24, area.y + 3, FontPaint{
		...twm_font
		raw_os: true
		color:  twm_color(theme.primary, 255)
	})
	e.draw_twm_small_icon_color(mut assets, w.icon, w.position + gamescript.Vec2{4, 4}, twm_color(theme.primary,
		255))!
	for i, kind in w.buttons {
		mut colors := theme
		if (tutorial == .minimize_window && kind == .minimize)
			|| (tutorial == .close_window && kind == .close) {
			colors.primary.a = twm_highlight(w.highlight_timer)
		}
		e.draw_twm_button(mut assets, kind, twm_window_button(w, i), colors)!
	}
}

fn twm_highlight(timer int) u8 {
	return u8(102 + math.abs(timer - 40) * 153 / 40)
}

fn (e Exporter) draw_twm_window(mut assets GameAssets, w gamescript.TWMWindow, view TwmWindowView, locale gamescript.LanguageManager, theme gamescript.TwmTheme, tutorial gamescript.TutorialStep, layout gamescript.DesktopSaveData, caps gamescript.TwmCapabilities, mapping gamescript.InputMapping, themes map[string]gamescript.TwmTheme, pointer gamescript.Vec2, solstice bool, frame_count i64, glyph_mode gamescript.LogicalGlyphMode) ! {
	if mut gallery := view.gallery {
		gallery.window = w
		if !w.maximized { e.draw_twm_window_frame(mut assets, w, locale, theme, tutorial)! }
		e.draw_gallery(mut assets, gallery, locale, theme)!
		return
	}
	e.draw_twm_window_frame(mut assets, w, locale, theme, tutorial)!
	p := w.content_origin()
	if picture := view.story_picture {
		e.draw_story_picture(mut assets, w, picture)!
		return
	}
	if view.grid.browser {
		e.fill_twm_rect(gamescript.Rect{p.x, p.y + browser_toolbar - 2, w.content_size.x, 2}, twm_color(theme.primary,
			255))
		up_color := if view.browser.path == '/' { theme.primary_variant } else { theme.primary }
		delete_color := if view.grid.selected == '' { theme.primary_variant } else { theme.primary }
		e.draw_twm_small_icon_color(mut assets, 'folder_up', twm_browser_toolbar(w, false).xy(), twm_color(up_color,
			255))!
		e.draw_twm_small_icon_color(mut assets, 'trash', twm_browser_toolbar(w, true).xy(), twm_color(delete_color, if tutorial == .delete_click_delete {
			twm_highlight(w.highlight_timer)
		} else {
			255
		}))!
		e.draw_twm_breadcrumbs(mut assets, view, p, locale, theme)!
		mut slider := view.browser_slider
		slider.max = math.max(0, view.grid.rows - view.grid.visible_rows)
		slider.active = slider.max > 0
		slider.value = view.grid.row_start
		e.draw_twm_slider(mut assets, slider, p, locale, theme)!
		e.draw_twm_icons(mut assets, view.grid, p + gamescript.Vec2{0, browser_toolbar}, locale,
			theme, tutorial, pointer, themes, solstice)!
	} else if j := view.jukebox {
		e.draw_jukebox(mut assets, j, view.jukebox_controls, p, locale, theme)!
	} else if c := view.contacts {
		profile := c.current() or { return }
		e.draw_contacts(mut assets, c, p, locale, themes[profile.ux_color_theme] or { theme }, theme)!
	} else if w.icon == 'controls' {
		e.draw_twm_controls(mut assets, w, view.controls, mapping, caps, locale, theme, frame_count)!
	} else if w.icon == 'customize' {
		e.draw_twm_settings(mut assets, w, view.settings, layout, caps, locale, theme)!
	} else if doc := view.document {
		e.draw_twm_document(mut assets, doc, p, locale, theme, mapping, glyph_mode != .gamepad,
			frame_count)!
	} else {
		for i in view.row .. math.min(view.lines.len, view.row + 12) {
			assets.fonts.draw(e.renderer, view.lines[i], p.x + 4, p.y + 8 + (i - view.row) * 18, FontPaint{
				role:  .small
				color: twm_color(theme.primary_variant, 255)
			})
		}
	}
}

fn (e Exporter) draw_twm_small_icon(mut assets GameAssets, name string, p gamescript.Vec2) ! {
	e.draw_twm_small_icon_color(mut assets, name, p, core.white)!
}

fn (e Exporter) draw_twm_small_icon_color(mut assets GameAssets, name string, p gamescript.Vec2, raw_color core.Color) ! {
	color := gamma_color(raw_color, assets.gamma)
	tex := assets.load_plain('the_world_machine/window_icons/' + name)!
	src := SdlRect{0, 0, tex.w, tex.h}
	dst := SdlRect{p.x, p.y, tex.w, tex.h}
	C.SDL_SetTextureBlendMode(tex.texture, C.SDL_BLENDMODE_BLEND)
	C.SDL_SetTextureAlphaMod(tex.texture, color.a)
	C.SDL_SetTextureColorMod(tex.texture, color.r, color.g, color.b)
	C.SDL_RenderCopy(e.renderer, tex.texture, voidptr(&src), voidptr(&dst))
}

fn (e Exporter) draw_twm_button(mut assets GameAssets, kind gamescript.TWMWindowButtonType, area gamescript.Rect, theme gamescript.TwmTheme) ! {
	e.fill_twm_rect(area, twm_color(theme.background, 255))
	tex := assets.load_plain('the_world_machine/window_buttons')!
	base := if area.is_vec2_in_rect(assets.ui_pointer) {
		theme.primary_variant
	} else {
		theme.primary
	}
	color := gamma_color(twm_color(base, theme.primary.a), assets.gamma)
	src := SdlRect{int(kind) * 16, 0, 16, 16}
	dst := SdlRect{area.x, area.y, area.w, area.h}
	C.SDL_SetTextureBlendMode(tex.texture, C.SDL_BLENDMODE_BLEND)
	C.SDL_SetTextureAlphaMod(tex.texture, theme.primary.a)
	C.SDL_SetTextureColorMod(tex.texture, color.r, color.g, color.b)
	C.SDL_RenderCopy(e.renderer, tex.texture, voidptr(&src), voidptr(&dst))
}

fn (e Exporter) draw_twm_taskbar(mut assets GameAssets, s GameSession, locale gamescript.LanguageManager, theme gamescript.TwmTheme) ! {
	bar := s.taskbar
	e.fill_twm_rect(bar.area, twm_color(theme.background, 255))
	e.fill_twm_rect(gamescript.Rect{bar.area.x, bar.area.y, bar.area.w, 2}, twm_color(theme.primary,
		255))
	for button in bar.buttons(s.windows) {
		area := button.area.translated(gamescript.Vec2{0, 2})
		border := if button.closed || button.minimized {
			theme.primary_variant
		} else {
			theme.primary
		}
		fill := if button.active { theme.primary } else { theme.background }
		text := if button.active { theme.background } else { theme.primary }
		e.fill_twm_rect(area, twm_color(border, 255))
		e.fill_twm_rect(area.shrink(2), twm_color(fill, 255))
		if button.closed {
			continue
		}
		p := area.xy() + gamescript.Vec2{4, 4}
		e.draw_twm_small_icon_color(mut assets, button.icon, p, twm_color(text, 255))!
		label := assets.fonts.fit_twm(twm_window_title(button.title, locale), .os, 2,
			button.area.w - 25)
		assets.fonts.draw(e.renderer, label, p.x + 20, p.y, FontPaint{
			...twm_font
			raw_os: true
			color:  twm_color(text, 255)
		})
	}
	p := bar.minimize_all_position
	now := time.now().hhmm()
	clock_x := bar.area.x2() - 26 - assets.fonts.measure_twm_line(now, .os, 2)
	assets.fonts.draw(e.renderer, now, clock_x, bar.area.y + 6, FontPaint{
		...twm_font
		raw_os: true
		color:  twm_color(theme.primary, 255)
	})
	kind := if s.windows.unminimize_enabled() {
		gamescript.TWMWindowButtonType.unminimize_all
	} else {
		.minimize_all
	}
	e.draw_twm_button(mut assets, kind, gamescript.Rect{p.x, p.y, 16, 16}, theme)!
}

fn (e Exporter) draw_twm_modal(mut assets GameAssets, modal gamescript.ModalWindow, locale gamescript.LanguageManager, theme gamescript.TwmTheme) ! {
	w := modal.window
	e.draw_twm_window_frame(mut assets, w, locale, theme, .complete)!
	p := w.content_origin()
	paint := FontPaint{
		...twm_font
		raw_os: true
		color:  twm_color(theme.primary, 255)
	}
	for i, line in modal.lines {
		assets.fonts.draw_centered(e.renderer, line, p.x + 80, p.y + 1 + i * 12, paint)
	}
	keys := if modal.kind == .yes_no {
		['yes', 'no']
	} else if modal.kind in [.button_assign, .stick_assign, .key_assign] {
		[]string{}
	} else {
		['ok']
	}
	for i, key in keys {
		area := twm_modal_button(modal, i)
		e.draw_twm_setting_button(mut assets, area, locale.twm_text('dialog_' + key), false, theme)!
	}
}

fn (fonts GameFonts) fit_twm(text string, role FontRole, scale int, width int) string {
	if fonts.measure_twm_line(text, role, scale) <= width {
		return text
	}
	mut line := ''
	for r in text.runes() {
		next := line + r.str()
		if fonts.measure_twm_line(next + '..', role, scale) > width {
			break
		}
		line = next
	}
	return if line == '' { '' } else { line + '..' }
}

fn (fonts GameFonts) wrap_twm(text string, role FontRole, scale int, width int) []string {
	mut lines := []string{}
	mut line := ''
	mut word := ''
	mut length := 0
	for r in text.replace('\r', '').runes() {
		c := r.str()
		if r == `\n` {
			lines << line + word
			line = ''
			word = ''
			length = 0
			continue
		}
		if r == ` ` {
			line += word + c
			word = ''
		} else {
			word += c
		}
		length += fonts.measure_twm_line(c, role, scale)
		if length <= width { continue
		 }
		if line != '' {
			lines << line.trim_string_right(' ')
			line = ''
			length = fonts.measure_twm_line(word, role, scale)
		} else {
			runes := word.runes()
			if runes.len > 1 {
				lines << runes[..runes.len - 1].string()
				word = c
			} else {
				lines << word
				word = ''
			}
			length = fonts.measure_twm_line(word, role, scale)
		}
	}
	if line != '' || word != '' { lines << line + word }
	return lines
}
