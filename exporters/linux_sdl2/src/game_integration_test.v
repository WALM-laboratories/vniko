module main

import core
import core.gamescript
import os
import time

fn test_original_start_can_pick_up_remote_and_resume() {
	wd := os.dir(os.dir(os.dir(@DIR)))
	profile := os.join_path(os.temp_dir(),
		'oneshot-integration-${os.getpid()}-${time.now().unix_nano()}')
	os.mkdir_all(profile) or { panic(err) }
	defer {
		os.rmdir_all(profile) or {}
	}
	os.write_file(os.join_path(profile, 'language.dat'), 'en') or { panic(err) }
	mut exporter := Exporter{
		fs: core.OsFs{
			wd: wd
		}
	}
	mut session := GameSession{}
	exporter.play_wme_boot(profile, true, mut session) or { panic(err) }
	assert session.world.tilemap.map_id == 2
	assert session.world.player_tile() == gamescript.Vec2{16, 17}
	assert session.main_runner == none

	mut host := WmeBootHost{
		wd:       wd
		headless: true
		assets:   GameAssets{
			wd: wd
		}
	}
	host.assets.configure_fonts(session.locale.current)!
	before := session.world.player.entity.state.pos
	session.tick_game(FrameInput{ right: true }, mut host) or { panic(err) }
	assert session.world.player.entity.state.pos.x > before.x

	// Start beside the original remote and use the same interaction and
	// message-box input as the exporter.
	session.world.player.entity.set_tile(gamescript.Vec2{23, 17})
	session.world.player.entity.turn(.down)
	for _ in 0 .. 90 {
		session.tick_game(FrameInput{ confirm: true }, mut host)!
	}
	assert session.main_runner != none
	assert session.dialog.kind == 'special'
	assert session.dialog.special.state == .opened
	session.tick_game(FrameInput{}, mut host)!
	session.tick_game(FrameInput{ confirm: true }, mut host)!
	assert session.dialog.special.state == .closing
	for tick in 0 .. 160 {
		session.tick_game(FrameInput{ confirm: tick % 2 == 0 }, mut host) or { panic(err) }
		if session.world.items[2] && session.main_runner == none {
			break
		}
	}
	assert session.world.items[2]
	assert session.world.flags.is_flag_set(2, session.world.flag_context)
	assert session.main_runner == none
	session.tick_game(FrameInput{ inventory: true }, mut host) or { panic(err) }
	for _ in 0 .. 6 {
		session.tick_game(FrameInput{}, mut host) or { panic(err) }
	}
	assert session.inventory.state == .open
	session.tick_game(FrameInput{ confirm: true }, mut host) or { panic(err) }
	assert session.world.variables.get_variable(1) == 2
	session.tick_game(FrameInput{ cancel: true }, mut host) or { panic(err) }
	for _ in 0 .. 6 {
		session.tick_game(FrameInput{}, mut host) or { panic(err) }
	}
	assert session.inventory.state == .closed
	session.world.player.entity.set_tile(gamescript.Vec2{22, 16})
	session.world.player.entity.turn(.up)
	for tick in 0 .. 160 {
		session.tick_game(FrameInput{ confirm: tick % 2 == 0 }, mut host) or { panic(err) }
		if session.world.flags.is_flag_set(93, session.world.flag_context)
			&& session.main_runner == none {
			break
		}
	}
	assert session.world.flags.is_flag_set(93, session.world.flag_context)

	session.save_game(WmeBootHost{ ...host, headless: false }, none) or { panic(err) }
	mut loaded := GameSession{}
	exporter.play_wme_boot(profile, true, mut loaded) or { panic(err) }
	assert loaded.restored
	assert loaded.world.tilemap.map_id == 2
	assert loaded.world.player.entity.state.pos == session.world.player.entity.state.pos
	assert loaded.world.player.entity.state.direction == .up
	assert loaded.world.items[2]
	assert loaded.world.variables.get_variable(1) == 2
	assert loaded.has_save()
}
