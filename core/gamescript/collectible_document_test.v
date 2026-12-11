module gamescript

import json

struct ArtifactTestRandom {}

fn (mut r ArtifactTestRandom) next_int(_n int) int {
	return 0
}

fn (mut r ArtifactTestRandom) next_unit() f32 {
	return 0
}

fn test_consecutive_document_messages_share_one_wait() {
	mut world := GameWorld{}
	mut rng := ArtifactTestRandom{}
	// Common event 139 has two consecutive $ paragraphs, then a wait and another note.
	mut runner := new_event_runner([
		EventCommand{ code: 101, parameters: ['$First paragraph.'] },
		EventCommand{ code: 101, parameters: ['$Second paragraph.'] },
		EventCommand{ code: 106, parameters: ['1'] },
		EventCommand{ code: 101, parameters: ['$Third paragraph.'] },
	], 139, -1, 12)
	runner.tick(mut world, EventInput{}, mut rng, 100) or { panic(err) }
	assert runner.waiting_ui
	assert runner.data.command_index == 2
	assert world.effects.len == 1
	parts := json.decode([]string, world.effects[0].args[4]) or { panic(err) }
	assert parts == ['$First paragraph.', '$Second paragraph.']
	world.effects.clear()
	runner.tick(mut world, EventInput{ ui_done: true }, mut rng, 100) or { panic(err) }
	assert runner.data.wait_timer == 2
	assert !runner.waiting_ui
	assert world.effects.len == 0
}

fn test_collectible_click_selects_unlock_page() {
	mut actor := new_entity(Event{
		id:    12
		name:  '!collectible'
		x:     30
		y:     23
		pages: [
			EventPage{
				graphic: EventGraphic{
					direction: 2
					opacity:   255
				}
				list:    [EventCommand{ code: 117, parameters: ['111'] }]
			},
			EventPage{
				graphic: EventGraphic{
					direction: 2
					opacity:   255
				}
				list:    [EventCommand{ code: 117, parameters: ['139'] }]
			},
			EventPage{
				condition: EventCondition{
					switch1_valid: true
					switch1_id:    426
				}
			},
		]
	})
	actor.set_page(1, false) or { panic(err) }
	camera := actor.pixel_pos() - Vec2{160, 120}
	assert actor.collectible_hit(camera, Vec2{160, 120})
	assert !actor.collectible_hit(camera, Vec2{185, 120})
	assert game_view_pointer(Vec2{500, 350}, Rect{180, 110, 640, 480}) or { panic('point lost') } == Vec2{160, 120}
	assert game_view_pointer(Vec2{960, 540}, Rect{240, 0, 1440, 1080}) or { panic('point lost') } == Vec2{160, 120}
	assert game_view_pointer(Vec2{239, 540}, Rect{240, 0, 1440, 1080}) == none
	actor.set_page(0, false) or { panic(err) }
	assert actor.commands[0].parameters[0] == '111'
	mut world := GameWorld{
		common_events: {
			111: CommonEvent{
				id:   111
				list: [
					EventCommand{
						code:       355
						parameters: ['UnlockProfile("prophetbot")']
					},
				]
			}
		}
	}
	mut rng := ArtifactTestRandom{}
	mut runner := new_event_runner(actor.commands, 12, 0, 12)
	runner.tick(mut world, EventInput{}, mut rng, 100) or { panic(err) }
	assert runner.child != none
	runner.tick(mut world, EventInput{}, mut rng, 100) or { panic(err) }
	assert world.flags.is_flag_set(426, world.flag_context)
	assert world.effects.any(it.kind == 'unlock_profile' && it.args[0] == 'prophetbot')
	actor.state.active = false
	assert !actor.collectible_hit(camera, Vec2{160, 120})
}

fn test_collectible_independent_channel_timers() {
	mut a := CollectibleAberration{}
	mut rng := ArtifactTestRandom{}
	a.tick(mut rng)
	assert a.timers[0] == 2 && a.timers[1] == 2 && a.timers[2] == 2
	assert a.offsets[0] == Vec2{-1, -1}
	a.tick(mut rng)
	assert a.timers[0] == 1
	a.tick(mut rng)
	assert a.timers[0] == 0
	assert a.offsets[0] == Vec2{}
}
