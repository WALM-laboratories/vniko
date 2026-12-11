module gamescript

fn test_reflection_scripts_preserve_original_distinctions() {
	mut w := GameWorld{}
	w.player.entity.state.pos = Vec2{12345, 60000}
	w.player.entity.state.direction = .up
	w.player.entity.state.frame_index = 3
	w.player.entity.graphic.character_name = 'NIKO'
	w.entities[8] = Entity{
		graphic: EventGraphic{
			character_name: 'reflection'
			character_hue:  25
		}
		state:   EntitySaveData{
			direction:   .left
			frame_index: 1
		}
		old_pos: Vec2{1, 2}
	}
	handle_game_script(mut w, 'Script.niko_reflection_update', 8)!
	assert w.entities[8].state.pos == Vec2{12345, 54688}
	assert w.entities[8].state.direction == .down
	assert w.entities[8].state.frame_index == 3
	assert w.entities[8].graphic.character_name == 'niko'
	assert w.entities[8].graphic.character_hue == 0
	assert w.entities[8].old_pos == Vec2{1, 2}
	w.player.entity.state.pos.y = 50000
	w.player.entity.state.direction = .right
	w.player.entity.state.frame_index = 2
	w.entities[8].graphic.character_name = 'penguin'
	handle_game_script(mut w, 'Script.niko_reflection_enc_update', 8)!
	assert w.entities[8].state.pos.y == 79872
	assert w.entities[8].state.direction == .right
	assert w.entities[8].state.frame_index == 2
	assert w.entities[8].graphic.character_name == 'penguin'
	w.player.entity.state.pos.y = 100000
	w.player.entity.state.direction = .up
	w.player.entity.state.frame_index = 0
	handle_game_script(mut w, 'Script.niko_reflection_peng_update', 8)!
	assert w.entities[8].state.pos.y == 67936
	assert w.entities[8].state.direction == .right
	assert w.entities[8].state.frame_index == 2
	assert w.entities[8].graphic.character_name == 'penguin'
	handle_game_script(mut w, 'Script.niko_reflection_update', -1)!
	assert w.entities.len == 1
}

fn test_original_ambient_and_travel_scripts() {
	mut w := GameWorld{}
	handle_game_script(mut w, 'enable_travel', 0)!
	assert w.fast_travel.unlocked
	handle_game_script(mut w, 'disable_travel', 0)!
	assert !w.fast_travel.unlocked
	handle_game_script(mut w, 'blue_ambient', 0)!
	assert w.tilemap.ambient.equals(GameTone{-40, -40, -40})
	handle_game_script(mut w, 'green_ambient', 0)!
	assert w.tilemap.ambient.equals(GameTone{-30, -20, -30})
	handle_game_script(mut w, 'Screen.start', 0)!
	assert w.effects.len == 0
	handle_game_script(mut w, 'invalid_unported_script', 0) or { return }
	assert false
}

fn test_ram_solution_and_jump_height() {
	mut w := GameWorld{}
	w.tilemap = new_tile_map(1, Vec2{100, 100})!
	w.entities[1] = new_entity(Event{ id: 1, name: 'sokoram 1', x: 80, y: 59 })
	assert w.ram_puzzle_check()
	w.entities[1].set_tile(Vec2{80, 60})
	assert !w.ram_puzzle_check()
	mut actor := Entity{
		jump_count: 10
		jump_peak:  10
		state:      EntitySaveData{
			jumping: true
		}
	}
	assert actor.jump_visual_height() == 25
	actor.jump_count = 20
	assert actor.jump_visual_height() == 0
	actor.state.jumping = false
	assert actor.jump_visual_height() == 0
}

