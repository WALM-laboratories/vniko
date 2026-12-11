module main

import core.gamescript
import math
import os
import rand
import time

struct GameRandom {}

fn (mut r GameRandom) next_int(upper_exclusive int) int {
	return rand.intn(upper_exclusive) or { 0 }
}

fn (mut r GameRandom) next_unit() f32 {
	return rand.f32()
}

fn (mut e Exporter) play_game(mut host WmeBootHost, mut session GameSession) ! {
	session.load_map(1, 17, 17, .none, mut host)!
	mut clock := GameClock{}
	mut ticks := 0
	mut last_drawn_map := 0
	mut perf := GamePerf{enabled: !host.headless && os.getenv('ONESHOT_PERF_TRACE') == '1'}
	for !e.quit && !session.closed {
		session.master_save.tick()
		if perf.enabled { perf.begin_frame() }
		if !host.headless {
			canvas := e.desktop_canvas(session.layout)!
			e.set_canvas(canvas)!
			session.resize_desktop(canvas)!
			session.refresh_desktop()!
		}
		input := if host.headless {
			session.probe_input(ticks)
		} else {
			e.input_mapping = session.controls_mapping
			e.capture_controls = session.controls_dialog.owner != 0
				&& !session.controls_dialog.reset
			e.read_frame_input(true)
		}
		if e.quit {
			break
		}
		if !host.headless {
			session.logical.tick(input.logical_frame(true))
			session.tick_desktop(input, mut host)!
		}
		session.tick_game(input, mut host)!
		if vibration := session.pending_vibration {
			if !host.headless && e.native_controls.controller != 0 {
				strength := u16(math.clamp(vibration.strength, 0, 1) * 65535)
				// Optional hardware feature. A controller without rumble must not stop the game.
				C.SDL_GameControllerRumble(e.native_controls.controller, strength, strength, u32(vibration.frames * 1000 / 60))
			}
			session.pending_vibration = none
		}
		ticks++
		if host.headless {
			if session.restored {
				tile := session.world.player_tile()
				println('game: ticks=${ticks} resume map=${session.world.tilemap.map_id} player=${tile.x},${tile.y}')
				return
			}
			if session.world.tilemap.map_id == 2 && session.main_runner == none
				&& session.world.variables.get_variable(3) == 2 {
				tile := session.world.player_tile()
				if tile.x != 16 || tile.y != 17
					|| session.world.player.entity.graphic.character_name != 'niko' {
					return error('unexpected Start state: player=${tile} sheet=${session.world.player.entity.graphic.character_name}')
				}
				println('game: ticks=${ticks} intro_done map=2 player=${tile.x},${tile.y} sheet=niko')
				return
			}
			if ticks >= 6000 {
				return error('headless game did not finish the Start intro within ${ticks} ticks')
			}
		} else {
			session.tick_twm_cursor(input.pointer, mut host)!
			if perf.enabled { perf.after_update() }
			e.draw_oneshot_frame(mut host, session, none)!
			e.draw_save_indicator(mut host.assets, session.master_save, 1) or { eprintln('save indicator: ${err}') }
			if perf.enabled { perf.after_draw() }
			e.present()
			host.assets.trim_shaded()
			if perf.enabled { perf.after_present(session.world.tilemap.map_id, host.assets) }
			map_id := session.world.tilemap.map_id
			if last_drawn_map != map_id {
				println('game: first_frame map=${map_id}')
				last_drawn_map = map_id
			}
			clock.wait()
		}
	}
}

