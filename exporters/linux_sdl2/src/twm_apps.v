module main

import core
import core.gamescript
import os
import x.json2

struct ContactCatalog {
	profiles []gamescript.CharProfileInfo
}

// Newtonsoft accepts quoted booleans in this catalog. Normalize only these
// three known metadata fields; retain all other strings unchanged.
fn read_contact_catalog(wd string) ![]gamescript.CharProfileInfo {
	mut source := os.read_file(os.join_path(wd, 'game/gamedata',
		gamescript.character_profile_metadata_path))!
	source = core.jsonutil_strip_trailing_commas(source)
	for key in ['singleSprite', 'walkAnimation', 'textDropShadow'] {
		for value in ['true', 'false'] {
			source = source.replace('"${key}": "${value}"', '"${key}": ${value}')
		}
	}
	catalog := json2.decode[ContactCatalog](source)!
	return catalog.profiles
}

struct TwmJukeboxControls {
mut:
	speed  gamescript.SliderControl
	volume gamescript.SliderControl
}

fn new_jukebox_controls(j gamescript.JukeboxWindow) TwmJukeboxControls {
	mut speed := gamescript.new_slider_control('musicbox_playback_speed_slider_label', 50, 150, gamescript.Vec2{6, 144},
		151, true, false)
	mut volume := gamescript.new_slider_control('musicbox_volume_slider_label', 0, 100, gamescript.Vec2{163, 144},
		151, true, false)
	speed.increment = 5
	volume.increment = 5
	speed.suffix = '%'
	volume.suffix = '%'
	speed.value = j.speed
	volume.value = j.volume
	return TwmJukeboxControls{
		speed:  speed
		volume: volume
	}
}

fn (mut s GameSession) open_jukebox(mut host WmeBootHost) ! {
	if s.oneshot_id != 0 {
		s.delete_window = -1
		s.delete_message = 'error_launch_musicbox_oneshot_open'
		s.delete_confirm = false
		return
	}
	catalog := read_game_data[gamescript.MusicTrackMetadata](host.wd, 'music/tracklist.json')!
	glitched := s.desktop.in_solstice && s.rng.next_int(16) == 15
	j := gamescript.new_jukebox_window(catalog.tracklist, s.unlocks.tracks, s.jukebox_last_track,
		glitched)
	id := s.windows.add_window(.jukebox, '', j.window)!
	if id !in s.desktop_views {
		s.desktop_views[id] = TwmWindowView{
			jukebox:          j
			jukebox_controls: new_jukebox_controls(j)
		}
		s.taskbar.add_window(id)
	}
}

fn (mut s GameSession) open_contacts(mut host WmeBootHost) ! {
	catalog := read_contact_catalog(host.wd)!
	mut c := gamescript.new_contacts_window(catalog, s.unlocks.profiles)
	c.window.content_size = gamescript.Vec2{424, 276}
	refresh_contact_text(mut c, host.locale, host.assets.fonts)
	id := s.windows.add_window(.contacts, '', c.window)!
	if id !in s.desktop_views {
		s.desktop_views[id] = TwmWindowView{
			contacts: c
		}
		s.taskbar.add_window(id)
	}
}

fn refresh_contact_text(mut c gamescript.ContactsWindow, locale gamescript.LanguageManager, fonts GameFonts) {
	profile := c.current() or { return }
	text := locale.get('contact', profile.unlock_id + ':infoText', profile.info_text)
	mut lines := fonts.wrap_twm(text, .os, 2, c.textbox.wrap_width(false))
	if lines.len > c.textbox.visible_count() {
		lines = fonts.wrap_twm(text, .os, 2, c.textbox.wrap_width(true))
	}
	c.textbox.set_lines(lines)
}

fn (mut s GameSession) tick_jukebox_controls(mut j gamescript.JukeboxWindow, mut c TwmJukeboxControls, w gamescript.TWMWindow, pointer gamescript.PointerInput, over bool) {
	p := w.content_origin()
	if j.tracks.len == 0 { return }
	chooser := gamescript.Rect{p.x + 6, p.y + 122, 308, 16}
	if over && pointer.clicked && twm_arrow_hit(chooser, pointer.position) {
		mut index := 0
		for i, t in j.tracks {
			if t.track_id == j.selected {
				index = i
				break
			}
		}
		index = (index + j.tracks.len + if pointer.position.x < chooser.x + 16 { -1 } else { 1 }) % j.tracks.len
		j.select(j.tracks[index].track_id)
		s.jukebox_last_track = j.selected
		c.speed.value = j.speed
	}
	speed := c.speed.tick(p, pointer, over)
	if speed.changed { j.set_speed(speed.value) }
	volume := c.volume.tick(p, pointer, over)
	if volume.changed { j.set_volume(volume.value) }
	if over && pointer.clicked {
		for i in 0 .. 3 {
			if (gamescript.Rect{p.x + 106 + i * 38, p.y + 182, 32, 32}).is_vec2_in_rect(pointer.position) {
				match i {
					0 { j.stop() }
					1 { j.toggle_play(mut s.rng) }
					2 { j.restart(mut s.rng) }
					else {}
				}
			}
		}
	}
}

