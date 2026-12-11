module gamescript

pub struct GlitchEffectManager {
pub mut:
	remaining int
	cycle     int
	strength  f32 = 1
	segments  []GlitchSegment
}

pub struct VibrationRequest {
pub:
	strength f32
	frames   int
}

pub fn (mut g GlitchEffectManager) start(frames int, strength f32, enabled bool, vibrate bool, mut rng RandomSource) ?VibrationRequest {
	if enabled {
		g.remaining = frames
		g.cycle = 0
		g.strength = strength
		g.regenerate(mut rng)
	}
	if vibrate { return VibrationRequest{strength, frames} }
	return none
}

fn (mut g GlitchEffectManager) regenerate(mut rng RandomSource) {
	g.segments.clear()
	mut left := 480
	for left > 0 {
		raw := random_inclusive(mut rng, -160, 160) or { 0 }
		w := int(f32(raw * 2) * g.strength)
		h := random_inclusive(mut rng, 15, 120) or { 15 }
		height := clamp_int(h * 2, 1, left)
		g.segments << GlitchSegment{
			offset: ((w % 640) + 640) % 640
			height: height
			color:  glitch_color(mut rng, 1 - 0.5 * g.strength)
		}
		left -= height
	}
}

pub fn (mut g GlitchEffectManager) tick(mut rng RandomSource) {
	if g.remaining > 0 {
		g.remaining--
		g.cycle++
		if g.cycle >= 5 {
			g.cycle = 0
			g.regenerate(mut rng)
		}
	} else {
		g.remaining = 0
	}
}

pub fn (g GlitchEffectManager) enabled() bool {
	return g.remaining > 0
}