fn (mut s GameSession) tick_game(input FrameInput, mut host WmeBootHost) ! {
	s.world.frame_count++
	if host.headless {
		s.logical.tick(input.logical_frame(true))
	} else if s.windows.keyboard_focused_id() != s.oneshot_id || s.delete_window != 0
		|| s.controls_dialog.owner != 0 || s.twm_picker.kind != .none {
		// Clear game actions when another desktop window owns keyboard focus.
		s.logical.move_stick = gamescript.Vec2{}
		for button in [gamescript.LogicalButton.main_menu, .ok, .cancel, .up, .down, .left, .right,
			.inventory, .run, .mash_text] {
			s.logical.pressed[int(button)] = false
			s.logical.held[int(button)] = false
		}
	}
	if s.world.frame_count % 120 == 0 && os.getenv('ONESHOT_EVENT_TRACE') == '1' {
		// Include locks outside EventRunner too, such as an open modal or
		// another focused desktop window. Never clear flags to unstick a save.
		tile := s.world.player_tile()
		flag11 := s.world.flags.is_flag_set(11, s.world.flag_context)
		forced := s.world.player.entity.state.move_route_forcing
		eprintln('game state: map=${s.world.tilemap.map_id} tile=${tile.x},${tile.y} flag11=${flag11} forced=${forced} route=${s.world.player.entity.state.move_route_index} transition=${s.transition} dialog=${s.dialog.kind} modal=${s.oneshot.window.modal_open} menu=${s.game_menu_open()} focus=${s.windows.focused_id()}/${s.oneshot_id} queued=${s.queued_common} main=${s.main_runner != none}')
		if runner := s.main_runner {
			eprintln('event state: id=${runner.data.event_id} page=${runner.data.event_page_number} command=${runner.data.command_index} wait=${runner.data.wait_timer} ui=${runner.waiting_ui} child=${runner.child != none} mapwait=${runner.data.wait_for_map_transition}')
		}
	}
	if os.getenv('ONESHOT_GLEN_TRACE') == '1' && s.world.frame_count % 30 == 0 {
		m := s.world.tilemap
		p := s.world.player.entity
		tone := m.visual.draw_tone(m.ambient)
		eprintln('glen frame=${s.world.frame_count} map=${m.map_id} size=${m.size.x},${m.size.y} pos=${p.state.pos.x},${p.state.pos.y} tile=${s.world.player_tile()} cam=${m.camera} scroll=${m.scroll} tone=${tone} screen=${m.visual.screen_tone} ambient=${m.ambient} bulb=${m.visual.bulb_timer} sheet=${p.graphic.character_name} dir=${p.state.direction} forced=${p.state.move_route_forcing} route=${p.state.move_route_index} target=${p.state.move_target} flags11/22/112=${s.world.flags.is_flag_set(11, s.world.flag_context)}/${s.world.flags.is_flag_set(22, s.world.flag_context)}/${s.world.flags.is_flag_set(112, s.world.flag_context)} layers=${s.loaded.layers.len} fade=${s.transition}')
		for picture in s.pictures.save_data() {
			eprintln('glen picture id=${picture.id} name=${picture.name} opacity=${picture.opacity}')
		}
		if runner := s.main_runner {
			eprintln('glen event=${runner.data.event_id} page=${runner.data.event_page_number} cmd=${runner.data.command_index} wait=${runner.data.wait_timer} dialog=${s.dialog.kind}')
		}
	}
	s.windows.tick()
	if input.quit_game || s.game_close_requested {
		s.game_close_requested = false
		match s.oneshot.close_action(false, s.main_runner != none) {
			.common_event_35 { s.queued_common = 35 }
			.cutscene_modal { host.play_sfx('menu_buzzer', 100, 100)! }
			else {}
		}
	}
	// A child modal pauses the game phases, but its response must still reach the waiting event.
	if s.dialog.kind == 'modal' {
		if s.delete_window == 0 && s.twm_picker.kind == .none && s.controls_dialog.owner == 0
			&& (host.headless || s.windows.keyboard_focused_id() == s.oneshot_id) {
			ui := s.tick_dialog(mut host)!
			if ui.ui_done {
				if mut runner := s.main_runner { s.run_main(mut runner, true, ui, mut host)! }
			}
		}
		host.tick_song_fade()
		host.tick_bgs_fade()
		return
	}
	phases := s.oneshot.frame_begin(false, s.delete_window != 0, false, mut s.saves)
	for phase in phases {
		match phase {
			.menus {
				s.tick_game_menus(mut host)!
			}
			.selected_item {
				s.inventory.update_selected_icon(s.world.variables.get_variable(1))
			}
			.glitch { s.glitch.tick(mut s.rng) }
			.film {
				if i := s.oneshot_window_index() { s.world.film.update(s.windows.windows[i].window.position, s.windows.screen) }
			}
			.window_shake {
				if pos := s.window_shake.update(mut s.rng) {
					if i := s.oneshot_window_index() {
						s.windows.windows[i].window.position = pos
						s.oneshot.window = s.windows.windows[i].window
					}
				}
			}
			.fullscreen_border {
				s.fullscreen_border.tick(s.world.tilemap.map_id)
			}
			.tilemap {
				s.tick_game_map(mut host)!
				s.tick_collectibles(input.pointer, mut host)!
			}
			.event_runners {
				s.tick_runners(mut host)!
			}
			.pictures {
				s.pictures.update()
				s.sync_gallery_unlocks(mut host)!
			}
			.flash {
				s.flash.update()
			}
			else {}
		}
	}
	host.tick_song_fade()
	host.tick_bgs_fade()
	s.sync_song_unlock(host)
}

