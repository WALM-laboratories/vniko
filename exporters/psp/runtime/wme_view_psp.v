module main

import core
import core.gamescript
import math

const game_canvas = gamescript.Vec2{640, 480}

fn C.psp_sdl_window_area(renderer voidptr, x int, y int, w int, h int, area &SdlRect) int
fn C.psp_sdl_begin_game_window(renderer voidptr, area &SdlRect, w int, h int)
fn C.psp_sdl_begin_game_overlay(renderer voidptr, area voidptr, w int, h int) int
fn C.psp_sdl_end_game_window()
fn C.psp_sdl_capture_game_window(texture voidptr, area &SdlRect) int
fn C.psp_sdl_copy_game_target(dest voidptr, source voidptr) int
fn C.psp_sdl_set_cg_residency(art voidptr, game voidptr, previous voidptr) int
fn C.psp_sdl_ui_layer(renderer voidptr, index int, key &char) int
fn C.psp_sdl_ui_layer_end(succeeded int)
fn C.psp_sdl_ui_uses_texture(texture voidptr) int

// A direct pass can use the displayed game area as the next transition source
// only while nothing is drawn above it.
fn (s &GameSession) psp_clean_game_frame() bool {
	w := s.oneshot.window
	return !(w.minimized || w.minimized_frames != 0 || s.oneshot_id == 0
		|| s.windows.windows.len != 1 || s.windows.windows[0].id != s.oneshot_id
		|| s.twm_hide_ui || s.windows.tutorial != .complete || s.transition > 0
		|| s.glitch.enabled() || s.game_settings.state != .closed || s.dialog.kind == 'modal'
		|| w.modal_open || s.delete_window != 0 || s.controls_dialog.owner != 0
		|| s.twm_picker.kind != .none || s.tutorial.fade_alpha() != 0 || s.tutorial.hint.alpha != 0
		|| s.tutorial.flash.draw_state() != none || s.twm_toasts.active.len != 0
		|| s.dragged_file != none || s.desktop_niko != none || s.master_save.alpha != 0
		|| s.restart_ticks != 0 || s.shutdown_ticks != 0)
}

fn (e Exporter) psp_direct_window(s &GameSession) ?SdlRect {
	w := s.oneshot.window
	if w.maximized || !s.psp_clean_game_frame() { return none }
	p := w.content_origin()
	if p.x < 1 || p.y < 1 || p.x + w.content_size.x >= s.windows.screen.x
		|| p.y + w.content_size.y > s.taskbar.area.y {
		return none
	}
	content := gamescript.Rect{p.x - 1, p.y - 1, w.content_size.x + 2, w.content_size.y + 2}
	for layer in s.cursor.layers(false) {
		bounds := gamescript.Rect{layer.position.x, layer.position.y, layer.source.w, layer.source.h}
		if bounds.x < content.x2() && bounds.x2() > content.x
			&& bounds.y < content.y2() && bounds.y2() > content.y {
			return none
		}
	}
	mut area := SdlRect{}
	if C.psp_sdl_window_area(e.renderer, p.x, p.y, w.content_size.x, w.content_size.y, &area) != 0 {
		return none
	}
	return area
}

fn (e Exporter) psp_direct_fullscreen(s &GameSession) ?SdlRect {
	if !s.oneshot.window.maximized || !s.psp_clean_game_frame() { return none }
	mut width, mut height := 0, 0
	if C.SDL_GetRendererOutputSize(e.renderer, &width, &height) != 0 { return none }
	area := psp_direct_fullscreen_rect(gamescript.Vec2{width, height}, s.fullscreen_game_scaling()) or {
		return none
	}
	button := oneshot_maximize_button(s.windows.screen)
	if e.psp_overlay_intersects(button, area) { return none }
	for layer in s.cursor.layers(false) {
		bounds := gamescript.Rect{layer.position.x, layer.position.y, layer.source.w, layer.source.h}
		if e.psp_overlay_intersects(bounds, area) { return none }
	}
	return SdlRect{area.x, area.y, area.w, area.h}
}

fn (mut assets GameAssets) psp_cg_resident_art(s &GameSession) !voidptr {
	mut candidate_id := -1
	mut candidate := ''
	if assets.gamma == 100 {
		for id, picture in s.pictures.pictures {
			name := picture.data.name
			if id <= candidate_id || picture.data.opacity < 128
				|| !picture.tone.equals(gamescript.tone_zero) { continue }
			if name in ['cg_niko_in_bed_zoom', 'cg_wake5', 'cg_door1', 'cg_door2',
				'cg_lightbulb1', 'cg_lightbulb2'] {
				candidate_id = id
				candidate = name
			}
		}
	}
	if candidate != '' {
		texture := assets.load_plain('pictures/' + candidate)!
		return texture.texture
	}
	return unsafe { nil }
}

