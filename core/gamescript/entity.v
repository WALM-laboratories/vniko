module gamescript

import math
import strconv

pub const entity_pixel_scale = 256
pub const entity_tile_scale = 4096

pub struct Entity {
pub mut:
	special_collision_parent int = -1
	never_hash bool
	static_tile_collision bool
	collectible_hovering bool
	collectible_aberration CollectibleAberration
	character_aberration CollectibleAberration
	state                EntitySaveData
	event                Event
	old_pos              Vec2
	original_direction   Direction
	original_frame       int
	move_type            int
	move_speed           int = 2
	move_frequency       int = 2
	move_animation       bool
	stop_animation       bool
	direction_fix        bool
	always_on_top        bool
	always_on_bottom     bool
	spawned_on_collision bool
	touching_player      bool
	graphic              EventGraphic
	trigger              int
	commands             []EventCommand
	locked               bool
	prelock_direction    Direction
	stored_route_index   int
	jump_count           int
	jump_peak            int
	jump_map_collision   bool
	jump_npc_collision   bool
}

pub fn tile_center(tile Vec2) Vec2 {
	return tile.scale(entity_tile_scale) + Vec2{2048, 2048}
}

pub fn new_entity(event Event) Entity {
	// Entity.HandleSpecialCollision: small pool sprite is shifted down 4 px.
	pos := tile_center(Vec2{event.x, event.y}) + Vec2{0, if event.name.to_lower() == '!smallpool' { 1024 } else { 0 }}
	return Entity{
		event:   event
		old_pos: pos
		state:   EntitySaveData{
			id:                   event.id
			pos:                  pos
			current_page_index:   -1
			active:               true
			ignore_map_collision: true
			ignore_npc_collision: true
		}
	}
}

pub fn (e Entity) current_tile() Vec2 {
	return e.state.pos.div(entity_tile_scale)
}

pub fn (e Entity) pixel_pos() Vec2 {
	return e.state.pos.div(entity_pixel_scale)
}

// C# Entity.Draw: visual jump offset in logical pixels, not collision coordinates.
pub fn (e Entity) jump_visual_height() int {
	if !e.state.jumping { return 0 }
	n := e.jump_count - e.jump_peak
	return (e.jump_peak * e.jump_peak - n * n) / 4
}

pub fn direction_delta(d Direction) Vec2 {
	return match d {
		.down { Vec2{0, 1} }
		.up { Vec2{0, -1} }
		.left { Vec2{-1, 0} }
		.right { Vec2{1, 0} }
		else { Vec2{} }
	}
}

pub fn opposite_direction(d Direction) Direction {
	return match d {
		.down { .up }
		.up { .down }
		.left { .right }
		.right { .left }
		else { .none }
	}
}

pub fn (mut e Entity) turn(d Direction) {
	if !e.direction_fix && d != .none {
		e.state.direction = d
		e.state.stop_timer = 0
	}
}

// C# Entity.Lock/Unlock: pause autonomous routes, not forced routes or
// frame animation. Save the direction only on the first interaction.
pub fn (mut e Entity) lock_for_interaction(player_pos Vec2) {
	if e.locked { return }
	e.prelock_direction = e.state.direction
	e.turn(direction_towards(player_pos - e.state.pos))
	e.locked = true
}

pub fn (mut e Entity) unlock_interaction() {
	if !e.locked { return }
	e.locked = false
	if !e.direction_fix && e.prelock_direction != .none {
		e.state.direction = e.prelock_direction
		e.prelock_direction = .none
	}
}

