// Source: src/TWM/MusicNote.cs
module gamescript

import math

pub struct MusicNote {
pub mut:
	frame      int
	pos        Vec2
	vel        Vec2
	x_wave_pos f32
	y_wave_pos f32
	wave_speed f32 = 0.2
	alpha      int = 255
	note_color GameColor
}

pub struct ColoredSpriteDraw {
pub:
	asset    string
	position Vec2
	source   Rect
	color    GameColor
	scale    int = 2
}

pub fn new_music_note(spawn_pos Vec2, mut rng RandomSource) !MusicNote {
	frame := random_inclusive(mut rng, 0, 2)!
	vx := random_inclusive(mut rng, -100, -10)!
	vy := random_inclusive(mut rng, -100, -75)!
	x := f_random(mut rng, 0, f32(math.pi * 2))
	y := f_random(mut rng, 0, f32(math.pi * 2))
	speed := f_random(mut rng, 0.075, 0.11)
	mut pos := spawn_pos.scale(80)
	pos.x -= int(math.sin(x) * 640)
	pos.y -= int(math.sin(y) * 640)
	rgb := apply_hue(Vec3{1, 0.75, 0.75}, f_random(mut rng, 0, f32(math.pi * 2)))
	return MusicNote{
		frame:      frame
		pos:        pos
		vel:        Vec2{vx, vy}
		x_wave_pos: x
		y_wave_pos: y
		wave_speed: speed
		note_color: GameColor{hue_channel(rgb.x), hue_channel(rgb.y), hue_channel(rgb.z), 255}
	}
}

pub fn (n MusicNote) is_alive() bool {
	return n.alpha > 0
}

pub fn (mut n MusicNote) update() {
	n.pos += n.vel
	n.x_wave_pos += n.wave_speed
	n.y_wave_pos += n.wave_speed
	if f64(n.x_wave_pos) >= math.pi * 2 { n.x_wave_pos -= f32(math.pi * 2) }
	if f64(n.y_wave_pos) >= math.pi * 2 { n.y_wave_pos -= f32(math.pi * 2) }
	n.alpha = math.max(0, n.alpha - 2)
}

pub fn (n MusicNote) draw_state(window_pos Vec2) []ColoredSpriteDraw {
	mut pos := n.pos
	pos.x += int(math.sin(n.x_wave_pos) * 640)
	pos.y += int(math.sin(n.y_wave_pos) * 640)
	pos = pos.div(80) + window_pos - Vec2{8, 8}
	rect := Rect{n.frame * 16, 0, 16, 16}
	return [
		ColoredSpriteDraw{
			asset:    'the_world_machine/jukebox/notes'
			position: pos + Vec2{1, 1}
			source:   rect
			color:    GameColor{0, 0, 0, u8(n.alpha)}
		},
		ColoredSpriteDraw{
			asset:    'the_world_machine/jukebox/notes'
			position: pos
			source:   rect
			color:    GameColor{n.note_color.r, n.note_color.g, n.note_color.b, u8(n.alpha)}
		},
	]
}