fn (e Exporter) psp_overlay_intersects(bounds gamescript.Rect, area gamescript.Rect) bool {
	mut pixels := SdlRect{}
	// The map also fills the result for a partially off-screen overlay.
	C.psp_sdl_window_area(e.renderer, bounds.x, bounds.y, bounds.w, bounds.h, &pixels)
	return pixels.x < area.x2() + 1 && pixels.x + pixels.w + 1 > area.x
		&& pixels.y < area.y2() + 1 && pixels.y + pixels.h + 1 > area.y
}
fn (e Exporter) psp_draw_settings_overlay(fonts GameFonts, locale gamescript.LanguageManager,
	s GameSession, dst SdlRect) {
	if s.game_settings.state == .closed { return }
	mut area := SdlRect{}
	C.psp_sdl_window_area(e.renderer, dst.x, dst.y, dst.w, dst.h, &area)
	if C.psp_sdl_begin_game_overlay(e.renderer, voidptr(&area), game_canvas.x, game_canvas.y) == 0 {
		e.draw_oneshot_settings(fonts, locale, s)
		C.psp_sdl_end_game_window()
	}
}

const bios_base_size = 720

fn (e Exporter) set_canvas(canvas gamescript.Vec2) ! {
	mut current_w, mut current_h := 0, 0
	C.SDL_RenderGetLogicalSize(e.renderer, &current_w, &current_h)
	if (canvas.x != current_w || canvas.y != current_h)
		&& C.SDL_RenderSetLogicalSize(e.renderer, canvas.x, canvas.y) != 0 {
		return error('SDL_RenderSetLogicalSize: ${unsafe { cstring_to_vstring(C.SDL_GetError()) }}')
	}
}

fn (e Exporter) output_canvas() !gamescript.Vec2 {
	mut w, mut h := 0, 0
	if C.SDL_GetRendererOutputSize(e.renderer, &w, &h) != 0 {
		return error('SDL_GetRendererOutputSize: ${unsafe { cstring_to_vstring(C.SDL_GetError()) }}')
	}
	if w <= 0 || h <= 0 {
		C.SDL_RenderGetLogicalSize(e.renderer, &w, &h)
		return gamescript.Vec2{w, h}
	}
	// Keep the original boot height on wide screens and width on narrow screens.
	ratio := f64(w) / h
	return if ratio >= 1.3333330154418945 {
		gamescript.Vec2{int(math.round_to_even(bios_base_size * ratio)), bios_base_size}
	} else {
		gamescript.Vec2{bios_base_size, int(math.round_to_even(bios_base_size / ratio))}
	}
}

fn (e Exporter) boot_canvas(boot gamescript.BootManager) !gamescript.Vec2 {
	canvas := if boot.force_boot_screen_size()
		|| boot.step in [.big_logo_before_sound, .big_logo_after_sound, .twm_logo_fadeout, .complete] {
		e.output_canvas()!
	} else {
		game_canvas
	}
	e.set_canvas(canvas)!
	return canvas
}

fn (e Exporter) desktop_canvas(_ gamescript.DesktopSaveData) !gamescript.Vec2 {
	// Scale the desktop up on the 480x272 panel while retaining space for
	// the fixed-size TWM windows.
	return gamescript.Vec2{576, 324}
}

fn C.psp_perf_desktop_cache_rebuilt()

fn (e Exporter) psp_draw_wallpaper(mut host WmeBootHost, s GameSession) ! {
	meta := psp_wallpaper_metadata(s)
	mut asset := 'the_world_machine/wallpaper/' + meta.image_file
	tex := host.assets.load(asset) or {
		if s.world.wallpaper_override != none { return err }
		asset = 'the_world_machine/wallpaper/default'
		host.assets.load(asset)!
	}
	canvas := s.windows.screen
	resolved := host.assets.resolve_texture(asset)!
	key := psp_desktop_base_key(canvas, gamescript.Vec2{480, 272}, resolved, meta, s.layout.gamma)
	same_base := if cached := host.psp_desktop_key { cached == key } else { false }
	if !same_base {
		// Keep only the geometry. The renderer samples the original texture
		// and normal cache hits keep its RAM pages alive.
		host.psp_wallpaper_state = gamescript.WallpaperInfo{meta, gamescript.Vec2{tex.w, tex.h}}.draw_state(
			gamescript.Rect{0, 0, canvas.x, canvas.y})!
		host.psp_desktop_key = key
		C.psp_perf_desktop_cache_rebuilt()
	}
	e.psp_draw_wallpaper_state(tex, meta.mode, canvas, host.psp_wallpaper_state)
}