fn test_screen_tone_and_bulb_fade_match_original() {
	mut state := MapVisualState{}
	state.set_tone(GameTone{100, -60, 20}, 4)
	state.tick(false)
	assert state.screen_tone.equals(GameTone{25, -15, 5})
	for _ in 0 .. 3 {
		state.tick(false)
	}
	assert state.screen_tone.equals(GameTone{100, -60, 20})
	for _ in 0 .. 60 {
		state.tick(true)
	}
	assert state.bulb_timer == 60
	assert state.draw_tone(GameTone{-20, -20, -20}).equals(GameTone{90, -70, 10})
	for _ in 0 .. 70 {
		state.tick(true)
	}
	assert state.bulb_timer == 120
	assert state.draw_tone(GameTone{-20, -20, -20}).equals(state.screen_tone)
	state.start_shake(4, 5, 2)
	state.tick(false)
	assert state.shake_offset == 2
	state.tick(false)
	assert state.shake_offset == 4
	for _ in 0 .. 30 {
		state.tick(false)
	}
	assert state.shake_offset == 0
}

fn test_coordinate_scripts_use_original_entity_ids() {
	mut w := GameWorld{}
	w.player.entity.set_tile(Vec2{26, 23})
	handle_game_script(mut w, 'Script.tmp_s1 = Script.px == 26 && \nScript.py >= 23', 0)!
	assert w.flags.is_flag_set(22, w.flag_context)
	handle_game_script(mut w,
		'$game_variables[22] = $game_player.x\n$game_variables[23] = $game_player.y', 0)!
	assert w.variables.get_variable(22) == 26
	assert w.variables.get_variable(23) == 23
	w.entities[37] = new_entity(Event{ id: 37, x: 29, y: 23 })
	handle_game_script(mut w, 'Script.tmp_s1 = Script.px < \nScript.eve_x("calamus npc") - 2', 0)!
	assert w.flags.is_flag_set(22, w.flag_context)
	w.player.entity.set_tile(Vec2{27, 23})
	handle_game_script(mut w, 'Script.tmp_s1 = Script.px < \nScript.eve_x("calamus npc") - 2', 0)!
	assert !w.flags.is_flag_set(22, w.flag_context)
	handle_game_script(mut w, 'lightbulb_room_fix', 0)!
	assert w.player_tile() == Vec2{10, 13}
}

fn test_event_runner_screen_effects_are_not_unhandled_host_requests() {
	mut w := GameWorld{}
	mut rng := ParityRandom{}
	mut runner := new_event_runner([
		EventCommand{ code: 221 },
		EventCommand{ code: 223, parameters: ['(100, -20, 300, 0)', '2'] },
		EventCommand{ code: 225, parameters: ['4', '5', '1'] },
	], 1, 0, -1)
	runner.tick(mut w, EventInput{}, mut rng, 100)!
	assert w.effects.len == 0
	w.tilemap.visual.tick(false)
	assert w.tilemap.visual.screen_tone.equals(GameTone{25, -5, 63})
	assert w.tilemap.visual.shake_offset == 2
}

fn test_route_move_to_triggering_npc_and_audio() {
	mut w := GameWorld{
		main_triggering_entity_id: 19
	}
	w.entities[19] = new_entity(Event{ id: 19, x: 12, y: 9 })
	mut actor := new_entity(Event{ id: 1, x: 10, y: 10 })
	mut rng := ParityRandom{}
	actor.force_route(MoveRoute{
		list: [MoveCommand{ code: 45, parameters: ['move_to_this_npc'] }]
	})
	actor.tick_route(mut w, mut rng)!
	assert actor.state.move_target == tile_center(Vec2{12, 9})
	assert actor.state.direction == .right
	assert actor.state.moving
	actor.state.moving = false
	actor.force_route(MoveRoute{
		list: [
			MoveCommand{
				code:       44
				audio_file: AudioFile{
					name:   'step_gravel'
					volume: 80
					pitch:  100
				}
			},
		]
	})
	actor.tick_route(mut w, mut rng)!
	assert w.effects.len == 1
	assert w.effects[0].kind == 'audio'
	assert w.effects[0].code == 250
}

struct ParityRandom {}

fn (mut r ParityRandom) next_int(upper_exclusive int) int {
	return 0
}

fn (mut r ParityRandom) next_unit() f32 {
	return 0
}

