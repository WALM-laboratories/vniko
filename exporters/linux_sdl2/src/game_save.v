module main

import core.gamescript
import os
import time

// All synchronous profile writes share the global save activity indicator.
// Do not report a failed or skipped write as successful activity.
fn (mut s GameSession) write_profile_file(request gamescript.SaveRequest) ! {
	write_game_file(s.save_dir, request)!
	s.master_save.notify_write()
}

fn (mut s GameSession) save_desktop(headless bool) ! {
	if headless || s.read_only_profile {
		return
	}
	s.unlocks.populate_desktop(mut s.layout)
	s.layout.in_solstice = s.desktop.in_solstice
	s.layout.icon_positions.clear()
	for entry in s.icons.entries {
		s.layout.icon_positions[entry.icon.file.name] = entry.cell
	}
	mut filesystem := gamescript.FilesystemSaveManager{}
	filesystem.write_fs(s.world.filesystem.get_save_data())
	filesystem.write_desktop(s.layout)
	for request in filesystem.take_writes() {
		s.write_profile_file(request)!
	}
}

fn (mut s GameSession) save_game(host WmeBootHost, main_event ?gamescript.EventRunnerData) ! {
	if host.headless {
		return
	}
	if s.read_only_profile {
		eprintln('save: --save-dir profile is read-only')
		return
	}
	data := s.snapshot_game(host, main_event)!
	for request in s.saves.make_write_requests(s.world, data)! {
		s.write_profile_file(request)!
	}
	gamescript.ensure_virtual_save_file(mut s.world.filesystem)!
	s.save_desktop(host.headless)!
}

fn (mut s GameSession) snapshot_game(host WmeBootHost, main_event ?gamescript.EventRunnerData) !gamescript.SaveData {
	player := s.world.player.entity
	tile_size := s.world.tilemap.tile_size
	mut tile := gamescript.TileMapSaveData{
		current_map:            s.world.tilemap.map_id
		player_tile_x:          f32(player.state.pos.x) / (tile_size.x * 256) - 0.5
		player_tile_y:          f32(player.state.pos.y) / (tile_size.y * 256) - 0.5
		player_sheet:           player.graphic.character_name
		player_direction:       player.state.direction
		map_ambient_tone:       s.world.tilemap.ambient
		map_background:         s.world.tilemap.background
		has_firefly_particles: s.loaded.particles.len > 0
		override_step_sounds:   s.world.tilemap.override_steps or { [][]string{} }
		main_event_runner_data: main_event
	}
	for id in s.loaded.event_ids {
		if actor := s.world.entities[id] {
			tile.entity_save_datas << actor.state
		}
	}
	tile.entity_save_datas << player.state
	if panorama := s.loaded.panorama {
		tile.panorama_save_data = panorama.save()
	}
	sound := gamescript.SoundSaveData{
		bg_mname:  host.song.name
		bg_mvol:   f32(host.song.volume) / 100
		bg_mpitch: f32(host.song.pitch) / 100
		bg_sname: host.bgs.name
		bg_svol: f32(host.bgs.volume) / 100
		bg_spitch: f32(host.bgs.pitch) / 100
	}
	mut followers := []gamescript.FollowerType{}
	for id in s.world.followers {
		followers << match id {
			1 { gamescript.FollowerType.niko }
			2 { .alula }
			3 { .rue }
			6 { .plight }
			7 { .cedric }
			8 { .proto }
			else { return error('unknown follower ${id}') }
		}
	}
	s.inventory.sync_from_world(s.world)
	s.saves.plight_brute_force_start_frame = s.world.brute_force_start
	mut data := s.saves.snapshot(s.world, s.pictures, s.inventory, tile, sound, followers)
	data.player_name = s.saves.player_name
	return data
}

struct GameSaveRecovery {
	plan gamescript.SaveRecoveryPlan
	primary string
}

fn read_game_save_recovery(directory string, name string) !GameSaveRecovery {
	primary := os.read_file(os.join_path(directory, name))!
	mut files := {name: primary}
	// Valid primary: do not even inspect backups.
	initial := gamescript.game_save_recovery_plan(name, files)
	if initial.source == name {
		return GameSaveRecovery{plan: initial, primary: primary}
	}
	for slot in 1 .. 3 {
		backup := gamescript.backup_filename(name, slot)
		if !os.is_file(os.join_path(directory, backup)) { continue }
		files[backup] = os.read_file(os.join_path(directory, backup)) or { continue }
	}
	plan := gamescript.game_save_recovery_plan(name, files)
	if plan.use_default {
		return error('invalid ${name}; no valid backup found (original file retained)')
	}
	return GameSaveRecovery{plan: plan, primary: primary}
}

// Unlike C#, keep both the original bytes and the recovery backup. Do not
// consume a backup or overwrite the corrupt file until map restoration worked.
fn repair_recovered_game_save(directory string, name string, recovery GameSaveRecovery) ! {
	if recovery.plan.source == name { return }
	path := os.join_path(directory, name)
	if os.read_file(path)! != recovery.primary {
		return error('save changed during recovery; not overwriting it')
	}
	mut corrupt := gamescript.corrupt_filename(name)
	if os.exists(os.join_path(directory, corrupt)) {
		corrupt = '${corrupt}.${time.now().unix_nano()}'
	}
	write_game_file(directory, gamescript.new_save_request(corrupt, recovery.primary, false))!
	write_game_file(directory, gamescript.new_save_request(name, recovery.plan.data, false))!
}
