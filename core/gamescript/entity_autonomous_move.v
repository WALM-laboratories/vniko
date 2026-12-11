// Entity.cs DoNextMove, MoveRandom, MoveTowardPlayer, MoveInDirection.
module gamescript

import math

fn (mut e Entity) autonomous_step(d Direction, turn_on_failure bool, mut w GameWorld) bool {
	if d == .none { return false }
	pass := w.passable(e, e.current_tile() + direction_delta(d))
	if !pass && !turn_on_failure { return false }
	if e.begin_step(d, pass) {
		w.emit_footprint(e)
		return true
	}
	return false
}

fn (mut e Entity) autonomous_random(mut w GameWorld, mut random RandomSource) {
	d := [Direction.up, .left, .right, .down][random.next_int(4)]
	e.autonomous_step(d, false, mut w)
}

fn (mut e Entity) autonomous_approach(mut w GameWorld) {
	delta := w.player_tile() - e.current_tile()
	horizontal := if delta.x < 0 {
		Direction.left
	} else if delta.x > 0 {
		Direction.right
	} else {
		Direction.none
	}
	vertical := if delta.y < 0 {
		Direction.up
	} else if delta.y > 0 {
		Direction.down
	} else {
		Direction.none
	}
	if math.abs(delta.x) > math.abs(delta.y) {
		if !e.autonomous_step(horizontal, true, mut w) { e.autonomous_step(vertical, true, mut w) }
	} else {
		if !e.autonomous_step(vertical, true, mut w) { e.autonomous_step(horizontal, true, mut w) }
	}
}

fn (mut e Entity) tick_autonomous_move(mut w GameWorld, mut random RandomSource) {
	if e.move_type == 1 {
		choice := random.next_int(6)
		if choice < 4 {
			e.autonomous_random(mut w, mut random)
		} else if choice == 4 {
			e.autonomous_step(e.state.direction, true, mut w)
		} else {
			e.state.stop_timer = 0
		}
	} else if e.move_type == 2 {
		d := w.player.entity.state.pos - e.state.pos
		if math.abs(d.x) + math.abs(d.y) > 81920 {
			e.autonomous_random(mut w, mut random)
			return
		}
		choice := random.next_int(6)
		if choice < 4 {
			e.autonomous_approach(mut w)
		} else if choice == 4 {
			e.autonomous_random(mut w, mut random)
		} else {
			e.autonomous_step(e.state.direction, true, mut w)
		}
	}
}