fn (e Exporter) draw_boot_image(mut assets GameAssets, name string, canvas gamescript.Vec2, fit bool, max_width int, alpha u8) ! {
	tex := assets.load(name)!
	mut width, mut height := tex.w, tex.h
	if fit {
		scale := math.min(f32(canvas.x) / width, f32(canvas.y) / height)
		width = int(width * scale)
		height = int(height * scale)
	} else if max_width > 0 && width > max_width {
		height = height * max_width / width
		width = max_width
	}
	draw_game_texture(e.renderer, tex, SdlRect{0, 0, tex.w, tex.h}, SdlRect{(canvas.x - width) / 2, (canvas.y - height) / 2, width, height},
		alpha, C.SDL_BLENDMODE_BLEND, 255)
}

fn (mut assets GameAssets) psp_release_boot_logo(step gamescript.BootStep) {
	name := match step {
		.felix_fadeout { 'the_world_machine/felix' }
		.futurecat_logo_fadeout { 'partner_logos/futurecat_white' }
		.komodo_logo_fadeout { 'partner_logos/komodo_white' }
		else { return }
	}
	path := assets.resolve_texture(name) or { return }
	if texture := assets.textures[path] {
		C.SDL_DestroyTexture(texture.texture)
		assets.textures.delete(path)
		assets.psp_texture_last_used.delete(path)
	}
}

fn (mut e Exporter) draw_wme_boot(boot gamescript.BootManager, mut host WmeBootHost, session GameSession) ! {
	e.set_scene_gamma(mut host.assets, session.layout.gamma)
	canvas := e.boot_canvas(boot)!
	center_x := canvas.x / 4 * 2
	e.clear(core.black)
	alpha := u8(boot.opacity * 255)
	fade := core.Color{255, 255, 255, alpha}
	fonts := host.assets.fonts
	match boot.step {
		.felix_fadein, .felix_display, .felix_fadeout {
			e.draw_boot_image(mut host.assets, 'the_world_machine/felix', canvas, true, 0, alpha)!
		}
		.futurecat_logo_fadein, .futurecat_logo_display, .futurecat_logo_fadeout {
			e.draw_boot_image(mut host.assets, 'partner_logos/futurecat_white', canvas, false, 0,
				alpha)!
		}
		.komodo_logo_fadein, .komodo_logo_display, .komodo_logo_fadeout {
			e.draw_boot_image(mut host.assets, 'partner_logos/komodo_white', canvas, true, 0, alpha)!
		}
		.fmod_logo_fadein, .fmod_logo_display, .fmod_logo_fadeout {
			e.draw_boot_image(mut host.assets, 'partner_logos/fmod_white', canvas, false,
				canvas.x - 60, alpha)!
		}
		.language_select_fadein, .language_select, .language_select_fadeout {
			title_y := (canvas.y / 4 - 16) * 2
			fonts.draw_centered(e.renderer, host.locale.twm_text('boot_lang_select'), center_x,
				title_y, FontPaint{
				scale: 2
				color: fade
			})
			selected := boot.languages[boot.language_index]
			tex := host.assets.load('the_world_machine/languages/${selected}')!
			draw_game_texture(e.renderer, tex, SdlRect{0, 0, tex.w, tex.h}, SdlRect{center_x - tex.w / 2 * 2,
				title_y + 40, tex.w * 2, tex.h * 2}, alpha, C.SDL_BLENDMODE_BLEND, 255)
			// The PSP has no keyboard: confirm is always the Cross button,
			// which PPSSPP and the console label as "X".
			fonts.draw_centered(e.renderer, host.locale.twm_text('boot_lang_select_hint').replace('@OK',
				'X'), center_x, title_y + 104, FontPaint{
				role:  .small
				scale: 2
				color: fade
			})
		}
		.autosave_explain_fadein, .autosave_explain, .autosave_explain_fadeout {
			r := boot.bulb.source
			src := SdlRect{r.x, r.y, r.w, r.h}
			bulb := host.assets.load('the_world_machine/bulb_anim_24')!
			light := host.assets.load('the_world_machine/bulb_anim_24_lightmap')!
			x, y := (canvas.x / 8 - 24) * 4, (canvas.y / 8 - 24) * 4
			draw_game_texture(e.renderer, bulb, src, SdlRect{x + 4, y + 4, 192, 192}, alpha,
				C.SDL_BLENDMODE_BLEND, 0)
			draw_game_texture(e.renderer, bulb, src, SdlRect{x, y, 192, 192}, alpha,
				C.SDL_BLENDMODE_BLEND, 255)
			draw_game_texture(e.renderer, light, src, SdlRect{x, y, 192, 192},
				boot.bulb.light_alpha(alpha), C.SDL_BLENDMODE_ADD, 255)
			mut line_y := (canvas.y / 4 + 48) * 2
			for key in ['boot_autosave_explain1', 'boot_autosave_explain2'] {
				for line in gamescript.wrap_special_text(host.locale.twm_text(key),
					canvas.x / 2 - 20, true, fonts) {
					fonts.draw_centered(e.renderer, line, center_x, line_y, FontPaint{
						role:  .small
						scale: 2
						color: fade
					})
					line_y += 36
				}
			}
		}
		.console_show_bios_logo, .console_text, .console_load_sounds, .console_text2,
		.console_load_textures, .console_text3 {
			tex := host.assets.load('the_world_machine/logo')!
			draw_game_texture(e.renderer, tex, SdlRect{0, 0, tex.w, tex.h}, SdlRect{0, 0, tex.w * 2, tex.h * 2},
				alpha, C.SDL_BLENDMODE_BLEND, 255)
			color := core.Color{161, 91, 255, alpha}
			version := 'v1.24.12.22.0'
			paint := FontPaint{
				scale: 2
				color: color
			}
			fonts.draw(e.renderer, version, (canvas.x / 2 - 10) * 2 - fonts.measure(version, .game,
				2), 8, paint)
			rows := math.max(0, (canvas.y / 2 - 100 - 4) / 22)
			first := math.max(0, boot.lines.len - rows)
			for i in first .. boot.lines.len {
				fonts.draw(e.renderer, boot.lines[i].trim_right('\r'), 20, 200 + (i - first) * 44,
					paint)
			}
		}
		.big_logo_before_sound, .big_logo_after_sound, .twm_logo_fadeout {
			if boot.show_os() {
				e.set_canvas(session.windows.screen)!
				e.draw_desktop_frame(mut host, session, GameTexture{})!
				e.set_canvas(canvas)!
			}
			e.draw_twm_splash(mut host, canvas, boot.opacity)!
		}
		.complete {
			e.set_canvas(session.windows.screen)!
			e.draw_desktop_frame(mut host, session, GameTexture{})!
		}
		else {}
	}
}

