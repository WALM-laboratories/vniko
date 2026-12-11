// Source: src/Util/MathHelper.cs (numeric routines; font/glyph wrapping not ported)
module gamescript

import math

pub fn approach_int(target int, start int, ratio f32) int {
	delta := target - start
	if delta == 0 { return target }
	mut step := int(f32(delta) * ratio)
	if step == 0 { step = if delta >= 0 { 1 } else { -1 }
	 }
	return start + step
}

pub fn approach_float(target f32, start f32, ratio f32) f32 {
	return start + (target - start) * ratio
}

// C# Math.Round uses midpoint-to-even.
fn round_even(x f64) int {
	base := math.floor(x)
	rest := x - base
	if rest < 0.5 { return int(base) }
	if rest > 0.5 { return int(base) + 1 }
	return if int(base) % 2 == 0 { int(base) } else { int(base) + 1 }
}

pub fn ease_in(start int, target int, current_time int, total_time int) int {
	if total_time == 0 { return target }
	t := f32(current_time) / f32(total_time)
	k := 1 - t
	return start + round_even(f64(f32(target - start) * (1 - k * k * k)))
}

pub fn ease_out(start int, target int, current_time int, total_time int) int {
	if total_time == 0 { return target }
	t := f32(current_time) / f32(total_time)
	return start + round_even(f64(f32(target - start) * t * t * t))
}

pub fn random_inclusive(mut rng RandomSource, low int, high int) !int {
	if high < low { return error('invalid random interval') }
	n := rng.next_int(high - low + 1)
	return low + n
}

pub fn f_random(mut rng RandomSource, low f32, high f32) f32 {
	return low + rng.next_unit() * (high - low)
}

pub fn random_choice[T](mut rng RandomSource, options []T) ?T {
	if options.len == 0 { return none }
	i := rng.next_int(options.len)
	return options[i]
}

pub fn rect_overlap(a Rect, b Rect) bool {
	return a.x2() >= b.x && a.y2() >= b.y && a.x <= b.x2() && a.y <= b.y2()
}

pub struct Vec3 {
pub mut:
	x f32
	y f32
	z f32
}

pub fn apply_hue(col Vec3, angle f32) Vec3 {
	k := f32(0.57735)
	c := f32(math.cos(f64(angle)))
	s := f32(math.sin(f64(angle)))
	d := k * (col.x + col.y + col.z)
	return Vec3{col.x * c + k * (col.z - col.y) * s + k * d * (1 - c), col.y * c +
		k * (col.x - col.z) * s + k * d * (1 - c), col.z * c + k * (col.y - col.x) * s +
		k * d * (1 - c)}
}

pub struct AberrationState {
pub mut:
	timer  int
	offset Vec2
}

pub fn (mut a AberrationState) update(mut rng RandomSource, strength int, odds int) {
	if a.timer > 0 {
		a.timer--
		if a.timer == 0 { a.offset = vec2_zero }
	} else {
		roll := random_inclusive(mut rng, 1, 100) or { return }
		if roll < odds {
			a.timer = random_inclusive(mut rng, 2, 8) or { return }
			x := random_inclusive(mut rng, -strength, strength) or { return }
			y := random_inclusive(mut rng, -strength, strength) or { return }
			a.offset = Vec2{x, y}
		}
	}
}
