// Source: src/Entities/Follower.cs
module gamescript

import math

pub struct FollowerState {
pub:
	frame     int
	pos       Vec2
	direction Direction
}

pub fn follower_state(e Entity) FollowerState {
	return FollowerState{e.state.frame_index, e.state.pos, e.state.direction}
}

pub fn (s FollowerState) same(other FollowerState) bool {
	return s.frame == other.frame
		&& math.abs(s.pos.x - other.pos.x) + math.abs(s.pos.y - other.pos.y) < 128
		&& s.direction == other.direction
}

pub struct Follower {
pub mut:
	kind      FollowerType
	id        int
	target_id int = -1
	state     FollowerState
	old_pos   Vec2
	tracked   []FollowerState
	last      ?FollowerState
}

pub fn new_follower(kind FollowerType, id int, target_id int, target FollowerState) Follower {
	return Follower{
		kind:      kind
		id:        id
		target_id: target_id
		state:     FollowerState{0, target.pos, target.direction}
		old_pos:   target.pos
	}
}

pub fn (mut f Follower) tick(target FollowerState) {
	f.old_pos = f.state.pos
	last := f.last or { FollowerState{} }
	if f.tracked.len == 0 || !target.same(last) {
		f.tracked << target
		f.last = target
	}
	dx := f64(f.state.pos.x) - target.pos.x
	dy := f64(f.state.pos.y) - target.pos.y
	distance := int(math.sqrt(dx * dx + dy * dy))
	if distance > 6144 || f.tracked.len > 120 {
		f.state = f.tracked[0]
		f.tracked.delete(0)
		if distance > 12288 && f.tracked.len > 40 {
			f.state = f.tracked[0]
			f.tracked.delete(0)
		}
	} else {
		f.state = FollowerState{0, f.state.pos, f.state.direction}
	}
}

pub fn (mut f Follower) inherit(mut previous Follower) {
	f.target_id = previous.target_id
	f.tracked << previous.tracked
	previous.tracked.clear()
}

// Render-only entity: followers have their own motion state and must not be
// refreshed from event pages, hashed as obstacles or serialized as map events.
pub fn (f Follower) draw_entity() ?Entity {
	sheet := follower_sheet(f.kind) or { return none }
	return Entity{
		never_hash: true
		old_pos: f.old_pos
		graphic: EventGraphic{
			character_name: sheet
			opacity: 255
		}
		state: EntitySaveData{
			id: f.id
			active: true
			pos: f.state.pos
			frame_index: f.state.frame
			direction: f.state.direction
			ignore_map_collision: true
			ignore_npc_collision: true
		}
	}
}
