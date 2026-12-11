module gamescript

// HueShader uses a linear RGB multiplier; alpha is deliberately unchanged.
pub fn brightness_channel(value u8, percent int) u8 {
	return u8(clamp_int((int(value) * clamp_int(percent, 50, 150) + 50) / 100, 0, 255))
}
