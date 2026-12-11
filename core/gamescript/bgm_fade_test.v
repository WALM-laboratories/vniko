module gamescript

import math

struct BgmFadeTestRandom {}

fn (mut r BgmFadeTestRandom) next_int(_n int) int {
	return 0
}

fn (mut r BgmFadeTestRandom) next_unit() f32 {
	return 0
}

fn test_bgm_fade_scripts_dispatch_and_continue() {
	for seconds in [5, 3] {
		mut w := GameWorld{}
		mut rng := BgmFadeTestRandom{}
		mut r := new_event_runner([
			EventCommand{ code: 355, parameters: ['Script.fadein_bgm(90,${seconds})'] },
			EventCommand{ code: 106, parameters: ['1'] },
		], 42, -1, 21)
		r.tick(mut w, EventInput{}, mut rng, 100) or { panic(err) }
		assert w.effects.len == 1
		assert w.effects[0].kind == 'fade_in_bgm'
		assert w.effects[0].args == ['90', seconds.str()]
		assert r.data.wait_timer == 2
		assert !r.waiting_ui
	}
}

fn test_bgm_fade_original_envelope() {
	for ticks in [180, 300] {
		mut f := BgmFade{}
		assert f.value == 1
		f.start(0, 0.9, ticks)
		assert f.gain(90, 100) == 0
		for i in 1 .. ticks + 1 {
			assert !f.tick()
			assert math.abs(f.gain(90, 100) - f32(0.81) * i / ticks) < 0.00001
		}
		assert !f.tick()
		assert math.abs(f.gain(90, 100) - 0.81) < 0.00001
		assert math.abs(f.gain(90, 50) - 0.405) < 0.00001
	}
}

fn test_bgm_fade_out_from_current_multiplier() {
	mut f := BgmFade{}
	f.start(0, 0.9, 300)
	for _ in 0 .. 150 {
		f.tick()
	}
	f.start(f.value, 0, 60)
	assert math.abs(f.value - 0.45) < 0.00001
	for _ in 0 .. 59 {
		assert !f.tick()
	}
	assert f.tick()
	assert f.value == 0
	assert !f.tick()
	f = BgmFade{}
	assert f.value == 1
}
