module gamescript

import math

pub struct Player {
pub mut:
	entity             Entity
	footprint_timer    int
	roomba_force_timer int
	roomba_auto_timer  int
	wheel_squeak       bool
}

pub struct PlayerInput {
pub:
	up                  bool
	down                bool
	left                bool
	right               bool
	run                 bool
	default_run         bool
	stick               Vec2
	in_script           bool
	map_transition      bool
	menu_open           bool
	interaction_started bool
}

pub fn new_player(id int, pixel_x f32, pixel_y f32) Player {
	mut e := new_entity(Event{
		id:    id
		name:  'player'
		pages: [EventPage{ move_speed: 2, walk_anime: true }]
	})
	e.state.pos = Vec2{int(pixel_x * 256), int(pixel_y * 256)}
	e.old_pos = e.state.pos
	e.state.current_page_index = 0
	e.state.ignore_map_collision = false
	e.state.ignore_npc_collision = false
	e.graphic.opacity = 255
	e.move_animation = true
	return Player{
		entity: e
	}
}

pub fn (p Player) has_control(i PlayerInput) bool {
	return !i.in_script && !i.map_transition && !i.menu_open
}

pub fn (mut p Player) map_changed(id int, x f32, y f32) {
	p.entity.state.id = id
	p.entity.state.pos = Vec2{int(x * 256), int(y * 256)}
	if p.entity.state.move_route_forcing && p.entity.state.moving {
		p.entity.state.moving = false
		p.entity.state.move_target = p.entity.state.pos
	}
}

pub fn (mut p Player) movement_input(i PlayerInput, flags FlagManager, ctx FlagContext) {
	if !p.has_control(i) || i.interaction_started || flags.is_flag_set(11, ctx) {
		p.entity.state.vel = Vec2{}
		return
	}
	speed := if i.run != i.default_run { 512 } else { 256 }
	fixed_down := p.entity.direction_fix && p.entity.state.direction == .down
	horizontal_only := flags.is_flag_set(112, ctx) || flags.is_flag_set(146, ctx)
	mut v := Vec2{}
	if !i.stick.equals(Vec2{}) {
		v =
			Vec2{speed * clamp_int(i.stick.x, -100, 100) / 100, -speed * clamp_int(i.stick.y, -100, 100) / 100}
		if fixed_down {
			v.x = 0
			if v.y < 0 { v.y = 0 }
		}
		if math.abs(v.y) > math.abs(v.x) {
			p.select_movement_direction(if v.y < 0 { Direction.up } else { Direction.down })
		} else if math.abs(v.x) > math.abs(v.y) {
			p.select_movement_direction(if v.x < 0 { Direction.left } else { Direction.right })
		}
		if horizontal_only { v.y = 0 }
	} else {
		if i.up && !i.down && !fixed_down {
			if !flags.is_flag_set(flag_on_roomba, ctx) || !p.roomba_blocked(.up) || p.entity.state.vel.x == 0 {
				p.select_movement_direction(.up)
			}
			v.y = -speed
		} else if i.down && !i.up {
			if !flags.is_flag_set(flag_on_roomba, ctx) || !p.roomba_blocked(.down) || p.entity.state.vel.x == 0 {
				p.select_movement_direction(.down)
			}
			v.y = speed
		}
		if horizontal_only { v.y = 0 }
		if i.left && !i.right && !fixed_down {
			if !flags.is_flag_set(flag_on_roomba, ctx) || !p.roomba_blocked(.left) || v.y == 0 {
				p.select_movement_direction(.left)
			}
			v.x = -speed
		} else if i.right && !i.left && !fixed_down {
			if !flags.is_flag_set(flag_on_roomba, ctx) || !p.roomba_blocked(.right) || v.y == 0 {
				p.select_movement_direction(.right)
			}
			v.x = speed
		}
	}
	length := int(math.sqrt(f64(v.x) * v.x + f64(v.y) * v.y))
	if length > speed { v = v.scale(speed).div(length) }
	if flags.is_flag_set(flag_on_roomba, ctx) { v = direction_delta(p.entity.state.direction).scale(512) }
	p.entity.state.vel = v
}