fn (mut s GameSession) tick_twm_apps(mut host WmeBootHost) ! {
	for id, mut view in s.desktop_views {
		if mut j := view.jukebox {
			j.tick(mut s.rng)!
			for request in j.take_audio() {
				match request.action {
					.play { host.play_song(request.track, int(request.volume * 100),
							int(request.pitch * 100))! }
					.stop { host.play_song('', 100, 100)! }
					.pause { host.audio.pause_song() }
					.resume { host.audio.resume_song() }
					.update_parameters {
						host.update_song_parameters(request.track, int(request.volume * 100),
							int(request.pitch * 100))
					}
				}
			}
			view.jukebox = j
		}
		if mut c := view.contacts {
			c.tick_animation()
			view.contacts = c
		}
		s.desktop_views[id] = view
	}
	if mut n := s.desktop_niko {
		n.tick(s.windows.screen.y)
		s.desktop_niko = if n.active { ?gamescript.TWMNiko(n) } else { none }
	}
}

fn (e Exporter) twm_app_sprite(mut assets GameAssets, asset string, p gamescript.Vec2, src gamescript.Rect, scale int, color core.Color, blend int) ! {
	tex := assets.load(asset)!
	r := if src.w == 0 || src.h == 0 { gamescript.Rect{0, 0, tex.w, tex.h} } else { src }
	C.SDL_SetTextureBlendMode(tex.texture, blend)
	C.SDL_SetTextureAlphaMod(tex.texture, color.a)
	C.SDL_SetTextureColorMod(tex.texture, color.r, color.g, color.b)
	from := SdlRect{r.x, r.y, r.w, r.h}
	to := SdlRect{p.x, p.y, r.w * scale, r.h * scale}
	C.SDL_RenderCopy(e.renderer, tex.texture, voidptr(&from), voidptr(&to))
}

fn (e Exporter) draw_jukebox(mut assets GameAssets, j gamescript.JukeboxWindow, c TwmJukeboxControls, p gamescript.Vec2, locale gamescript.LanguageManager, theme gamescript.TwmTheme) ! {
	base := 'the_world_machine/jukebox/'
	e.twm_app_sprite(mut assets, base + 'grammaphone${j.gram_frame() + 1}', p +
		gamescript.Vec2{110, 0}, gamescript.Rect{0, 0, 50, 50}, 2, core.white,
		C.SDL_BLENDMODE_BLEND)!
	if !j.glitched {
		asset := match j.niko_state {
			.sleep { 'niko_sleep' }
			.jamming { 'niko_jam' }
			else { 'niko_stand' }
		}

		e.twm_app_sprite(mut assets, base + asset, p + gamescript.Vec2{190, 0}, gamescript.Rect{50 * j.niko_frame, 0, 50, 50},
			2, core.white, C.SDL_BLENDMODE_BLEND)!
		e.twm_app_sprite(mut assets, base + 'small_sun', p + gamescript.Vec2{70, 64}, gamescript.Rect{0, 0, 18, 18},
			2, core.white, C.SDL_BLENDMODE_BLEND)!
	}
	paint := FontPaint{
		...twm_font
		color: twm_color(theme.primary, 255)
	}
	assets.fonts.draw_centered(e.renderer, locale.twm_text('musicbox_current_track_chooser_label'),

		p.x + 160, p.y + 108, paint)
	mut label := ''
	for track in j.tracks {
		if track.track_id == j.selected {
			label = locale.get('music', track.track_id, track.display_name)
			break
		}
	}
	e.draw_twm_setting_button(mut assets, gamescript.Rect{p.x + 6, p.y + 122, 308, 16}, label,
		true, theme)!
	e.draw_twm_slider(mut assets, c.speed, p, locale, theme)!
	e.draw_twm_slider(mut assets, c.volume, p, locale, theme)!
	for i, name in ['stop', if j.playing && !j.paused {
		'pause'
	} else {
		'play'
	}, 'restart_track'] {
		e.draw_twm_small_icon_color(mut assets, name, p + gamescript.Vec2{106 + i * 38, 182}, twm_color(theme.primary,
			255))!
	}
	for note in j.notes.draw_state(p) {
		e.twm_app_sprite(mut assets, note.asset, note.position, note.source, 1, twm_color(note.color,
			note.color.a), C.SDL_BLENDMODE_BLEND)!
	}
}

