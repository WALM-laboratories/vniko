module gamescript

struct CameraScrollRandom {}

fn (mut r CameraScrollRandom) next_int(n int) int { return 0 }
fn (mut r CameraScrollRandom) next_unit() f32 { return 0 }

// Reproduce the host's deferred effect dispatch and fixed-point scroll update.
// The two consecutive scroll pairs come from map80, event31, page0, commands
// 34-35 and 41-42 (robot voice conversation).
fn test_camera_scroll_robot_voice_sequence() {
	mut w := GameWorld{}
	mut rng := CameraScrollRandom{}
	mut r := new_event_runner([
		EventCommand{code: 203, parameters: ['4', '14', '4']},
		EventCommand{code: 203, parameters: ['8', '9', '4']},
		EventCommand{code: 106, parameters: ['60']},
		EventCommand{code: 101, parameters: ['[ROBOTS DO NOT CONSUME BATTERIES IN THE SAME WAY PEOPLE CONSUME FOOD.]']},
		EventCommand{code: 203, parameters: ['2', '9', '4']},
		EventCommand{code: 203, parameters: ['6', '14', '4']},
		EventCommand{code: 106, parameters: ['60']},
		EventCommand{code: 101, parameters: ['@niko ...']},
	], 31, 0, 31)
	mut remaining := 0
	mut velocity := Vec2{}
	mut offsets := []Vec2{}
	mut directions := []int{}
	mut frames := []int{}
	for frame in 0 .. 1200 {
		if remaining > 0 {
			w.tilemap.scroll = w.tilemap.scroll + velocity
			remaining -= if velocity.x != 0 { if velocity.x < 0 { -velocity.x } else { velocity.x } } else { if velocity.y < 0 { -velocity.y } else { velocity.y } }
		}
		r.tick(mut w, EventInput{scrolling: remaining > 0, ui_done: true}, mut rng, 4096)!
		for effect in w.effects {
			if effect.kind == 'scroll_map' {
				// A new scroll must never overwrite a running scroll.
				assert remaining == 0
				directions << effect.args[0].int()
				frames << frame
				remaining = effect.args[1].int() * 16 * 256
				velocity = direction_delta(direction_from_code(effect.args[0].int())!).scale(16 * (2 << effect.args[2].int()))
			} else if effect.kind == 'text' {
				assert remaining == 0
				offsets << w.tilemap.scroll.div(256)
			}
		}
		w.effects.clear()
		if r.finished() { break }
	}
	assert r.finished()
	assert directions == [4, 8, 2, 6]
	assert frames[1] - frames[0] == 112
	assert frames[3] - frames[2] == 72
	assert offsets == [Vec2{-224, -144}, Vec2{}]
}

fn test_camera_scroll_pending_effect_from_nested_event() {
	mut w := GameWorld{}
	mut rng := CameraScrollRandom{}
	w.common_events[77] = CommonEvent{id: 77, list: [EventCommand{code: 203, parameters: ['4', '3', '3']}]}
	mut r := new_event_runner([EventCommand{code: 117, parameters: ['77']},
		EventCommand{code: 203, parameters: ['8', '3', '3']}], 1, 0, 1)
	r.tick(mut w, EventInput{}, mut rng, 4096)!
	r.tick(mut w, EventInput{}, mut rng, 4096)!
	assert w.effects.len == 1
	assert w.effects[0].args[0] == '4'
	assert r.data.command_index == 1
	w.effects.clear()
	r.tick(mut w, EventInput{scrolling: true}, mut rng, 4096)!
	assert w.effects.len == 0
	assert r.data.command_index == 1
	r.tick(mut w, EventInput{}, mut rng, 4096)!
	assert w.effects.len == 1
	assert w.effects[0].args[0] == '8'
	assert r.finished()
}

// C# commandScrollMap returns false once it starts a scroll: ordinary
// following commands continue in the same update, without waiting for it.
fn test_camera_scroll_does_not_block_unrelated_commands() {
	mut w := GameWorld{}
	mut rng := CameraScrollRandom{}
	mut r := new_event_runner([EventCommand{code: 203, parameters: ['4', '3', '3']},
		EventCommand{code: 121, parameters: ['50', '50', '0']},
		EventCommand{code: 106, parameters: ['10']}], 1, 0, 1)
	r.tick(mut w, EventInput{}, mut rng, 4096)!
	assert w.effects.len == 1
	assert w.flags.is_flag_set(50, w.flag_context)
	assert r.data.wait_timer == 20
}
