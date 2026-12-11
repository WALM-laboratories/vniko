module gamescript

// Optional engine integration contract for the manually adapted core only.
// No implementation, native handles, external libraries or operating-system calls.
// next_int returns 0 <= n < upper_exclusive; next_unit returns 0 <= n < 1.
pub interface RandomSource {
mut:
	next_int(upper_exclusive int) int
	next_unit() f32
}

@[json_as_number]
pub enum BlendMode {
	disabled = 0
	normal
	additive
	special_transition
	linear_stretch
	dither
}

pub struct SpriteDraw {
pub:
	asset    string
	position Vec2
	source   Rect
	scale_x  f32 = 1.0
	scale_y  f32 = 1.0
	opacity  f32 = 1.0
	hue      int
	blend    BlendMode = .normal
}

pub struct TiledDraw {
pub:
	asset   string
	offset  Vec2
	source  Rect
	opacity f32       = 1.0
	blend   BlendMode = .normal
	tone    GameTone
	hue     int
	scale   int = 1
}