fn (e Exporter) fill_screen_alpha(alpha u8) {
	e.fill_game_screen(core.Color{0, 0, 0, alpha})
}

fn (e Exporter) fill_game_screen(color core.Color) {
	e.fill_twm_rect(gamescript.Rect{0, 0, 640, 480}, color)
}

fn (e Exporter) fill_twm_rect(area gamescript.Rect, raw_color core.Color) {
	color := gamma_color(raw_color, e.gamma)
	C.SDL_SetRenderDrawBlendMode(e.renderer, C.SDL_BLENDMODE_BLEND)
	C.SDL_SetRenderDrawColor(e.renderer, color.r, color.g, color.b, color.a)
	rect := SdlRect{area.x, area.y, area.w, area.h}
	C.SDL_RenderFillRect(e.renderer, voidptr(&rect))
	C.SDL_SetRenderDrawBlendMode(e.renderer, C.SDL_BLENDMODE_NONE)
}

fn (mut e Exporter) play_wme_desktop(mut host WmeBootHost, mut session GameSession) ! {
	if !host.headless {
		C.SDL_ShowCursor(C.SDL_DISABLE)
	}
	defer {
		if !host.headless {
			C.SDL_ShowCursor(C.SDL_ENABLE)
		}
	}
	mut perf_enabled := C.psp_perf_enabled() != 0
	C.psp_perf_region(1)
	mut clock := GameClock{}
	mut title := gamescript.TitleScreenManager{}
	mut window := ?int(none)
	mut probe_ticks := 0
	for !e.quit {
		if perf_enabled {
			C.psp_perf_begin_frame()
		}
		session.master_save.tick()
		if !host.headless {
			canvas := e.desktop_canvas(session.layout)!
			e.set_canvas(canvas)!
			session.resize_desktop(canvas)!
		}
		session.refresh_desktop()!
		input := if host.headless {
			probe_ticks++
			if probe_ticks > 300 {
				return error('headless desktop did not start OneShot')
			}
			if window == none {
				mut point := gamescript.Vec2{}
				for entry in session.icons.entries {
					if !entry.icon.file.is_folder && entry.icon.file.program == .oneshot {
						point = session.icons.cell_position(entry.cell) + gamescript.Vec2{42, 26}
						break
					}
				}
				FrameInput{
					pointer: gamescript.PointerInput{
						position: point
						clicked:  probe_ticks in [1, 3]
						held:     probe_ticks in [1, 3]
					}
				}
			} else {
				FrameInput{
					confirm: title.state == .open && probe_ticks % 2 == 0
				}
			}
		} else {
			e.input_mapping = session.controls_mapping
			e.capture_controls = session.controls_dialog.owner != 0
				&& !session.controls_dialog.reset
			e.read_frame_input(false)
		}
		if e.quit {
			return
		}
		session.logical.tick(input.logical_frame(true))
		if id := window {
			if !host.headless {
				session.tick_desktop(input, mut host)!
				if session.game_close_requested {
					session.close_oneshot(id)
					window = none
					host.audio.stop()
					continue
				}
			}
			active := session.windows.keyboard_focused_id() == id && session.delete_window == 0
				&& session.controls_dialog.owner == 0 && session.twm_picker.kind == .none
			session.oneshot.frame_begin(false, false, true, mut session.saves)
			session.fullscreen_border.tick(1)
			menu_open := session.game_settings.state != .closed
			if menu_open && active {
				session.tick_oneshot_settings(mut host)!
			}
			actions := title.tick(gamescript.TitleInput{
				up:              active && session.logical.is_pressed(.up)
				down:            active && session.logical.is_pressed(.down)
				confirm:         active && session.logical.is_pressed(.ok)
				other_menu_open: menu_open
			})
			for action in actions {
				match action {
					.start, .memory {
						if action == .memory {
							session.world.flags.set_flag(157)
						} else {
							session.world.flags.unset_flag(157)
						}
						e.psp_play_session(mut host, mut session)!
						if host.headless || e.quit {
							return
						}
						e.set_canvas(session.windows.screen)!
						clock = GameClock{}
						session.close_oneshot(id)
						window = none
					}
					.exit {
						session.close_oneshot(id)
						window = none
						host.audio.stop()
					}
					.close_start {
						session.windows.timer_active = true
						host.play_sfx('menu_decision', 100, 100)!
						host.fade_song(0.5)
					}
					.close_exit, .close_memory {
						host.play_sfx('menu_decision', 100, 100)!
						host.fade_song(0.5)
					}
					.settings {
						session.game_settings = OneshotSettingsMenu{
							state: .opening
						}
						host.play_sfx('menu_decision', 100, 100)!
					}
					.cursor {
						host.play_sfx('menu_cursor', 100, 100)!
					}
					else {}
				}
			}
		} else {
			if session.tick_desktop(input, mut host)! {
				window = session.open_oneshot()!
				if session.has_save() {
					e.psp_play_session(mut host, mut session)!
					if host.headless || e.quit {
						return
					}
					if id := window {
						session.close_oneshot(id)
					}
					window = none
					clock = GameClock{}
					continue
				}
				session.desktop.in_solstice = false
				session.windows.reset_timer()
				title.open(session.world.flags.is_flag_set(160, session.world.flag_context), session.world.flags.is_flag_set(152,
					session.world.flag_context))
				host.play_song('MyBurdenIsLight', 100, 100)!
			}
			if session.shutdown_ticks >= 120 {
				e.quit = true
			}
		}
		session.windows.tick()
		if session.restart_ticks >= 120 && window == none {
			e.restart_wme_language(mut host, mut session)!
			clock = GameClock{}
			continue
		}
		host.tick_song_fade()
		if host.headless {
			continue
		}
		session.tick_twm_cursor(input.pointer, mut host)!
		if perf_enabled {
			C.psp_perf_after_update()
		}
		if window != none {
			e.draw_oneshot_frame(mut host, session, title)!
		} else {
			e.clear(core.black)
			e.draw_desktop_frame(mut host, session, GameTexture{})!
		}
		e.draw_save_indicator(mut host.assets, session.master_save, 1) or { eprintln('save indicator: ${err}') }
		if perf_enabled {
			C.psp_perf_after_draw()
		}
		e.present()
		if perf_enabled {
			if window != none {
				C.psp_perf_region(0)
				C.psp_perf_after_present(0, if session.oneshot.window.maximized { 0 } else { 1 })
			} else {
				C.psp_perf_region(1)
				C.psp_perf_after_present(0, 0)
			}
		}
		host.assets.trim_shaded()
		clock.wait()
	}
}
