// Source: src/Util/GameColor.cs
module gamescript

pub struct GameColor {
pub mut:
	r u8
	g u8
	b u8
	a u8
}

pub const color_white = GameColor{255, 255, 255, 255}
pub const color_black = GameColor{0, 0, 0, 255}
pub const color_zero = GameColor{}

pub fn (c GameColor) rf() f32 {
	return f32(c.r) / 255
}

pub fn (c GameColor) gf() f32 {
	return f32(c.g) / 255
}

pub fn (c GameColor) bf() f32 {
	return f32(c.b) / 255
}

pub fn (c GameColor) af() f32 {
	return f32(c.a) / 255
}

pub fn (c GameColor) equals(b GameColor) bool {
	return c.r == b.r && c.g == b.g && c.b == b.b && c.a == b.a
}
