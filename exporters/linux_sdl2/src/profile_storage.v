module main

import core.gamescript
import os
import time
import x.json2

#include <unistd.h>
fn C.fsync(fd int) int

fn sync_profile_path(path string) ! {
	mut file := os.open_file(path, 'r')!
	defer { file.close() }
	if C.fsync(file.fd) != 0 { return error('fsync failed: ${path}') }
}

// Sync contents before publishing the new name, then sync the directory entry.
fn durable_profile_write(path string, data string) ! {
	dir := os.dir(path)
	if !os.is_dir(dir) {
		os.mkdir_all(dir)!
		sync_profile_path(os.dir(dir))!
	}
	temp := '${path}.${os.getpid()}.${time.now().unix_nano()}.tmp'
	defer { if os.exists(temp) { os.rm(temp) or {} } }
	os.write_file(temp, data)!
	// os.File.close does not expose fflush/fclose errors in this V version.
	if os.read_file(temp)! != data { return error('incomplete write: ${temp}') }
	sync_profile_path(temp)!
	os.rename(temp, path)!
	sync_profile_path(dir)!
}

fn validate_profile_data(name string, raw string) ! {
	if !raw.trim_space().starts_with('{') { return error('expected JSON object: ${name}') }
	match name {
		'fs.dat' {
			data := gamescript.decode_filesystem_save(raw)!
			mut fs := gamescript.TWMFilesystem{}
			fs.load_save_data(data)!
		}
		'desktop.dat' { gamescript.decode_desktop_save(raw)! }
		'settings.conf' {
			fields := json2.decode[json2.Any](raw)!.as_map()
			if fields.len == 0 { return error('empty settings object') }
			data := json2.decode[gamescript.SettingsSaveData](raw)!
			if int(data.fullscreen_scaling) < 0 || int(data.fullscreen_scaling) > 3 {
				return error('invalid fullscreen scaling')
			}
		}
		'p-settings.dat' {
			data := json2.decode[gamescript.PermaSaveData](raw)!
			if data.perma_flag_data.len < 1 || data.perma_var_data.len != 25 {
				return error('invalid permanent data')
			}
		}
		else {
			if name == gamescript.game_save_name || name.starts_with('debug_save') {
				gamescript.validate_game_save(gamescript.decode_save_data(raw)!)!
			}
		}
	}
}

fn profile_data_valid(name string, raw string) bool {
	validate_profile_data(name, raw) or { return false }
	return true
}

// Preserve a damaged primary and never consume either backup. Read-only
// profiles and startup settings can use a backup without changing any files.
fn read_profile_data(dir string, name string, repair bool) !string {
	path := os.join_path(dir, name)
	exists := os.exists(path)
	primary := if exists { os.read_file(path)! } else { '' }
	if exists && profile_data_valid(name, primary) { return primary }
	mut found := exists
	for slot in 1 .. 3 {
		backup := os.join_path(dir, gamescript.backup_filename(name, slot))
		if !os.exists(backup) { continue }
		found = true
		raw := os.read_file(backup) or { continue }
		if !profile_data_valid(name, raw) { continue }
		if repair {
			if exists {
				if os.read_file(path)! != primary { return error('profile changed during recovery: ${name}') }
				mut damaged := os.join_path(dir, gamescript.corrupt_filename(name))
				if os.exists(damaged) { damaged += '.${time.now().unix_nano()}' }
				durable_profile_write(damaged, primary)!
			} else if os.exists(path) { return error('profile appeared during recovery: ${name}') }
			durable_profile_write(path, raw)!
		}
		eprintln('profile recovery: ${name} from backup ${slot}, repaired=${repair}')
		return raw
	}
	if found { return error('invalid ${name}; no valid backup (files retained)') }
	return ''
}

fn write_game_file(directory string, request gamescript.SaveRequest) ! {
	path := os.join_path(directory, request.file_name)
	if !request.backups_enabled {
		durable_profile_write(path, request.data)!
		return
	}
	name := request.file_name
	validate_profile_data(name, request.data)!
	first := os.join_path(directory, gamescript.backup_filename(name, 1))
	second := os.join_path(directory, gamescript.backup_filename(name, 2))
	// Avoid syncing unchanged desktop snapshots on every story-file event.
	if os.is_file(path) && os.is_file(first) {
		if os.read_file(path)! == request.data && os.read_file(first)! == request.data { return }
	}
	// Preserve the previous valid backup before publishing the next generation.
	// An invalid backup #1 must never overwrite a valid backup #2.
	if os.is_file(first) {
		old := os.read_file(first)!
		if profile_data_valid(name, old) && old != request.data {
			durable_profile_write(second, old)!
		}
	} else if os.is_file(path) {
		old := os.read_file(path)!
		if profile_data_valid(name, old) && old != request.data {
			durable_profile_write(second, old)!
		}
	}
	durable_profile_write(path, request.data)!
	durable_profile_write(first, request.data)!
}
