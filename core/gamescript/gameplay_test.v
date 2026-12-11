module gamescript

import json

struct GameplayRandom {}

fn (mut r GameplayRandom) next_int(n int) int {
	return n / 2
}

fn (mut r GameplayRandom) next_unit() f32 {
	return 0.5
}

fn cmd(code int, indent int, args []string) EventCommand {
	return EventCommand{
		code:       code
		indent:     indent
		parameters: args
	}
}

fn test_page_and_forced_movement() {
	mut w := GameWorld{
		map_file: 'Map001'
		tilemap:  new_tile_map(1, Vec2{10, 10}) or { panic(err) }
		player:   new_player(99, 8, 8)
	}
	mut e := new_entity(Event{
		id:    1
		x:     2
		y:     2
		pages: [
			EventPage{
				graphic: EventGraphic{
					direction: 2
					opacity:   255
				}
			},
			EventPage{
				condition:  EventCondition{
					switch1_valid: true
					switch1_id:    50
				}
				graphic:    EventGraphic{
					direction: 6
					opacity:   100
				}
				walk_anime: true
			},
		]
	})
	e.refresh_page(w) or { panic(err) }
	assert e.state.current_page_index == 0
	w.flags.set_flag(50)
	e.refresh_page(w) or { panic(err) }
	assert e.state.current_page_index == 1
	assert e.state.direction == .right
	assert e.graphic.opacity == 100
	e.force_route(MoveRoute{
		list: [MoveCommand{ code: 3 }, MoveCommand{ code: 15, parameters: ['2'] },
			MoveCommand{ code: 0 }]
	})
	mut rng := GameplayRandom{}
	for _ in 0 .. 80 {
		e.tick_motion()
		e.tick_route(mut w, mut rng) or { panic(err) }
	}
	assert e.current_tile().equals(Vec2{3, 2})
	assert !e.state.move_route_forcing
	assert !e.state.moving
	w.tilemap.set_solid(Vec2{4, 2})
	assert !w.passable(e, Vec2{4, 2})
	e.force_route(MoveRoute{
		skippable: true
		list:      [MoveCommand{ code: 3 }, MoveCommand{ code: 0 }]
	})
	for _ in 0 .. 3 {
		e.tick_motion()
		e.tick_route(mut w, mut rng) or { panic(err) }
	}
	assert e.current_tile().equals(Vec2{3, 2})
}

fn test_player_input_and_camera() {
	mut p := new_player(10, 8, 8)
	mut f := new_flag_manager(false)
	p.movement_input(PlayerInput{ down: true, right: true, run: true }, f, FlagContext{})
	assert p.entity.state.vel.x == 362
	assert p.entity.state.vel.y == 362
	f.set_flag(146)
	p.movement_input(PlayerInput{ down: true, right: true }, f, FlagContext{})
	assert p.entity.state.vel.equals(Vec2{256, 0})
	p.movement_input(PlayerInput{ right: true, menu_open: true }, f, FlagContext{})
	assert p.entity.state.vel.equals(Vec2{})
	mut m := new_tile_map(2, Vec2{40, 30}) or { panic(err) }
	m.update_camera(Vec2{1000, 1000}, false, true)
	assert m.camera.equals(Vec2{320, 240})
}

fn test_event_control_and_wait() {
	mut w := GameWorld{}
	mut rng := GameplayRandom{}
	mut r := new_event_runner([cmd(121, 0, ['50', '50', '0']),
		cmd(122, 0, ['1', '1', '0', '0', '4']), cmd(111, 0, ['0', '50', '0']),
		cmd(122, 1, ['1', '1', '1', '0', '3']), cmd(411, 0, []),
		cmd(122, 1, ['1', '1', '0', '0', '999']), cmd(412, 0, []),
		cmd(106, 0, ['2']), cmd(122, 0, ['1', '1', '2', '0', '2']),
		cmd(0, 0, [])], 1, 0, -1)
	r.tick(mut w, EventInput{}, mut rng, 100) or { panic(err) }
	assert w.variables.get_variable(1) == 7
	assert r.data.wait_timer == 4
	for _ in 0 .. 4 {
		r.tick(mut w, EventInput{}, mut rng, 100) or { panic(err) }
	}
	assert w.variables.get_variable(1) == 7
	r.tick(mut w, EventInput{}, mut rng, 100) or { panic(err) }
	assert w.variables.get_variable(1) == 5
	assert r.finished()
}

fn test_choices_and_nested_event_save() {
	mut w := GameWorld{
		common_events: {
			7: CommonEvent{
				id:   7
				list: [cmd(106, 0, ['1']), cmd(122, 0, ['2', '2', '0', '0', '10'])]
			}
		}
	}
	mut rng := GameplayRandom{}
	mut r := new_event_runner([cmd(102, 0, ['["yes","no"]', '0']),
		cmd(402, 0, ['0']), cmd(121, 1, ['80', '80', '0']), cmd(402, 0, ['1']),
		cmd(121, 1, ['81', '81', '0']), cmd(404, 0, []), cmd(117, 0, ['7']),
		cmd(0, 0, [])], 2, 0, -1)
	r.tick(mut w, EventInput{}, mut rng, 100) or { panic(err) }
	assert r.waiting_ui
	assert w.effects[0].kind == 'choices'
	r.tick(mut w, EventInput{ ui_done: true, choice: 1 }, mut rng, 100) or { panic(err) }
	assert w.flags.is_flag_set(81, FlagContext{})
	assert !w.flags.is_flag_set(80, FlagContext{})
	r.tick(mut w, EventInput{}, mut rng, 100) or { panic(err) }
	encoded := json.encode(r.save())
	saved := json.decode(EventRunnerData, encoded) or { panic(err) }
	mut restored := restore_event_runner(saved) or { panic(err) }
	for _ in 0 .. 4 {
		restored.tick(mut w, EventInput{}, mut rng, 100) or { panic(err) }
	}
	assert w.variables.get_variable(2) == 10
	assert restored.finished()
}