pub fn (mut e Entity) set_page(index int, tile_solid bool) ! {
	if index == e.state.current_page_index { return }
	if index < 0 || index >= e.event.pages.len { return error('invalid event page ${index}') }
	p := e.event.pages[index]
	e.state.current_page_index = index
	e.graphic = p.graphic
	e.always_on_top = p.always_on_top
	e.always_on_bottom = p.always_on_bottom || e.event.name.to_lower() in ['!bigpool', '!smallpool', '!generator', '!bed'] || e.event.name.to_lower().starts_with('pixel ') || (p.graphic.character_name.to_lower() == 'green_scenery1' && e.event.name == 'maize')
	through := p.through || (p.graphic.tile_id > 384 && !tile_solid)
	d := direction_from_code(p.graphic.direction)!
	if e.original_direction != d || p.direction_fix {
		e.state.direction = d
		e.original_direction = d
		e.prelock_direction = .none
	}
	if e.original_frame != p.graphic.pattern {
		e.state.frame_index = p.graphic.pattern
		e.original_frame = p.graphic.pattern
	}
	e.state.ignore_npc_collision = through
	e.state.ignore_map_collision = through || e.spawned_on_collision
	e.move_type = p.move_type
	e.move_speed = p.move_speed
	e.move_frequency = p.move_frequency
	e.state.move_route = p.move_route
	e.state.move_route_forcing = false
	e.state.move_route_index = 0
	e.direction_fix = p.direction_fix
	e.move_animation = p.walk_anime
	e.stop_animation = p.step_anime
	e.trigger = p.trigger
	e.commands = p.list.clone()
}

pub fn direction_from_code(code int) !Direction {
	return match code {
		0 { Direction.none }
		2 { Direction.down }
		4 { Direction.left }
		6 { Direction.right }
		8 { Direction.up }
		else { return error('invalid direction ${code}') }
	}
}

pub fn (mut e Entity) refresh_page(world GameWorld) ! {
	e.state.active = false
	for i := e.event.pages.len - 1; i >= 0; i-- {
		p := e.event.pages[i]
		c := p.condition
		if c.switch1_valid && !world.flags.is_flag_set(c.switch1_id, world.flag_context) { continue
		 }
		if c.switch2_valid && !world.flags.is_flag_set(c.switch2_id, world.flag_context) { continue
		 }
		if c.variable_valid && world.variables.get_variable(c.variable_id) < c.variable_value { continue
		 }
		if c.self_switch_valid && !world.self_switches.is_self_switch_set(world.map_file, e.state.id, c.self_switch_ch) { continue
		 }
		e.set_page(i, world.tilemap.tile_id_solid(p.graphic.tile_id))!
		e.state.active = true
		break
	}
}

pub fn (mut e Entity) begin_step(d Direction, passable bool) bool {
	e.turn(d)
	if !passable || d == .none { return false }
	e.state.move_target = tile_center(e.current_tile() + direction_delta(d))
	e.state.moving = true
	e.state.stop_timer = 0
	return true
}

pub fn (mut e Entity) begin_jump(delta Vec2, passable bool) bool {
	if delta.x != 0 || delta.y != 0 { e.turn(direction_towards(delta)) }
	if !passable && !delta.equals(Vec2{}) { return false }
	e.state.move_target = tile_center(e.current_tile() + delta)
	e.jump_peak = 10 + int(math.sqrt(f64(delta.x) * delta.x + f64(delta.y) * delta.y)) -
		e.move_speed
	e.jump_count = e.jump_peak * 2
	e.state.stop_timer = 0
	e.state.jumping = true
	e.jump_map_collision = e.state.ignore_map_collision
	e.jump_npc_collision = e.state.ignore_npc_collision
	e.state.ignore_map_collision = true
	e.state.ignore_npc_collision = true
	return true
}

pub fn direction_towards(delta Vec2) Direction {
	if math.abs(delta.x) > math.abs(delta.y) { return if delta.x < 0 {
			Direction.left
		} else {
			Direction.right
		}
	 }
	return if delta.y < 0 { Direction.up } else { Direction.down }
}

fn axis_step(pos int, target int, speed int) int {
	return clamp_int(target - pos, -speed, speed)
}