// Player.cs resets both Roomba timers whenever input selects a direction,
// even when that direction is already selected.
fn (mut p Player) select_movement_direction(direction Direction) {
	p.roomba_force_timer = 0
	p.roomba_auto_timer = 0
	p.entity.state.direction = direction
}

fn (p Player) roomba_blocked(direction Direction) bool {
	return (p.entity.state.collision_direction & (1 << (int(direction) / 2))) != 0
}

// Player.Update: consume collision bits from the previous movement tick.
// Keep this after movement_input: C# changes direction for the next frame,
// without changing the velocity already selected for the current frame.
fn (mut p Player) tick_roomba_steering(input PlayerInput, flags FlagManager, ctx FlagContext, mut random RandomSource) {
	if !flags.is_flag_set(flag_on_roomba, ctx) || !p.has_control(input)
		|| input.interaction_started || flags.is_flag_set(11, ctx) || p.entity.state.move_route_forcing {
		return
	}
	direction := p.entity.state.direction
	if direction != .none && p.roomba_blocked(direction) {
		p.roomba_force_timer++
		if p.roomba_force_timer > 5 {
			p.roomba_force_timer = 0
			p.roomba_auto_timer = 0
			choices := if direction in [.up, .down] { [Direction.left, .right] } else { [Direction.up, .down] }
			p.entity.state.direction = choices[random.next_int(choices.len)]
		}
	}
	p.roomba_auto_timer++
	if p.roomba_auto_timer > 30 {
		p.roomba_auto_timer = 0
		choices := [Direction.up, .down, .left, .right]
		p.entity.state.direction = choices[random.next_int(choices.len)]
	}
}

pub fn (mut p Player) apply_movement(allowed Vec2) {
	p.entity.old_pos = p.entity.state.pos
	p.entity.state.pos = p.entity.state.pos + allowed
	p.entity.state.vel = allowed
}

fn (mut p Player) tick_walk_animation(input PlayerInput, m TileMapManager, flags FlagManager, ctx FlagContext, mut random RandomSource) AudioFile {
	if !p.has_control(input) {
		if p.entity.move_animation { p.entity.state.frame_index = 0 }
		return AudioFile{}
	}
	if flags.is_flag_set(11, ctx) || input.interaction_started { return AudioFile{} }
	delta := p.entity.state.pos - p.entity.old_pos
	if delta.equals(Vec2{}) {
		p.entity.state.frame_index = 0
		p.entity.state.frame_timer = 0
		p.footprint_timer = 0
		return AudioFile{}
	}
	p.entity.state.frame_timer++
	distance := math.min(int(math.sqrt(f64(delta.x) * delta.x + f64(delta.y) * delta.y)), 512)
	period := 10 - int(math.round(f64(distance) * 4 / 512))
	if p.entity.state.frame_timer < period { return AudioFile{} }
	p.entity.state.frame_timer = 0
	p.entity.state.frame_index = (p.entity.state.frame_index + 1) % 4
	if p.entity.state.frame_index % 2 == 0 { return AudioFile{} }
	step := m.step_sound(p.entity.pixel_pos())
	if step.names.len == 0 { return AudioFile{} }
	mut name := step.names[random.next_int(step.names.len)]
	volume := int((70 + random.next_int(21)) * step.volume)
	mut pitch := 85 + random.next_int(31)
	// Entity.CheckIfPlayFootstepSound: flag 112 replaces terrain steps
	// with alternating wheel squeaks while riding the minecart.
	if flags.is_flag_set(112, ctx) {
		name = 'wheel_squeak1'
		pitch = 120 + random.next_int(11)
		if p.wheel_squeak { pitch += 10 }
		p.wheel_squeak = !p.wheel_squeak
	}
	return AudioFile{
		name: name
		volume: volume
		pitch: pitch
	}
}
