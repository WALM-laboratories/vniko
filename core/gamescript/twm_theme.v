// Source: src/TWM/TWMTheme.cs
module gamescript

import math

pub const default_theme = 'purple'

pub struct TwmTheme {
pub mut:
	id              string
	display_name    string @[json: 'displayName']
	primary         GameColor
	primary_variant GameColor @[json: 'primaryVariant']
	background      GameColor
mut:
	original_primary     GameColor @[skip]
	original_variant     GameColor @[skip]
	originals_set        bool      @[skip]
	rainbow_cycle_offset f32       @[skip]
}

pub fn (t TwmTheme) primary_color(alpha u8) GameColor {
	return GameColor{t.primary.r, t.primary.g, t.primary.b, alpha}
}

pub fn (t TwmTheme) variant_color(alpha u8) GameColor {
	return GameColor{t.primary_variant.r, t.primary_variant.g, t.primary_variant.b, alpha}
}

pub fn (t TwmTheme) background_color(alpha u8) GameColor {
	return GameColor{t.background.r, t.background.g, t.background.b, alpha}
}

fn hue_channel(x f32) u8 {
	return u8(math.clamp(x, f32(0), f32(1)) * 255)
}

fn hue_color(c GameColor, angle f32, alpha u8) GameColor {
	rgb := apply_hue(Vec3{c.rf(), c.gf(), c.bf()}, angle)
	return GameColor{hue_channel(rgb.x), hue_channel(rgb.y), hue_channel(rgb.z), alpha}
}

pub fn (mut t TwmTheme) update() {
	if t.id != 'rainbow' { return }
	if !t.originals_set {
		t.original_primary = t.primary
		t.original_variant = t.primary_variant
		t.originals_set = true
	}
	t.rainbow_cycle_offset += 0.02
	if f64(t.rainbow_cycle_offset) > math.pi * 2 { t.rainbow_cycle_offset -= f32(math.pi * 2) }
	t.primary = hue_color(t.original_primary, t.rainbow_cycle_offset, t.primary.a)
	t.primary_variant = hue_color(t.original_variant, t.rainbow_cycle_offset, t.primary_variant.a)
}
