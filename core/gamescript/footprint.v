// Source: src/Entities/Footprint.cs
module gamescript

pub struct Footprint {
pub mut:
	pos     Vec2
	opacity int = 255
	source  Rect
	dead    bool
}

pub fn new_footprint(d Direction, p Vec2) Footprint {
	y := match d {
		.left { 16 }
		.right { 32 }
		.up { 64 }
		else { 0 }
	}

	return Footprint{
		pos:    p
		source: Rect{0, y, 16, 16}
	}
}

pub fn (mut f Footprint) tick() {
	f.opacity -= 4
	if f.opacity <= 0 {
		f.opacity = 0
		f.dead = true
	}
}

pub fn (f Footprint) draw(cam Vec2) SpriteDraw {
	return SpriteDraw{
		asset:    'footprints/footprints'
		position: f.pos.div(256) - cam - Vec2{8, 8}
		// MonoGame PointWrap wraps the original Up source (Y=64) to row 0.
		// SDL requires an in-bounds source rectangle. The shipped atlas is 16x64.
		source:   Rect{f.source.x, f.source.y % 64, f.source.w, f.source.h}
		opacity:  f32(f.opacity) / 255
		scale_x:  2
		scale_y:  2
	}
}

// Entity.EmitFootprint: use the map's counter tile bit, not a map number.
pub fn (mut w GameWorld) emit_footprint(actor Entity) {
	if w.tilemap.tile_counter(actor.current_tile()) && !w.flags.is_flag_set(101, w.flag_context)
		&& !w.flags.is_flag_set(111, w.flag_context) {
		w.footprints << new_footprint(actor.state.direction, actor.state.pos)
	}
}

// Player.Update: one print every 16 walking or 8 running frames.
// Called before movement, using the previous frame's actual resolved position.
pub fn (mut w GameWorld) tick_player_footprints(input PlayerInput) {
	if !w.player.has_control(input) || input.interaction_started
		|| w.flags.is_flag_set(11, w.flag_context) { return }
	if w.player.entity.old_pos == w.player.entity.state.pos {
		w.player.footprint_timer = 0
		return
	}
	w.player.footprint_timer++
	period := if input.run != input.default_run { 8 } else { 16 }
	if w.player.footprint_timer >= period {
		w.player.footprint_timer = 0
		actor := w.player.entity
		w.emit_footprint(actor)
	}
}

pub fn (mut w GameWorld) tick_footprints() {
	for i := w.footprints.len - 1; i >= 0; i-- {
		w.footprints[i].tick()
		if w.footprints[i].dead { w.footprints.delete(i) }
	}
}
