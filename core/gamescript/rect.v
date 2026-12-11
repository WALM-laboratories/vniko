// Source: Rect.cs
module gamescript

pub struct Rect {
pub mut:
	x int @[json: 'X']
	y int @[json: 'Y']
	w int @[json: 'W']
	h int @[json: 'H']
}

pub const rect_zero = Rect{}

pub fn (r Rect) xy() Vec2 {
	return Vec2{r.x, r.y}
}

pub fn (r Rect) x2() int {
	return r.x + r.w
}

pub fn (r Rect) y2() int {
	return r.y + r.h
}

pub fn (r Rect) is_vec2_in_rect(v Vec2) bool {
	return v.x >= r.x && v.x <= r.x2() && v.y >= r.y && v.y <= r.y2()
}

pub fn (r Rect) translated(b Vec2) Rect {
	return Rect{r.x + b.x, r.y + b.y, r.w, r.h}
}

pub fn (r Rect) shrink(b int) Rect {
	return Rect{r.x + b, r.y + b, r.w - 2 * b, r.h - 2 * b}
}

pub fn (r Rect) equals(b Rect) bool {
	return r.x == b.x && r.y == b.y && r.w == b.w && r.h == b.h
}
