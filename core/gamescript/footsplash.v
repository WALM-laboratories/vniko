// Source: src/Entities/Footsplash.cs
module gamescript

pub struct Footsplash {
pub mut:
	pos     Vec2
	opacity int = 255
	frame   int
	dead    bool
}

pub fn new_footsplash(d Direction, p Vec2) Footsplash {
	return Footsplash{
		pos: p + Vec2{0, 1536} - direction_delta(d).scale(1024)
	}
}

pub fn (mut f Footsplash) tick() {
	f.opacity -= 6
	f.frame = 20 - f.opacity / 13
	if f.opacity <= 0 {
		f.opacity = 0
		f.dead = true
	}
}

pub fn (f Footsplash) draw(cam Vec2) SpriteDraw {
	return SpriteDraw{
		asset:    'footprints/foot_splash'
		position: f.pos.div(256) - cam - Vec2{40, 40}
		source:   Rect{f.frame % 4 * 80, f.frame / 4 * 80, 80, 80}
		opacity:  f32(f.opacity) / 255
		scale_x:  2
		scale_y:  2
	}
}

// Entity.CheckIfPlayFootstepSound emits a splash after odd walk frames,
// regardless of whether a footstep sample was available.
pub fn (mut w GameWorld) emit_footsplash(actor Entity) {
    if w.tilemap.tile_counter(actor.current_tile()) && w.flags.is_flag_set(101, w.flag_context)
        && !w.flags.is_flag_set(111, w.flag_context) {
        w.footsplashes << new_footsplash(actor.state.direction, actor.state.pos)
    }
}

pub fn (mut w GameWorld) tick_footsplashes() {
    for i := w.footsplashes.len - 1; i >= 0; i-- {
        w.footsplashes[i].tick()
        if w.footsplashes[i].dead { w.footsplashes.delete(i) }
    }
}

pub fn (mut w GameWorld) move_footsplashes_relative(delta Vec2) {
    offset := (delta * w.tilemap.tile_size).scale(256)
    for mut splash in w.footsplashes { splash.pos = splash.pos + offset }
}
