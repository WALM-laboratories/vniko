// Source: src/Util/GameTone.cs
module gamescript

pub struct GameTone {
pub mut:
	r i16
	g i16
	b i16
}

pub const tone_zero = GameTone{}
pub const tone_white = GameTone{255, 255, 255}
pub const tone_black = GameTone{-255, -255, -255}

pub fn (a GameTone) + (b GameTone) GameTone {
	return GameTone{i16(a.r + b.r), i16(a.g + b.g), i16(a.b + b.b)}
}

pub fn (a GameTone) scale(b f32) GameTone {
	return GameTone{i16(f32(a.r) * b), i16(f32(a.g) * b), i16(f32(a.b) * b)}
}

pub fn (a GameTone) equals(b GameTone) bool {
	return a.r == b.r && a.g == b.g && a.b == b.b
}
