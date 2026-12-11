module gamescript

// TransitionShader.xnb (MGFX OpenGL fragment shader):
// y = a - (1-a)*0.15625; out.a = 1 - 6.4*(min(1.15625*a,max(mask.r,y))-y).
// Texture target is UNORM RGBA, as in GraphicsManager.DrawMapTransitionFrame.
pub const special_transition_frames = 40

pub fn transition_mask_alpha(red u8, opacity u8) u8 {
	a := f32(opacity) / 255
	r := f32(red) / 255
	y := a - (1 - a) * 0.15625
	lo := if r > y { r } else { y }
	hi := if lo < 1.15625 * a { lo } else { 1.15625 * a }
	v := (1 - (hi - y) * 6.4) * 255
	return u8(if v < 0 {
		f32(0)
	} else if v > 255 {
		f32(255)
	} else {
		v + 0.5
	})
}

// RGB belongs to the saved frame; the shader replaces, not multiplies, alpha.
// Keep source RGB in place and update only alpha through a 256-entry LUT.
pub fn apply_transition_mask(mut rgba []u8, red []u8, opacity u8) ! {
	if rgba.len % 4 != 0 || rgba.len / 4 != red.len {
		return error('transition mask dimensions mismatch')
	}
	mut lut := [256]u8{}
	for i in 0 .. 256 {
		lut[i] = transition_mask_alpha(u8(i), opacity)
	}
	for i, value in red {
		rgba[i * 4 + 3] = lut[value]
	}
}