fn (mut s GameSession) tick_game_map(mut host WmeBootHost) ! {
	s.world.tick_footprints()
	s.world.tick_footsplashes()
	cam_delta := s.world.tilemap.camera - s.particle_previous_camera
	s.particle_previous_camera = s.world.tilemap.camera
	for mut particle in s.loaded.particles {
		particle.update(cam_delta)
	}
	if s.transition > 0 {
		s.transition--
	}
	if s.scroll_left > 0 {
		s.world.tilemap.scroll = s.world.tilemap.scroll + s.scroll_velocity
		s.scroll_left -= math.abs(s.scroll_velocity.x) + math.abs(s.scroll_velocity.y)
	}
	s.world.tilemap.visual.tick(s.world.items[1])
	s.world.tilemap.shake_offset = s.world.tilemap.visual.shake_offset
	map_id := s.world.tilemap.map_id
	ids := s.loaded.event_ids.clone()
	for id in ids {
		mut actor := s.world.entities[id] or { continue }
		actor.refresh_page(s.world)!
		if actor.state.active {
			actor.tick_character_aberration(s.world.flags.is_flag_set(160, s.world.flag_context), mut s.rng)
			if actor.trigger == 3 && actor.commands.len > 0 && s.main_runner == none
				&& s.transition == 0 {
				mut runner := gamescript.new_event_runner(actor.commands, id,
					actor.state.current_page_index, id)
				s.world.entities[id] = actor
				s.run_main(mut runner, false, gamescript.EventInput{}, mut host)!
				if s.world.tilemap.map_id != map_id {
					return
				}
				actor = s.world.entities[id] or { continue }
			}
			s.sync_route_trigger()
			if actor.state.move_route_forcing {
				// Keep forced route startup semantics used by the existing scheduler.
				actor.tick_route(mut s.world, mut s.rng)!
				actor.tick_motion()
			} else {
				// CommonUpdate advances frame/stop timers before autonomous routes.
				actor.tick_motion()
				if actor.move_type in [1, 2, 3] { actor.tick_route(mut s.world, mut s.rng)! }
			}
		}
		s.world.resolve_actor_collisions(mut actor, ids)!
		s.world.entities[id] = actor
	}
	s.world.player.entity.tick_character_aberration(s.world.flags.is_flag_set(160, s.world.flag_context), mut s.rng)
	s.tick_player(mut host)!
	s.world.tick_followers()
	// Movement routes can emit sound even when no EventRunner is running.
	mut pending := []gamescript.GameEffect{}
	for effect in s.world.effects {
		if effect.kind == 'audio' && effect.code == 250 {
			host.apply_game_audio(effect)!
		} else {
			pending << effect
		}
	}
	s.world.effects = pending
	s.tick_moodbubbles()
	s.update_camera()
	for mut set in s.loaded.sets {
		set.tick()
	}
	if mut fog := s.loaded.fog {
		fog.update()
		s.loaded.fog = fog
	}
	if mut panorama := s.loaded.panorama {
		panorama.tick()
		s.loaded.panorama = panorama
	}
}

fn (mut s GameSession) sync_route_trigger() {
	s.world.main_triggering_entity_id = if runner := s.main_runner {
		runner.data.triggering_entity_id
	} else {
		-1
	}
}

