// Source: Vec2.cs
module gamescript

pub struct Vec2 {
pub mut:
	x int @[json: 'X']
	y int @[json: 'Y']
}

pub const vec2_zero = Vec2{}

pub fn (a Vec2) + (b Vec2) Vec2 {
	return Vec2{a.x + b.x, a.y + b.y}
}

pub fn (a Vec2) - (b Vec2) Vec2 {
	return Vec2{a.x - b.x, a.y - b.y}
}

pub fn (a Vec2) * (b Vec2) Vec2 {
	return Vec2{a.x * b.x, a.y * b.y}
}

pub fn (a Vec2) scale(b int) Vec2 {
	return Vec2{a.x * b, a.y * b}
}

pub fn (a Vec2) div(b int) Vec2 {
	return Vec2{a.x / b, a.y / b}
}

pub fn (a Vec2) equals(b Vec2) bool {
	return a.x == b.x && a.y == b.y
}