fn test_event_presentation_payload_and_inline_number() {
 mut w := GameWorld{}
 mut rng := ParityRandom{}
 mut r := new_event_runner([
  EventCommand{code: 101, parameters: ['first']},
  EventCommand{code: 401, parameters: ['second']},
  EventCommand{code: 102, parameters: ['["yes", "no"]', '2']},
 ], 8, 3, 8)
 r.tick(mut w, EventInput{}, mut rng, 100)!
 assert w.effects[0].args[4] == '["first","second"]'
 assert w.effects[0].args[5] == 'true'
 w.effects.clear()
 r.tick(mut w, EventInput{ui_done: true}, mut rng, 100)!
 assert w.effects[0].args[0] == '["yes", "no"]'
 assert w.effects[0].args[4] == '3'
 w.effects.clear()
 mut n := new_event_runner([EventCommand{code: 101, parameters: ['Password?']}, EventCommand{code: 103, parameters: ['20', '4']}], 2, 0, -1)
 n.tick(mut w, EventInput{}, mut rng, 100)!
 assert w.effects[0].args[6..8] == ['20', '4']
 assert n.pending_kind == 'number'
 n.tick(mut w, EventInput{ui_done: true, number: 1234}, mut rng, 100)!
 assert w.variables.get_variable(20) == 1234
 assert n.finished()
}

fn test_original_moodbubble_dispatch_and_lifetime() {
 mut w := GameWorld{}
 w.entities[8] = new_entity(Event{id: 8, x: 10, y: 10})
 mut rng := ParityRandom{}
 mut r := new_event_runner([
  EventCommand{code: 207, parameters: ['0', '5']},
  EventCommand{code: 207, parameters: ['1234', '1']},
  EventCommand{code: 207, parameters: ['-1', '1']},
 ], 8, 0, 8)
 r.tick(mut w, EventInput{}, mut rng, 100)!
 assert w.effects.len == 2
 assert w.effects[0].kind == 'moodbubble'
 assert w.effects[0].entity_id == 8
 assert w.effects[1].entity_id == -1
 mut bubble := new_moodbubble(.frustration, Vec2{4096, 4096}, 32)
 assert bubble.offset_y == -32
 for _ in 0 .. 4 { bubble.tick(Vec2{8192, 4096}) }
 assert bubble.offset_y == -37
 assert bubble.source.y == 48
 assert bubble.pos.x == 8192
 for _ in 4 .. 41 { bubble.tick(Vec2{}) }
 assert bubble.dead
}

fn test_particle_scripts_preserve_comment_and_combined_ambient() {
 mut w := GameWorld{}
 mut rng := ParityRandom{}
 w.tilemap.ambient = GameTone{1, 2, 3}
 handle_game_script(mut w, 'particles :fireflies\n#green_ambient', 0)!
 assert w.tilemap.ambient.equals(GameTone{1, 2, 3})
 assert w.effects[0].kind == 'fireflies'
 handle_game_script(mut w, 'particles :fireflies\ngreen_ambient', 0)!
 assert w.tilemap.ambient.equals(GameTone{-30, -20, -30})
 handle_game_script(mut w, "blue_ambient\nbg 'blue_mine'\n$game_temp.footstep_sfx = \n['step_gravel']", 0)!
 assert w.tilemap.background == 'blue_mine'
 assert (w.tilemap.override_steps or { [][]string{} }) == [['step_gravel']]
 mut particle := new_firefly_particle(Vec2{16, 16}, mut rng)!
 particle.update(Vec2{1, 2})
 assert particle.draw_state().blend == .additive
}

fn test_route_graphic_keeps_animation_frame_and_draw_priority() {
 mut w := GameWorld{}
 mut rng := ParityRandom{}
 mut actor := new_entity(Event{id: 1, name: 'maize', x: 2, y: 3})
 actor.original_frame = 0
 actor.state.frame_index = 2
 actor.force_route(MoveRoute{list: [MoveCommand{code: 41, parameters: ['green_scenery1', '0', '2', '0']}]})
 actor.tick_route(mut w, mut rng)!
 assert actor.state.frame_index == 2
 assert actor.always_on_bottom
 assert actor.draw_bottom(w.tilemap) == -2147483648
 actor.graphic.tile_id = 385
 w.tilemap.tileset.priorities = []u8{len: 386}
 w.tilemap.tileset.priorities[385] = 3
 assert actor.draw_bottom(w.tilemap) == actor.pixel_pos().y + 8 + 32
}
