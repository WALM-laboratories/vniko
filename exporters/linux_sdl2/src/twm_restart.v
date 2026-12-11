module main

import core.gamescript

// WindowManager.ShowLanguageSelect: 120 ticks from 128 to opaque, then restart
// at BREAK_BEFORE_CONSOLE, not at the partner logos or WALM movie.
fn (mut e Exporter) restart_wme_language(mut host WmeBootHost, mut s GameSession) ! {
	lang := s.restart_language
	s.restart_ticks = 0
	s.restart_language = ''
	mut next := gamescript.LanguageManager{
		languages: host.locale.languages.clone()
	}
	next.set_language(lang)!
	load_language_catalogs(host.wd, mut next)!
	host.assets.configure_fonts(next.current)!
	host.locale = next
	s.locale = next
	if !host.headless && !s.read_only_profile {
		s.write_profile_file(next.save_request()) or {
			eprintln('TWM language save: ${err}')
		}
	}
	host.play_song('', 100, 100)!
	host.play_bgs(gamescript.AudioFile{})
	s.desktop_views.clear()
	s.windows.windows.clear()
	s.windows.pending_removal.clear()
	s.windows.previous_active.clear()
	s.windows.restore_available = false
	s.taskbar.entries.clear()
	s.dragged_file = none
	s.delete_window = 0
	s.controls_dialog = ControlsDialog{}
	s.twm_picker = TwmSettingsPicker{}
	s.desktop_niko = none
	s.twm_toasts = gamescript.ToastManager{}
	s.twm_hide_ui = false
	host.texture_index = 0
	host.scan_sounds()!
	host.restarting = true
	defer { host.restarting = false }
	languages := next.languages.map(it.lang_code)
	mut boot := gamescript.BootManager{
		languages:        languages
		language_index:   languages.index(lang)
		language_present: true
		bios:             load_bios(host.wd, lang)!
	}
	boot.restart()
	mut clock := GameClock{}
	for !e.quit && !boot.complete() {
		s.master_save.tick()
		input := e.read_frame_input(false)
		s.logical.tick(input.logical_frame(false))
		commands := boot.tick(gamescript.BootInput{
			confirm:          s.logical.is_pressed(.ok)
			cancel:           s.logical.is_pressed(.cancel)
			click:            input.pointer.clicked
			left:             s.logical.is_pressed(.left)
			right:            s.logical.is_pressed(.right)
			sound_count:      host.sounds.len
			next_sound:       host.sounds[host.sound_index] or { '' }
			next_texture:     host.texture_queue[host.texture_index] or { '' }
			all_assets_ready: host.sound_index == host.sounds.len
				&& host.texture_index == host.texture_queue.len
		})!
		for command in commands {
			host.handle(command, mut boot, mut s)!
		}
		host.tick_song_fade()
		e.draw_wme_boot(boot, mut host, s)!
		e.draw_save_indicator(mut host.assets, s.master_save, if boot.step == .complete { 1 } else { 2 }) or { eprintln('save indicator: ${err}') }
		e.present()
		host.assets.trim_shaded()
		clock.wait()
	}
	s.logical = gamescript.LogicalInput{}
	s.sync_control_runtime()
}
