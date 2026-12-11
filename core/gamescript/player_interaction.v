module gamescript

import math

const player_collision = Rect{-8, -8, 16, 16}

fn (e Entity) local_collision() Rect {
	return if e.event.name.to_lower() == '!minecart' {
		Rect{-16, -8, 32, 16}
	} else {
		player_collision
	}
}

fn (e Entity) collision_rect() Rect {
	r := e.local_collision()
	pos := e.state.pos
	return Rect{pos.x + r.x * 256, pos.y + r.y * 256, r.w * 256, r.h * 256}
}

fn (r Rect) overlaps_collision(other Rect) bool {
	return r.x < other.x2() && r.x2() > other.x && r.y < other.y2() && r.y2() > other.y
}

fn (r Rect) touches(other Rect) bool {
	return r.x <= other.x2() && r.x2() >= other.x && r.y <= other.y2() && r.y2() >= other.y
}

fn (p Player) button_press_rect() Rect {
	pos := p.entity.state.pos
	return match p.entity.state.direction {
		.left { Rect{pos.x - 9 * 256, pos.y - 1, 256, 2} }
		.right { Rect{pos.x + 8 * 256, pos.y - 1, 256, 2} }
		.up { Rect{pos.x - 1, pos.y - 9 * 256, 2, 256} }
		else { Rect{pos.x - 1, pos.y + 8 * 256, 2, 256} }
	}
}

// Player.Update: a touch can be detected one fixed-point unit before the
// player crosses a tile boundary. Match the original whole-pixel correction
// before the event starts, without snapping to the tile centre prematurely.
fn align_interaction_axis(pos int, tile int) int {
	mut value := pos
	for value / entity_tile_scale > tile { value -= entity_pixel_scale }
	for value / entity_tile_scale < tile { value += entity_pixel_scale }
	return value
}

fn (mut p Player) align_for_interaction(actor Entity) {
	tile := actor.current_tile()
	if actor.trigger == 1 && actor.state.ignore_npc_collision {
		p.entity.state.pos.x = align_interaction_axis(p.entity.state.pos.x, tile.x)
		p.entity.state.pos.y = align_interaction_axis(p.entity.state.pos.y, tile.y)
	} else if !actor.state.ignore_npc_collision && actor.trigger in [0, 1]
		&& actor.event.name != '!minecart' {
		match p.entity.state.direction {
			.up, .down { p.entity.state.pos.x = align_interaction_axis(p.entity.state.pos.x, tile.x) }
			.left, .right { p.entity.state.pos.y = align_interaction_axis(p.entity.state.pos.y, tile.y) }
			else {}
		}
	}
}

// TileMapManager.CheckIfStartScript: use the facing strip, center point
// or collision box as required by the page's trigger.
pub fn (mut w GameWorld) check_player_interaction(ids []int, investigate bool) ?Entity {
	pos := w.player.entity.state.pos
	press := w.player.button_press_rect()
	body := w.player.entity.collision_rect()
	center := Rect{pos.x - 1, pos.y - 1, 2, 2}
	press_center := Vec2{press.x + press.w / 2, press.y + press.h / 2}
	mut selected := ?Entity(none)
	mut nearest := i64(0x7fffffffffffffff)
	for id in ids {
		mut actor := w.entities[id] or { continue }
		if !actor.state.active || actor.never_hash || actor.commands.len <= 1 {
			continue
		}
		area := actor.collision_rect()
		press_hit := area.touches(press)
		center_hit := area.touches(center)
		touch := match actor.trigger {
			1 {
				if actor.state.ignore_npc_collision { center_hit } else { press_hit }
			}
			2 {
				area.touches(body)
			}
			else {
				false
			}
		}

		if !touch && actor.touching_player {
			actor.touching_player = false
			w.entities[id] = actor
		}
		action := actor.trigger == 0 && investigate
			&& (press_hit || (actor.state.ignore_npc_collision && center_hit))
		if action || (touch && !actor.touching_player) {
			delta := actor.state.pos - press_center
			distance := math.abs(i64(delta.x)) + math.abs(i64(delta.y))
			if distance < nearest {
				selected = actor
				nearest = distance
			}
		}
	}
	if mut actor := selected {
		if actor.trigger in [1, 2] {
			actor.touching_player = true
		}
		// Player.Update aligns the triggering tile before NotifyScriptStarted.
		w.player.align_for_interaction(actor)
		actor.lock_for_interaction(w.player.entity.state.pos)
		w.entities[actor.state.id] = actor
		return actor
	}
	return none
}

