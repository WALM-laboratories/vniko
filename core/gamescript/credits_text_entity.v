module gamescript

// Source: src/Entities/CreditsTextEntity.cs. Host localizes using the current map catalog and draws text.
pub struct CreditsTextEntity {
pub mut:
	entity            Entity
	text              string
	small_font        bool = true
	scale             int  = 2
	kill_after_update bool
}

pub fn new_credits_text_entity(event Event, small_font bool, scale int) CreditsTextEntity {
	mut e := new_entity(event)
	e.always_on_bottom = true
	e.never_hash = true
	e.event.pages = e.event.pages.clone()
	for mut p in e.event.pages {
		p.always_on_bottom = true
	}
	return CreditsTextEntity{
		entity:     e
		small_font: small_font
		scale:      scale
	}
}

// Select the initial page before capturing the text, just like the C# constructor.
// The displayed string stays fixed for the lifetime of this map entity.
pub fn load_credits_text_entity(event Event, world GameWorld) !CreditsTextEntity {
	mut c := new_credits_text_entity(event, event.name == '@text_small', 1)
	c.entity.spawned_on_collision = world.tilemap.tile_solid(Vec2{event.x, event.y})
	c.entity.refresh_page(world)!
	c.read_active_page()
	return c
}

pub fn (mut c CreditsTextEntity) read_active_page() {
	c.text = ''
	if c.entity.state.active && c.entity.commands.len > 0 {
		cmd := c.entity.commands[0]
		if cmd.code == 101 && cmd.parameters.len > 0 { c.text = cmd.parameters[0] }
	}
	c.kill_after_update = c.text.trim_space() == ''
}

pub fn (c CreditsTextEntity) draw_position(camera Vec2) ?Vec2 {
	if c.kill_after_update || !c.entity.state.active || c.text == '' { return none }
	mut p := c.entity.pixel_pos() - camera - Vec2{0, 8}
	if p.y < -16 || p.y > 256 { return none }
	if c.scale in [1, 2] { p = p.scale(2) }
	if c.scale == 1 {
		p.y += 12
		if c.small_font { p.y += 10 }
	}
	return p
}

pub fn (c CreditsTextEntity) texture_size(text_width int) Vec2 {
	return Vec2{text_width * c.scale + 4, 32}
}

pub const credits_entity_tint = GameColor{81, 33, 129, 255}