fn test_script_puzzles_and_exit() {
	mut w := GameWorld{
		map_file: 'map'
		player:   new_player(10, 24, 40)
		tilemap:  new_tile_map(1, Vec2{40, 40}) or { panic(err) }
	}
	handle_game_script(mut w, 'check_exit 2, 4, x: 1', -1) or { panic(err) }
	assert w.flags.is_flag_set(22, FlagContext{})
	w.entities[1] = new_entity(Event{ id: 1, name: 'pixel test', x: 32, y: 34 })
	handle_game_script(mut w, 'pixel_puzzle_check', -1) or { panic(err) }
	assert !w.flags.is_flag_set(22, FlagContext{})
	w.self_switches.set_self_switch('map', 1, 'A')
	handle_game_script(mut w, 'pixel_puzzle_check', -1) or { panic(err) }
	assert w.flags.is_flag_set(22, FlagContext{})
	handle_game_script(mut w, 'pixel_puzzle_reset', -1) or { panic(err) }
	assert !w.self_switches.is_self_switch_set('map', 1, 'A')
	handle_game_script(mut w, 'Script.start_bruteforce', -1) or { panic(err) }
	w.frame_count = 12345 * 120
	handle_game_script(mut w, 'Script.bruteforce_vars', -1) or { panic(err) }
	assert w.variables.get_variable(26) == 1
	assert w.variables.get_variable(30) == 5
}

fn test_window_drag_modal_timer() {
	mut w := TWMWindow{
		position:     Vec2{10, 10}
		content_size: Vec2{120, 86}
	}
	result := w.update(WindowInput{ mouse: Vec2{30, 20}, clicked: true, held: true })
	assert result.focus
	w.update(WindowInput{ mouse: Vec2{40, 30}, held: true })
	assert w.position.equals(Vec2{20, 20})
	w.attach_modal(Vec2{160, 50}, Vec2{640, 480})
	assert w.modal_open
	w.close_modal(.yes)
	assert w.last_modal_response == .yes
	mut m := new_modal_window(.yes_no, ['one', 'two'], false)
	assert m.button_positions() == [Vec2{20, 32}, Vec2{84, 32}]
	assert !m.respond(.no, true)
	assert m.respond(.yes, true)
	assert timer_display(60 * 3661 + 30, 20, true).text == '001:01:01.500'
}

fn test_original_json_fields() {
	// Synthetic fixture matching field names and numeric enum values from C# declarations.
	data := json.decode(SaveData,
		'{"version":1,"playerName":"Niko","playTimeFrameCount":120,"tileMapSaveData":{"playerDirection":6,"currentMap":5,"entitySaveDatas":[{"id":2,"direction":8,"pos":{"X":4096,"Y":8192},"moveRoute":{"repeat":true,"skippable":false,"list":[{"code":3,"parameters":[]}]}}]},"followers":[2,6]}') or {
		panic(err)
	}
	m := data.tile_map_save_data or { panic('missing map') }
	assert m.player_direction == .right
	assert m.entity_save_datas[0].direction == .up
	assert m.entity_save_datas[0].pos.equals(Vec2{4096, 8192})
	route := m.entity_save_datas[0].move_route or { panic('missing route') }
	assert route.repeating
	assert route.list[0].code == 3
	assert data.followers == [FollowerType.alula, .plight]
}

fn test_legacy_nested_codec() {
	original := '{"version":1,"tileMapSaveData":{"mainEventRunnerData":{"commands":[],"eventId":1,"innerRunner":{"eventId":2,"commands":[],"innerRunner":null}}}}'
	data := decode_save_data(original) or { panic(err) }
	m := data.tile_map_save_data or { panic('missing map') }
	r := m.main_event_runner_data or { panic('missing runner') }
	live := restore_event_runner(r) or { panic(err) }
	child := live.child or { panic('missing child') }
	assert child.data.event_id == 2
	encoded := encode_save_data(data) or { panic(err) }
	assert encoded.contains('"innerRunner":{"commands"')
	decoded := decode_save_data(encoded) or { panic(err) }
	map2 := decoded.tile_map_save_data or { panic('missing map') }
	run2 := map2.main_event_runner_data or { panic('missing runner') }
	nested := restore_event_runner(run2) or { panic(err) }
	assert nested.child != none
}

fn test_browser_and_achievement() {
	mut fs := TWMFilesystem{}
	fs.create_default_files()
	fs.create_documents_folder()
	mut browser := BrowserWindow{}
	browser.navigate(fs, folder_mydocuments) or { panic(err) }
	assert browser.breadcrumbs() == ['docs_foldername']
	browser.folder_up(fs, true) or { panic(err) }
	assert browser.path == '/'
	mut a := new_achievement_window([
		AchievementInfo{ id: 'test', title: 'Test', description: 'Description' },
	], [])
	assert !a.visible_rows()[0].unlocked
	a.add_unlock('test')
	assert a.visible_rows()[0].description == 'Description'
}
