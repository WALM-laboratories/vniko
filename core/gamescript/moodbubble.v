// Source: src/Entities/Moodbubble.cs
module gamescript

pub enum BubbleType {
	question = 1
	exclamation
	love
	sweat
	frustration
}
pub struct Moodbubble {
pub mut:
	kind     BubbleType
	pos      Vec2
	old_pos  Vec2
	offset_y int
	timer    int
	source   Rect
	dead     bool
}

pub fn new_moodbubble(kind BubbleType, parent Vec2, sprite_height int) Moodbubble {
	off := -(sprite_height / 4 + 24)
	pos := parent + Vec2{0, off * 256}
	y := match kind {
		.question { 0 }
		.exclamation { 16 }
		.love { 80 }
		.sweat { 96 }
		.frustration { 32 }
	}

	return Moodbubble{
		kind:     kind
		pos:      pos
		old_pos:  pos
		offset_y: off
		source:   Rect{0, y, 16, 16}
	}
}

pub fn (mut b Moodbubble) tick(parent Vec2) {
	b.old_pos = b.pos
	b.timer++
	b.offset_y += match b.timer {
		2 { -3 }
		4 { -2 }
		6 { -1 }
		10 { 1 }
		12 { 2 }
		14 { 3 }
		else { 0 }
	}

	b.pos = parent + Vec2{0, b.offset_y * 256}
	if b.kind == .frustration { b.source.y = 32 + b.timer / 4 % 3 * 16 }
	if b.timer > 40 { b.dead = true }
}

pub fn (b Moodbubble) draw(cam Vec2) SpriteDraw {
	return SpriteDraw{
		asset:    'npc/mood_bubbles'
		position: b.pos.div(256) - cam - Vec2{8, 8}
		source:   b.source
		scale_x:  2
		scale_y:  2
	}
}