fn (mut s GameSession) tick_player(mut host WmeBootHost) ! {
	s.sync_route_trigger()
	if s.world.player.entity.state.move_route_forcing {
		mut player := s.world.player.entity
		player.tick_route(mut s.world, mut s.rng)!
		player.tick_motion()
		s.world.resolve_actor_collisions(mut player, s.loaded.event_ids)!
		s.world.player.entity = player
		return
	}
	if s.main_runner == none && s.transition == 0 && !s.game_menu_open() {
		if actor := s.world.check_player_interaction(s.loaded.event_ids, s.logical.is_pressed(.ok)) {
			mut runner := gamescript.new_event_runner(actor.commands, actor.state.id,
				actor.state.current_page_index, actor.state.id)
			s.run_main(mut runner, false, gamescript.EventInput{}, mut host)!
			s.world.player.entity.state.vel = gamescript.Vec2{}
			return
		}
	}
	step := s.world.move_player(gamescript.PlayerInput{
		stick:          s.logical.move_stick
		up:             s.logical.is_held(.up)
		down:           s.logical.is_held(.down)
		left:           s.logical.is_held(.left)
		right:          s.logical.is_held(.right)
		run:            s.logical.is_held(.run)
		default_run:    s.saves.settings.default_movement_run
		in_script:      s.main_runner != none
		map_transition: s.transition > 0
		menu_open:      s.game_menu_open()
	}, s.loaded.event_ids, mut s.rng)!
	host.play_sfx(step.name, step.volume, step.pitch)!
}

fn (mut s GameSession) run_main(mut runner gamescript.EventRunner, done bool, ui gamescript.EventInput, mut host WmeBootHost) ! {
	s.main_runner = none
	s.run_event(mut runner, gamescript.EventInput{
		...ui
		ui_done: done
	}, mut host, true)!
	if !s.closed && s.main_runner == none && !runner.finished() {
		s.main_runner = runner
	}
}

fn (mut s GameSession) tick_runners(mut host WmeBootHost) ! {
	// TileMapManager.UpdateCommonEvents (C#): trigger=1 runs as the main
	// event when idle, trigger=2 runs in parallel while its switch is on.
	// In particular flag 11 locks player input until common event 9 completes.
	plan := gamescript.plan_common_events(s.world, s.main_runner == none && s.queued_common <= 0)
	if plan.autorun_id > 0 {
		event := s.world.common_events[plan.autorun_id] or { return error('missing triggered common event ${plan.autorun_id}') }
		s.main_runner = gamescript.new_event_runner(event.list, event.id, -1, -1)
		if os.getenv('ONESHOT_EVENT_TRACE') == '1' {
			eprintln('common autorun: map=${s.world.tilemap.map_id} id=${event.id} switch=${event.switch_id}')
		}
	}
	map_before := s.world.tilemap.map_id
	serial_before := s.transition_serial
	if mut runner := s.main_runner {
		ui := s.tick_dialog(mut host)!
		s.run_main(mut runner, ui.ui_done, ui, mut host)!
	} else if s.queued_common > 0 {
		id := s.queued_common
		s.queued_common = 0
		event := s.world.common_events[id] or { return error('missing common event ${id}') }
		// StartCommonEvent queues the runner; its first Update is next frame.
		s.main_runner = gamescript.new_event_runner(event.list, id, -1, -1)
	}
	// Map loads invalidate old parallel runners. Do not execute the old
	// map's parallel work after a transfer during this update.
	if s.world.tilemap.map_id != map_before || s.transition_serial != serial_before || s.closed { return }
	for id in s.loaded.event_ids {
		actor := s.world.entities[id] or { continue }
		if !actor.state.active || actor.trigger != 4 || actor.commands.len == 0 {
			s.parallel.delete(id)
			continue
		}
		mut runner := s.parallel[id] or {
			gamescript.new_event_runner(actor.commands, id, actor.state.current_page_index, id)
		}
		map_id := s.world.tilemap.map_id
		s.run_event(mut runner, gamescript.EventInput{}, mut host, false)!
		if s.world.tilemap.map_id != map_id || s.transition_serial != serial_before || s.closed {
			return
		}
		if runner.finished() {
			s.parallel.delete(id)
		} else {
			s.parallel[id] = runner
		}
	}
	// Common and map event IDs live in separate namespaces (C# uses +10000).
	for key in s.parallel.keys() {
		if key >= 10000 && key - 10000 !in plan.parallel_ids {
			s.parallel.delete(key)
		}
	}
	for id in plan.parallel_ids {
		event := s.world.common_events[id] or { continue }
		key := 10000 + id
		mut runner := s.parallel[key] or {
			gamescript.new_event_runner(event.list, id, -1, -1)
		}
		s.run_event(mut runner, gamescript.EventInput{}, mut host, false)!
		if s.closed { return }
		if runner.finished() {
			s.parallel.delete(key)
		} else {
			s.parallel[key] = runner
		}
		if s.world.tilemap.map_id != map_before || s.transition_serial != serial_before { return }
	}
}

