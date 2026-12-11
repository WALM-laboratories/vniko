module gamescript

// NameInputMenu.cs uses physical pixels on the 640x480 game target.
pub fn (m NameInputMenu) letter_position(index Vec2) Vec2 {
	return Vec2{320 - m.width * 28 / 2 + index.x * 28, 180 + index.y * 32}
}

pub fn name_input_slot_position(index int) Vec2 {
	return Vec2{96 + index * 28, 48}
}

pub fn (m NameInputMenu) option_position(index int) Vec2 {
	return Vec2{if index == 0 { 320 - m.width * 28 / 2 } else { 320 + m.width * 28 / 2 - 80 }, 348}
}
