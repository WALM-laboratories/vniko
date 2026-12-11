// Source: src/Map/FireflyParticle.cs
module gamescript

import math

pub const firefly_sprite_name = 'pictures/firefly'

pub struct FireflyParticle {
pub mut:
	pos                Vec2
	vel                Vec2
	size               f32 = 1.0
	scaled_sprite_size Vec2
	draw_rect          Rect
	phase              int
	wavelength         int
	alpha              f32
}

// Texture dimensions and random number source are provided by the caller.
pub fn new_firefly_particle(texture_size Vec2, mut rng RandomSource) !FireflyParticle {
	size := f_random(mut rng, 0.25, 1.0)
	vx := random_inclusive(mut rng, -512, 512)!
	vy := random_inclusive(mut rng, -512, 512)!
	px := random_inclusive(mut rng, 0, 163840)!
	py := random_inclusive(mut rng, 0, 122880)!
	wavelength := random_inclusive(mut rng, 120, 240)!
	phase := random_inclusive(mut rng, 0, wavelength)!
	mut particle := FireflyParticle{
		size:               size
		draw_rect:          Rect{0, 0, texture_size.x, texture_size.y}
		scaled_sprite_size: Vec2{int(f32(texture_size.x) * size), int(f32(texture_size.y) * size)}
		vel:                Vec2{vx, vy}
		pos:                Vec2{px, py}
		wavelength:         wavelength
		phase:              phase
	}
	particle.update(vec2_zero)
	return particle
}

pub fn (mut p FireflyParticle) update(cam_delta Vec2) {
	factor := p.size * (f32(2) / 3) + f32(5) / 6
	p.pos.x += p.vel.x - int(f32(cam_delta.x * 2 * 256) * factor)
	p.pos.y += p.vel.y - int(f32(cam_delta.y * 2 * 256) * factor)
	if p.pos.x > 163840 {
		p.pos.x -= (640 + p.scaled_sprite_size.x) * 256
	} else if p.pos.x < -p.scaled_sprite_size.x * 256 {
		p.pos.x += (640 + p.scaled_sprite_size.x) * 256
	}
	if p.pos.y > 122880 {
		p.pos.y -= (480 + p.scaled_sprite_size.y) * 256
	} else if p.pos.y < -p.scaled_sprite_size.y * 256 {
		p.pos.y += (480 + p.scaled_sprite_size.y) * 256
	}
	p.phase++
	if p.phase >= p.wavelength { p.phase = 0 }
	p.alpha = if p.wavelength > 0 {
		f32(math.sin(f64(f32(p.phase) / f32(p.wavelength)) * math.pi))
	} else {
		f32(0)
	}
}

pub fn (p FireflyParticle) draw_state() SpriteDraw {
	return SpriteDraw{
		asset:    firefly_sprite_name
		position: Vec2{p.pos.x / 256, p.pos.y / 256}
		source:   p.draw_rect
		scale_x:  p.size
		scale_y:  p.size
		opacity:  p.alpha
		blend:    .additive
	}
}
