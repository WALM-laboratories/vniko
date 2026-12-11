// Source: src/FilmPuzzleManager.cs
module gamescript

pub struct FilmPuzzleManager {
mut:
	active bool
	left   int
	upper  int
	right  int = 320
	down   int = 240
}

pub fn (mut m FilmPuzzleManager) update(window_pos Vec2, screen_size Vec2) {
	if !m.active { return }
	pos := window_pos + Vec2{2, 26}
	if -pos.x > m.left { m.left = -pos.x }
	if -pos.y > m.upper { m.upper = -pos.y }
	if screen_size.x - pos.x < m.right { m.right = screen_size.x - pos.x }
	if screen_size.y - 30 - pos.y < m.down { m.down = screen_size.y - 30 - pos.y }
}

pub fn (m FilmPuzzleManager) has_puzzle_been_cleared() bool {
	return m.right - m.left <= 0 || m.down - m.upper <= 0
}

pub fn (mut m FilmPuzzleManager) puzzle_begin() {
	m.left = 0
	m.upper = 0
	m.right = 320
	m.down = 240
	m.active = true
}

pub fn (mut m FilmPuzzleManager) puzzle_end() {
	m.active = false
}

pub struct FilmDraw {
pub:
	texture string
	pos     Vec2
	source  Rect
}

pub fn (m FilmPuzzleManager) draw_state() ?FilmDraw {
	if !m.active || m.has_puzzle_been_cleared() { return none }
	return FilmDraw{'pictures/numbersheet', Vec2{m.left * 2, m.upper * 2}, Rect{m.left * 2, m.upper * 2, (m.right - m.left) * 2, (m.down - m.upper) * 2}}
}