pub fn (mut e Entity) tick_motion() {
	if !e.state.active { return }
	if e.state.jumping {
		e.jump_count--
		if e.jump_count <= 0 {
			e.jump_peak = 0
			e.state.jumping = false
			e.state.pos = e.state.move_target
			e.state.ignore_map_collision = e.jump_map_collision
			e.state.ignore_npc_collision = e.jump_npc_collision
		} else {
			e.state.pos = Vec2{(e.state.pos.x * e.jump_count + e.state.move_target.x) / (
				e.jump_count + 1), (e.state.pos.y * e.jump_count + e.state.move_target.y) / (
				e.jump_count + 1)}
		}
		e.old_pos = e.state.pos
		e.state.pos = e.state.pos + e.state.vel
	} else if e.state.moving {
		if e.move_animation || e.stop_animation { e.state.frame_timer++ }
		if e.old_pos.equals(e.state.pos) {
			e.state.move_stuck_timer++
			e.state.stop_timer = 1
		} else {
			e.state.move_stuck_timer = 0
			e.state.stop_timer = 0
		}
		speed := 16 * (2 << clamp_int(e.move_speed, 0, 20))
		e.state.vel = Vec2{axis_step(e.state.pos.x, e.state.move_target.x, speed), axis_step(e.state.pos.y,
			e.state.move_target.y, speed)}
		e.old_pos = e.state.pos
		e.state.pos = e.state.pos + e.state.vel
		if e.state.pos.equals(e.state.move_target)
			|| (e.state.move_stuck_timer > 30 && !e.state.move_route_forcing && e.move_type != 3) {
			e.state.move_stuck_timer = 0
			e.state.moving = false
			e.state.vel = Vec2{}
			e.state.stop_timer = 0
		}
	} else {
		e.state.vel = Vec2{}
		e.state.frame_timer++
		e.state.stop_timer++
		e.old_pos = e.state.pos
	}
	mut threshold := 18 - e.move_speed * 2
	if !e.stop_animation { threshold = threshold * 2 / 3 }
	if e.state.frame_timer > threshold {
		e.state.frame_timer = 0
		e.state.frame_index = if !e.stop_animation && e.state.stop_timer > 0 {
			e.original_frame
		} else {
			(e.state.frame_index + 1) % 4
		}
	}
}

pub fn (mut e Entity) force_route(route MoveRoute) {
	if !e.state.move_route_forcing {
		e.state.stored_move_route = e.state.move_route
		e.stored_route_index = e.state.move_route_index
	}
	e.state.move_route = route
	e.state.move_route_index = 0
	e.state.move_route_forcing = true
	// C# ForceMoveRoute cancels the previous wait/stuck state before MoveTypeCustom.
	e.prelock_direction = .none
	e.state.wait_timer = 0
	if e.state.move_stuck_timer > 0 {
		e.state.move_stuck_timer = 0
		e.state.moving = false
		e.state.vel = Vec2{}
		e.state.stop_timer = 0
	}
}

