module core

// Camera is the view scroll for a tile map. Everything is in pixels
// (tiles are tile_size px); the core owns the math only — the exporter
// maps screen pixels onto its own backbuffer.
pub struct Camera {
pub:
	scroll_x int
	scroll_y int
	view_w   int
	view_h   int
}

// PlayerState is the kernel's notion of the avatar tile position and
// facing. Movement is clamped to the map grid (16x16); no OS calls.
pub enum Facing {
	up
	down
	left
	right
}

pub struct PlayerState {
pub:
	tile_x int
	tile_y int
	facing Facing
}

// camera_center centers the view on a tile (px center), clamped so the
// viewport never leaves the map. Map sizes are in tiles.
pub fn camera_center(focus_tile_x int, focus_tile_y int, map_w_tiles int, map_h_tiles int, view_w int, view_h int) Camera {
	cx := focus_tile_x * tile_size + tile_size / 2
	cy := focus_tile_y * tile_size + tile_size / 2
	mut max_x := map_w_tiles * tile_size - view_w
	mut max_y := map_h_tiles * tile_size - view_h
	if max_x < 0 {
		max_x = 0
	}
	if max_y < 0 {
		max_y = 0
	}
	mut sx := cx - view_w / 2
	mut sy := cy - view_h / 2
	if sx < 0 {
		sx = 0
	}
	if sy < 0 {
		sy = 0
	}
	if sx > max_x {
		sx = max_x
	}
	if sy > max_y {
		sy = max_y
	}
	return Camera{
		scroll_x: sx
		scroll_y: sy
		view_w:   view_w
		view_h:   view_h
	}
}

// tile_to_screen maps a tile coordinate to screen px (origin of the tile).
pub fn (c Camera) tile_to_screen(tx int, ty int) (int, int) {
	return tx * tile_size - c.scroll_x, ty * tile_size - c.scroll_y
}

// screen_to_tile maps screen px back to a tile coordinate (floor).
pub fn (c Camera) screen_to_tile(sx int, sy int) (int, int) {
	return (sx + c.scroll_x) / tile_size, (sy + c.scroll_y) / tile_size
}

// player_state constructs a kernel avatar at (tile_x,tile_y) facing f.
pub fn player_state(tile_x int, tile_y int, f Facing) PlayerState {
	return PlayerState{
		tile_x: tile_x
		tile_y: tile_y
		facing: f
	}
}

// move returns a new state stepped by (dx,dy) tiles, clamped to the map.
// collides is the optional collision layer from core.parse_tmx_collisions:
// a step is blocked when any object rect (x,y,w,h in Tiled px, 16x16 per
// tile) intersects the target tile rect. map2 has 0 objects (no walls in
// gamedata) — the clamp is the boundary; map5/map183 have 2 each.
pub fn (p PlayerState) move(dx int, dy int, map_w_tiles int, map_h_tiles int, collides []CollisionLayer) PlayerState {
	mut nx := p.tile_x + dx
	mut ny := p.tile_y + dy
	if nx < 0 {
		nx = 0
	}
	if ny < 0 {
		ny = 0
	}
	if nx >= map_w_tiles {
		nx = map_w_tiles - 1
	}
	if ny >= map_h_tiles {
		ny = map_h_tiles - 1
	}
	// object collision: target tile rect vs each object rect (px -> tile)
	if collides.len > 0 {
		tx0 := nx * tile_size
		ty0 := ny * tile_size
		for cl in collides {
			for o in cl.objs {
				ox0 := o.x
				oy0 := o.y
				ox1 := o.x + if o.w > 0 { o.w } else { tile_size }
				oy1 := o.y + if o.h > 0 { o.h } else { tile_size }
				if tx0 < ox1 && tx0 + tile_size > ox0 && ty0 < oy1 && ty0 + tile_size > oy0 {
					// blocked: keep the pre-move position
					nx = p.tile_x
					ny = p.tile_y
					break
				}
			}
		}
	}
	mut facing := p.facing
	if dx > 0 {
		facing = .right
	} else if dx < 0 {
		facing = .left
	} else if dy > 0 {
		facing = .down
	} else if dy < 0 {
		facing = .up
	}
	return PlayerState{
		tile_x: nx
		tile_y: ny
		facing: facing
	}
}

// SceneState is the kernel's scene lifecycle. One enum for every
// exporter (plan 3.1): the machine lives in core (no OS calls), the
// exporters drive it from their own event loop. Runner (3.2) plugs
// into .start/.transfer; the display loop gates movement on .start.
pub enum SceneState {
	init
	start
	menu
	pause
	transfer
	end
}

// Scene is the per-map scene machine: current state + transition book
// keeping (how many steps happened — headless-visible, not a stub).
pub struct Scene {
pub mut:
	state         SceneState
	transitions   int
	blocked_moves int
}

// scene_init constructs the machine in INIT — the boot state every
// exporter starts from before the first frame.
pub fn scene_init() Scene {
	return Scene{
		state: .init
	}
}

// advance runs the automatic boot transition INIT -> START (the only
// auto edge; every other edge is an explicit enter() from the runner
// or the exporter). Returns true when the edge was taken.
pub fn (mut s Scene) advance() bool {
	if s.state == .init {
		s.state = .start
		s.transitions++
		return true
	}
	return false
}

// enter sets an explicit state (menu/pause/transfer/end from 3.2 events
// or the exporter's quit path). Counts the transition.
pub fn (mut s Scene) enter(st SceneState) {
	if s.state != st {
		s.transitions++
	}
	s.state = st
}

// can_move gates grid movement: only the .start scene lets the avatar
// walk (plan 2.2 input + 3.1 machine). Proves the machine steers
// behaviour, not just stores an enum.
pub fn (s Scene) can_move() bool {
	return s.state == .start
}

// is_end reports whether the scene reached the terminal state (the
// exporter keeps rendering the last frame but the loop is done).
pub fn (s Scene) is_end() bool {
	return s.state == .end
}
