module main

import core.gamescript
import os
import json
import time

fn test_profile_recovery_preserves_generations() {
	dir := os.join_path(os.temp_dir(), 'oneshot-profile-${os.getpid()}-${time.now().unix_nano()}')
	os.mkdir_all(dir)!
	defer { os.rmdir_all(dir) or {} }
	name := 'desktop.dat'
	a := json.encode(gamescript.DesktopSaveData{current_theme: 'purple', current_wallpaper: 'default'})
	b := json.encode(gamescript.DesktopSaveData{current_theme: 'purple', current_wallpaper: 'default', gamma: 110})
	path := os.join_path(dir,name)
	first := os.join_path(dir,gamescript.backup_filename(name,1))
	second := os.join_path(dir,gamescript.backup_filename(name,2))
	write_game_file(dir,gamescript.new_save_request(name,a,true))!
	write_game_file(dir,gamescript.new_save_request(name,b,true))!
	assert os.read_file(first)! == b
	assert os.read_file(second)! == a
	os.write_file(path, 'broken')!
	os.write_file(first, 'broken backup')!
	assert read_profile_data(dir,name,false)! == a
	assert os.read_file(path)! == 'broken'
	assert read_profile_data(dir,name,true)! == a
	assert os.read_file(path)! == a
	assert os.read_file(os.join_path(dir,gamescript.corrupt_filename(name)))! == 'broken'
	assert os.read_file(second)! == a
	write_game_file(dir,gamescript.new_save_request(name,b,true))!
	assert os.read_file(second)! == a
	os.rm(path)!
	assert read_profile_data(dir,name,true)! == b
	os.write_file(path, '')!
	os.write_file(first, '')!
	os.write_file(second, '')!
	read_profile_data(dir,name,true) or {
		assert os.read_file(path)! == ''
		return
	}
	assert false
}

fn test_profile_validation() {
	assert !profile_data_valid('settings.conf','{}')
	assert profile_data_valid('settings.conf',json.encode(gamescript.SettingsSaveData{}))
	assert !profile_data_valid('p-settings.dat','{}')
	assert profile_data_valid('p-settings.dat',json.encode(gamescript.PermaSaveData{perma_flag_data:[u64(0)],perma_var_data:[]int{len:25}}))
	assert !profile_data_valid('fs.dat','{}')
	mut fs := gamescript.TWMFilesystem{}
	fs.create_default_files()
	assert profile_data_valid('fs.dat',json.encode(fs.get_save_data()))
}
