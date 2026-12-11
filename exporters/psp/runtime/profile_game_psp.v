module main

import core.gamescript
import os
import time

fn (p PspProfile) component(directory string, name string, repair bool) !string {
	if p.dir != '' { return p.files[name] }
	return read_profile_data(directory, name, repair)
}

fn (p PspProfile) optional(directory string, name string) !string {
	if p.dir != '' { return p.files[name] }
	return read_optional_game_file(os.join_path(directory, name))
}

fn (s GameSession) psp_checkpoint_exists() bool {
	if s.psp_profile.dir != '' { return gamescript.game_save_name in s.psp_profile.files }
	return os.is_file(os.join_path(s.save_dir, gamescript.game_save_name))
}

fn (s GameSession) psp_game_recovery(name string) !GameSaveRecovery {
	if s.psp_profile.dir == '' || name != gamescript.game_save_name {
		return read_game_save_recovery(s.save_dir, name)
	}
	raw := s.psp_profile.files[name] or { return error('нет ${name}') }
	return GameSaveRecovery{plan: gamescript.SaveRecoveryPlan{source: name, data: raw}, primary: raw}
}

fn (mut s GameSession) psp_write_requests(requests []gamescript.SaveRequest, erase bool, story bool) ! {
	if s.psp_profile.dir == '' {
		if erase {
			path := os.join_path(s.save_dir, gamescript.game_save_name)
			if os.exists(path) { os.rm(path)! }
		}
		for r in requests {
			write_game_file(s.save_dir, r)!
			s.master_save.notify_write()
		}
		return
	}
	mut next := s.psp_profile.files.clone()
	if erase { next.delete(gamescript.game_save_name) }
	for r in requests {
		psp_valid_component(r.file_name, r.data)!
		next[r.file_name] = r.data
	}
	if !story && next == s.psp_profile.files { return }
	bytes := encode_psp_profile(next)!
	for {
		watch := time.new_stopwatch()
		s.psp_profile.publish(bytes) or {
			if !story { return err }
			eprintln('profile: checkpoint: ${err}')
			retry := psp_question('Не удалось сохранить игру. ${err}\nПовторить запись?', false, true)
			if retry < 0 { return err }
			if retry == 1 { continue }
			confirm := psp_question('Выйти на рабочий стол без записи? При следующем входе игра начнётся с последней сохранённой точки или с начала.', true, true)
			if confirm < 0 { return err }
			if confirm == 0 { continue }
			s.psp_abandon = true
			return error('выход без записи')
		}
		if story { println('profile: checkpoint map=${s.world.tilemap.map_id} bytes=${bytes.len} us=${watch.elapsed().microseconds()}') }
		s.master_save.notify_write()
		return
	}
}

fn (mut e Exporter) psp_play_session(mut host WmeBootHost, mut s GameSession) ! {
	e.play_game(mut host, mut s) or {
		if !s.psp_abandon { return err }
		// Drop all changes made by the abandoned runner, including its virtual FS.
		mut restored := GameSession{psp_profile: s.psp_profile, locale: host.locale}
		restored.init_desktop(host.wd, host.save_dir)!
		restored.load_controls(host.save_dir)
		restored.twm_caps = linux_twm_capabilities(host)
		host.bgm_percent = restored.layout.bgm_volume
		host.sfx_percent = restored.layout.sfx_volume
		host.play_song('', 0, 100)!
		host.play_bgs(gamescript.AudioFile{})
		s = restored
	}
}