pub fn (mut e Entity) tick_route(mut world GameWorld, mut random RandomSource) ! {
	if e.state.wait_timer > 0 {
		e.state.wait_timer--
		return
	}
	if e.state.moving || e.state.jumping { return }
	if !e.state.move_route_forcing
		&& (e.locked || e.state.stop_timer <= (40 - e.move_frequency * 2) * (6 - e.move_frequency)) {
		return
	}
	if !e.state.move_route_forcing && e.move_type != 3 {
		e.tick_autonomous_move(mut world, mut random)
		return
	}
	route := e.state.move_route or { return }
	for e.state.move_route_index < route.list.len {
		c := route.list[e.state.move_route_index]
		if c.code == 0 {
			if route.repeating {
				e.state.move_route_index = 0
				// C# repeat branch does not reset stopTimer.
				return
			} else if e.state.move_route_forcing {
				e.state.move_route_forcing = false
				e.state.move_route = e.state.stored_move_route
				e.state.move_route_index = e.stored_route_index
				e.state.stored_move_route = none
			}
			e.state.stop_timer = 0
			return
		}
		if c.code >= 1 && c.code <= 14 {
			mut d := e.state.direction
			mut delta := Vec2{}
			match c.code {
				1, 2, 3, 4 {
					d = [Direction.down, .left, .right, .up][c.code - 1]
					delta = direction_delta(d)
				}
				5, 6, 7, 8 {
					delta = [Vec2{-1, 1}, Vec2{1, 1}, Vec2{-1, -1},
						Vec2{1, -1}][c.code - 5]
				}
				9 {
					d = [Direction.down, .left, .right, .up][random.next_int(4)]
					delta = direction_delta(d)
				}
				10, 11 {
					d = direction_towards(world.player_tile() - e.current_tile())
					if c.code == 11 { d = opposite_direction(d) }
					delta = direction_delta(d)
				}
				12 {
					delta = direction_delta(d)
				}
				13 {
					delta = direction_delta(opposite_direction(d))
				}
				14 {
					delta = Vec2{route_int(c, 0)!, route_int(c, 1)!}
				}
				else {}
			}

			pass := if c.code >= 5 && c.code <= 8 {
				world.diagonal_passable(e, delta)
			} else {
				world.passable(e, e.current_tile() + delta)
			}
			if c.code == 14 {
				e.begin_jump(delta, pass)
			} else if c.code >= 5 && c.code <= 8 {
				// Original diagonal routes reverse only a conflicting facing direction.
				if !e.direction_fix {
					if (delta.x < 0 && e.state.direction == .right) || (delta.x > 0 && e.state.direction == .left) || (delta.y < 0 && e.state.direction == .down) || (delta.y > 0 && e.state.direction == .up) {
						e.state.direction = opposite_direction(e.state.direction)
					}
				}
				if pass {
					e.state.move_target = tile_center(e.current_tile() + delta)
					e.state.moving = true
					e.state.stop_timer = 0
				}
			} else {
				e.turn(d)
				if pass {
					e.state.move_target = tile_center(e.current_tile() + delta)
					e.state.moving = true
					e.state.stop_timer = 0
					world.emit_footprint(e)
				}
			}
			if route.skippable || e.state.moving || e.state.jumping { e.state.move_route_index++ }
			return
		}
		match c.code {
			15 {
				e.state.wait_timer = route_int(c, 0)! * 2 - 1
				e.state.move_route_index++
				return
			}
			16, 17, 18, 19 {
				e.turn([Direction.down, .left, .right, .up][c.code - 16])
			}
			20, 21, 22, 23, 24, 25, 26 {
				dirs := [Direction.down, .left, .up, .right]
				idx := dirs.index(e.state.direction)
				d := match c.code {
					20 { dirs[(idx + 5) % 4] }
					21 { dirs[(idx + 3) % 4] }
					22 { opposite_direction(e.state.direction) }
					23 { dirs[(idx + 4 + if random.next_int(2) == 0 { 1 } else { -1 }) % 4] }
					24 { dirs[random.next_int(4)] }
					25 { direction_towards(world.player_tile() - e.current_tile()) }
					else { opposite_direction(direction_towards(world.player_tile() - e.current_tile())) }
				}

				e.turn(d)
			}
			27 {
				world.flags.set_flag(route_int(c, 0)!)
			}
			28 {
				world.flags.unset_flag(route_int(c, 0)!)
			}
			29 {
				e.move_speed = route_int(c, 0)!
			}
			30 {
				e.move_frequency = route_int(c, 0)!
			}
			31 {
				e.move_animation = true
			}
			32 {
				e.move_animation = false
				if !e.stop_animation { e.state.frame_index = e.original_frame }
			}
			33 {
				e.stop_animation = true
			}
			34 {
				e.stop_animation = false
				if !e.move_animation { e.state.frame_index = e.original_frame }
			}
			35 {
				e.direction_fix = true
			}
			36 {
				e.direction_fix = false
			}
			37 {
				e.state.ignore_map_collision = true
				e.state.ignore_npc_collision = true
			}
			38 {
				e.state.ignore_map_collision = e.spawned_on_collision
				e.state.ignore_npc_collision = false
			}
			39 {
				e.always_on_top = true
			}
			40 {
				e.always_on_top = false
			}
			41 {
				e.graphic.tile_id = 0
				e.graphic.character_name = c.parameters[0] or { return error('missing graphic') }
				e.graphic.character_hue = route_int(c, 1)!
				e.state.direction = direction_from_code(route_int(c, 2)!)!
				frame := route_int(c, 3)!
				if frame != e.original_frame {
					e.original_frame = frame
					e.state.frame_index = frame
				}
				if e.graphic.character_name.to_lower() == 'green_scenery1' && e.event.name == 'maize' { e.always_on_bottom = true }
			}
			42 {
				e.graphic.opacity = route_int(c, 0)!
			}
			43 {
				e.graphic.blend_type = route_int(c, 0)!
			}
			44 {
				world.effects << GameEffect{
					kind:  'audio'
					code: 250
					audio: c.audio_file
				}
			}
			45 {
				s := c.parameters[0] or { return error('missing route script') }
				match s {
					'straighten' {
						e.state.move_target = tile_center(e.current_tile())
					}
					'move_to_this_npc' {
						if target := world.entities[world.main_triggering_entity_id] {
							delta := target.current_tile() - e.current_tile()
							if !delta.equals(Vec2{}) {
								e.turn(direction_towards(delta))
								e.state.move_target = tile_center(target.current_tile())
								e.state.moving = true
								e.state.stop_timer = 0
							}
						}
						e.state.move_route_index++
						return
					}
					'step_fwd_no_snap' {
						e.state.move_target = e.state.pos +
							direction_delta(e.state.direction).scale(4096)
					}
					else {
						return error('unsupported move script ${s}')
					}
				}

				e.state.moving = true
				e.state.stop_timer = 0
				e.state.move_route_index++
				return
			}
			else {
				return error('unsupported move code ${c.code}')
			}
		}

		e.state.move_route_index++
		if c.code >= 16 && c.code <= 26 { return }
	}
}