fn (mut s GameSession) run_event(mut runner gamescript.EventRunner, input gamescript.EventInput, mut host WmeBootHost, main_event bool) ! {
	// Immediate routes such as move_to_this_npc must see the actual main runner,
	// including on its first tick (run_main temporarily clears s.main_runner).
	if main_event {
		s.world.main_triggering_entity_id = runner.data.triggering_entity_id
	} else {
		s.sync_route_trigger()
	}
	map_id := s.world.tilemap.map_id
	buttons := s.logical_frame_pressed()
	trigger := s.world.entities[runner.data.triggering_entity_id] or { gamescript.Entity{} }
	now := time.now()
	if timestamp := s.saves.plight_time_start {
		if start := time.parse_rfc3339(timestamp) {
			s.world.plight_elapsed_minutes = int((now.unix() - start.unix()) / 60)
		} else if local := time.parse_iso8601(timestamp) {
			s.world.plight_elapsed_minutes = int((now.unix() - local.unix()) / 60)
		}
	}
	runner.tick(mut s.world, gamescript.EventInput{
		...input
		transitioning:   s.transition > 0
		scrolling:       s.scroll_left > 0
		button_pressed:  buttons.len > 0
		pressed_buttons: buttons
		condition_input: gamescript.ScriptConditionalInput{
			save_exists:            s.has_save()
			player_tile:            s.world.player_tile()
			player_direction:       s.world.player.entity.state.direction
			ok_pressed:             s.logical.is_pressed(.ok)
			cancel_pressed:         s.logical.is_pressed(.cancel)
			film_cleared:            s.world.film.has_puzzle_been_cleared()
			journal_open:           s.windows.is_open(.journal)
			player_name:            s.saves.player_name
			host_player_name:       os.getenv('USER')
			is_maximized:           s.oneshot.window.maximized
			password_input:         s.dialog.password
			play_time_frame_count:  s.saves.play_time_frame_count
			map_id:                 map_id
			triggering_entity_tile: trigger.current_tile()
			clock:                  gamescript.ScriptClock{
				second:      now.second
				minute:      now.minute
				hour:        now.hour
				day_of_year: now.days_from_unix_epoch() -
					time.days_from_unix_epoch(now.year, 1, 1) + 1
			}
		}
	}, mut s.rng, 4096) or {
		return error('map${map_id} event=${runner.data.event_id} page=${runner.data.event_page_number} command=${runner.data.command_index}: ${err}')
	}
	effects := s.world.effects.clone()
	s.world.effects.clear()
	for effect in effects {
		s.apply_game_effect(effect, mut runner, mut host, main_event) or {
			return error('map${map_id} event=${runner.data.event_id} page=${runner.data.event_page_number} command=${runner.data.command_index} ${effect.kind}/${effect.code} ${effect.args}: ${err}')
		}
	}
}

fn (s GameSession) logical_frame_pressed() []int {
	mut out := []int{}
	for button in [gamescript.LogicalButton.ok, .cancel, .up, .down, .left, .right] {
		if s.logical.is_pressed(button) {
			out << int(button)
		}
	}
	return out
}