fn (e Exporter) draw_contacts(mut assets GameAssets, c gamescript.ContactsWindow, p gamescript.Vec2, locale gamescript.LanguageManager, theme gamescript.TwmTheme, desktop_theme gamescript.TwmTheme) ! {
	profile := c.current() or { return }
	e.twm_app_sprite(mut assets, 'the_world_machine/portraits/' + profile.bg_image, p, gamescript.Rect{},
		1, core.white, C.SDL_BLENDMODE_BLEND)!
	// ContactsWindow.cs: borderless chooser, game font and independent arrows.
	chooser := gamescript.contacts_chooser_area
	for i, name in ['arrow_left', 'arrow_right'] {
		pos := p + chooser.xy() + gamescript.Vec2{i * (chooser.w - 16), 0}
		area := gamescript.Rect{pos.x, pos.y, 16, 16}
		color := if area.is_vec2_in_rect(assets.ui_pointer) { theme.primary_variant } else { theme.primary }
		if profile.text_drop_shadow {
			e.draw_twm_small_icon_color(mut assets, name, pos + gamescript.Vec2{1, 1}, twm_color(theme.background, 255))!
		}
		e.draw_twm_small_icon_color(mut assets, name, pos, twm_color(color, 255))!
	}
	title := locale.get('contact', profile.unlock_id + ':title', profile.title)
	title_paint := FontPaint{role: .game, scale: 1, color: twm_color(theme.primary, 255)}
	if profile.text_drop_shadow {
		assets.fonts.draw_centered(e.renderer, title, p.x + chooser.x + chooser.w / 2 + 1, p.y + chooser.y - 1, FontPaint{
			...title_paint
			color: twm_color(theme.background, 255)
		})
	}
	assets.fonts.draw_centered(e.renderer, title, p.x + chooser.x + chooser.w / 2, p.y + chooser.y - 2, title_paint)
	paint := FontPaint{
		...twm_font
		color: twm_color(theme.primary, 255)
	}
	subtitle := locale.get('contact', profile.unlock_id + ':subtitle', profile.subtitle)
	if profile.text_drop_shadow { assets.fonts.draw(e.renderer, subtitle, p.x + 3, p.y + 33, FontPaint{
			...paint
			color: twm_color(desktop_theme.background, 255)
		}) }
	assets.fonts.draw(e.renderer, subtitle, p.x + 2, p.y + 32, paint)
	face := c.face_asset()
	if face != '' {
		area := gamescript.contacts_face_area
		box := gamescript.Rect{p.x + area.x, p.y + area.y, area.w, area.h}
		color := if box.is_vec2_in_rect(assets.ui_pointer) { theme.primary_variant } else { theme.primary }
		e.fill_twm_rect(box.shrink(-2), twm_color(color, 255))
		e.fill_twm_rect(box, twm_color(theme.background, 255))
		e.twm_app_sprite(mut assets, face, box.xy(), gamescript.Rect{0, 0, 48, 48},
			1, core.white, C.SDL_BLENDMODE_BLEND)!
	}
	tex := assets.load('npc/' + profile.walksprite_id)!
	size := gamescript.Vec2{tex.w, tex.h}
	for sprite in c.walk_sprites(size) {
		e.twm_app_sprite(mut assets, sprite.asset, p + sprite.position, sprite.source, 1,
			core.white, C.SDL_BLENDMODE_BLEND)!
	}
	// Textbox.cs: black backing (179 alpha), white direct OS text, y offset -5.
	area := c.textbox.area
	e.fill_twm_rect(gamescript.Rect{p.x + area.x, p.y + area.y, area.w, area.h}.shrink(1), core.Color{0, 0, 0, 179})
	for i, line in c.textbox.visible_lines() {
		assets.fonts.draw(e.renderer, line, p.x + area.x + c.textbox.margin,
			p.y + area.y + c.textbox.margin - 5 + i * c.textbox.row_height, FontPaint{
			...twm_font
			color: core.white
			raw_os: true
		})
	}
	e.draw_twm_slider(mut assets, c.textbox.slider, p, locale, theme)!
}

fn (e Exporter) draw_desktop_niko(mut assets GameAssets, n gamescript.TWMNiko) ! {
	for sprite in n.draw() {
		// Model coordinates for the light map are in physical 2x pixels.
		if sprite.blend == .additive {
			tex := assets.load(sprite.asset)!
			draw_game_texture(e.renderer, tex, SdlRect{0, 0, tex.w, tex.h}, SdlRect{n.pos.x, n.pos.y, tex.w / 2, tex.h / 2},
				255, C.SDL_BLENDMODE_ADD, 255)
		} else {
			e.twm_app_sprite(mut assets, sprite.asset, n.pos, gamescript.Rect{}, 1, core.white,
				C.SDL_BLENDMODE_BLEND)!
		}
	}
}

// SoundManager.PlaySong unlocks the track independent of audio availability.
fn (mut s GameSession) sync_song_unlock(host WmeBootHost) {
	name := host.song.name
	if name !in s.track_ids || !s.unlocks.unlock(.track, name) { return }
	for notice in s.unlocks.take_notices() {
		gamescript.apply_unlock_filesystem(notice, mut s.world.filesystem) or {
			eprintln('unlock filesystem: ${err}')
		}
		s.queue_twm_unlock_toast(notice, host.locale)
	}
	s.desktop_changed = true
}