fn route_int(c MoveCommand, i int) !int {
	return strconv.atoi(c.parameters[i] or { return error('missing route parameter ${i}') })!
}

pub fn (mut e Entity) restore(data EntitySaveData, version int, tile_solid bool) ! {
	if data.current_page_index >= 0 { e.set_page(data.current_page_index, tile_solid)! }
	old_route := e.state.move_route
	// Old port saves can contain the pre-conversion collision flags for a
	// static object still at its map-initialized position.
	static_at_spawn := e.static_tile_collision && e.state.pos.equals(data.pos)
	e.state = data
	if static_at_spawn && !data.move_route_forcing && !data.jumping && !data.moving {
		e.state.ignore_map_collision = true
		e.state.ignore_npc_collision = true
	}
	if version < 1 {
		e.state.move_route = old_route
		e.state.move_route_forcing = false
		e.state.stored_move_route = none
	}
	e.old_pos = e.state.pos
	// C# save model does not retain jump counters; restore them separately if available.
}

fn clamp_int(v int, lo int, hi int) int {
	return if v < lo {
		lo
	} else if v > hi {
		hi
	} else {
		v
	}
}

pub fn (mut e Entity) set_tile(tile Vec2) {
	e.state.pos = tile_center(tile)
	e.state.moving = false
	e.state.move_target = e.state.pos
	e.state.vel = Vec2{}
}

// Entity.GetPixelBottom: priority of a tile entity takes precedence over top/bottom flags.
pub fn (e Entity) draw_bottom(m TileMapManager) int {
 r := e.local_collision()
 bottom := e.pixel_pos().y + r.y + r.h
 if e.graphic.tile_id > 384 {
  priority := int(m.tile_priority(e.graphic.tile_id))
  return if priority == 0 { -2147483648 } else { bottom + (priority - 1) * 16 }
 }
 if e.always_on_bottom { return -2147483648 }
 if e.always_on_top { return 2147483647 }
 return bottom
}