struct EntityObstacle {
	id       int
	distance i64
}

pub fn (mut w GameWorld) move_player(input PlayerInput, ids []int, mut random RandomSource) !AudioFile {
	w.player.movement_input(input, w.flags, w.flag_context)
	w.player.tick_roomba_steering(input, w.flags, w.flag_context, mut random)
	w.tick_player_footprints(input)
	previous_frame := w.player.entity.state.frame_index
	step := w.player.tick_walk_animation(input, w.tilemap, w.flags, w.flag_context, mut random)
	if previous_frame != w.player.entity.state.frame_index && w.player.entity.state.frame_index % 2 == 1 {
		actor_for_splash := w.player.entity
		w.emit_footsplash(actor_for_splash)
	}
	velocity := w.player.entity.state.vel
	w.player.apply_movement(velocity)
	mut actor := w.player.entity
	if !w.tilemap.wrapping {
		w.tilemap.keep_on_map(mut actor)
	}
	w.resolve_actor_collisions(mut actor, ids)!
	w.player.entity = actor
	return step
}

// TileMapManager.Update: resolve collisions after every entity update, including
// forced routes. Keep player-only clamping in move_player, as in Player.cs.
pub fn (mut w GameWorld) resolve_actor_collisions(mut actor Entity, ids []int) ! {
	actor.state.collision_direction = 0
	if w.tilemap.wrapping {
		limit := w.tilemap.size * w.tilemap.tile_size.scale(256)
		if actor.state.pos.x < 0 { actor.state.pos.x += limit.x }
		else if actor.state.pos.x > limit.x { actor.state.pos.x -= limit.x }
		if actor.state.pos.y < 0 { actor.state.pos.y += limit.y }
		else if actor.state.pos.y > limit.y { actor.state.pos.y -= limit.y }
	}
	if !actor.state.active { return }
	local := actor.local_collision()
	w.tilemap.resolve_map_collision(mut actor, local)!
	if actor.state.ignore_npc_collision { return }
	pos := actor.state.pos
	bounds := actor.collision_rect()
	player_id := w.player.entity.state.id
	mut obstacles := []EntityObstacle{}
	for id in ids {
		if id == actor.state.id || id == player_id { continue }
		other := w.entities[id] or { continue }
		if !other.never_hash && other.state.active && !other.state.ignore_npc_collision && bounds.touches(other.collision_rect()) {
			delta := pos - other.state.pos
			obstacles << EntityObstacle{id: id, distance: math.abs(i64(delta.x)) + math.abs(i64(delta.y))}
		}
	}
	if actor.state.id != player_id && w.player.entity.state.active && !w.player.entity.state.ignore_npc_collision && bounds.touches(w.player.entity.collision_rect()) {
		delta := pos - w.player.entity.state.pos
		obstacles << EntityObstacle{id: player_id, distance: math.abs(i64(delta.x)) + math.abs(i64(delta.y))}
	}
	obstacles.sort(a.distance < b.distance)
	for obstacle in obstacles {
		if obstacle.id == player_id {
			mut player := w.player.entity
			if actor.state.vel.equals(Vec2{}) {
				// The original pushes the player, not a stationary NPC.
				w.tilemap.resolve_tile_collision(actor.collision_rect(), mut player, player.local_collision(), Vec2{}, false)
				w.player.entity = player
			} else {
				w.tilemap.resolve_tile_collision(player.collision_rect(), mut actor, local, Vec2{}, false)
			}
		} else {
			other := w.entities[obstacle.id]
			w.tilemap.resolve_tile_collision(other.collision_rect(), mut actor, local, Vec2{}, false)
		}
	}
}
