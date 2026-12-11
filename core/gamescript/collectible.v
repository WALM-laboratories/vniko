module gamescript

// Source: src/Entities/Collectible.cs. Entity owns movement/page state.
pub struct Collectible {
pub mut:
	entity   Entity
	hovering bool
	theme_id string
}

pub fn new_collectible(event Event) Collectible {
	mut theme := ''
	if event.pages.len >= 3 && event.pages[2].condition.switch1_valid {
		n := event.pages[2].condition.switch1_id - 461
		if n >= 0 && n < 9 { theme = ['blue', 'teal', 'green', 'yellow', 'red', 'pink', 'orange',
				'white', 'rainbow'][n] }
	}
	return Collectible{
		entity:   new_entity(event)
		theme_id: theme
	}
}

pub struct CollectibleInput {
pub:
	camera             Vec2
	mouse              Vec2
	window_position    Vec2
	contents_size      Vec2 = Vec2{320, 240}
	fullscreen_rect    Rect
	maximized          bool
	can_mouse_interact bool
	in_script          bool
	clicked            bool
}

pub fn (c Collectible) hit_rect(camera Vec2) Rect {
	p := c.entity.pixel_pos() - camera
	return Rect{p.x - 12, p.y - 10, 24, 20}
}

pub fn (mut c Collectible) tick_hover(i CollectibleInput) !bool {
	c.hovering = false
	if !c.entity.state.active || i.in_script || (!i.maximized && !i.can_mouse_interact) {
		return false
	}
	rect := c.hit_rect(i.camera)
	if rect.x2() <= 0 || rect.x > 320 || rect.y2() <= 0 || rect.y > 240 { return false }
	mut mouse := i.mouse
	if i.maximized {
		f := i.fullscreen_rect
		if f.w <= 0 || f.h <= 0 { return false }
		mouse =
			Vec2{int(i64(mouse.x - f.x / 2) * 640 / f.w), int(i64(mouse.y - f.y / 2) * 480 / f.h)}
	} else {
		mouse = mouse - i.window_position - Vec2{2, 26}
	}
	c.hovering = Rect{0, 0, i.contents_size.x, i.contents_size.y}.is_vec2_in_rect(mouse)
		&& rect.is_vec2_in_rect(mouse)
	if c.hovering && i.clicked {
		c.entity.set_page(0, false)!
		return true
	}
	return false
}

// Collectible.cs uses three independent channel timers. Runtime-only state.
pub struct CollectibleAberration {
pub mut:
	timers [3]int
	offsets [3]Vec2
}

pub fn (mut a CollectibleAberration) tick(mut random RandomSource) {
	for i in 0 .. 3 {
		if a.timers[i] > 0 {
			a.timers[i]--
			if a.timers[i] == 0 { a.offsets[i] = Vec2{} }
		} else if random.next_int(100) + 1 < 33 {
			a.timers[i] = random.next_int(7) + 2
			a.offsets[i] = Vec2{random.next_int(3) - 1, random.next_int(3) - 1}
		}
	}
}

pub fn (e Entity) is_collectible() bool {
	return e.event.name.to_lower() == '!collectible'
}

pub fn (e Entity) collectible_theme_id() string {
	if e.event.pages.len >= 3 && e.event.pages[2].condition.switch1_valid {
		n := e.event.pages[2].condition.switch1_id - 461
		if n >= 0 && n < 9 {
			return ['blue', 'teal', 'green', 'yellow', 'red', 'pink', 'orange', 'white', 'rainbow'][n]
		}
	}
	return ''
}

pub fn (e Entity) collectible_hit_rect(camera Vec2) Rect {
	p := e.pixel_pos() - camera
	return Rect{p.x - 12, p.y - 10, 24, 20}
}

// The point is in the 320x240 game world viewport, not TWM or output pixels.
pub fn (e Entity) collectible_hit(camera Vec2, point Vec2) bool {
	if !e.state.active || !e.is_collectible() { return false }
	return point.x >= 0 && point.y >= 0 && point.x < 320 && point.y < 240
		&& e.collectible_hit_rect(camera).is_vec2_in_rect(point)
}

// Inverse of the destination rectangle used for compositing the game frame.
pub fn game_view_pointer(point Vec2, destination Rect) ?Vec2 {
	if destination.w <= 0 || destination.h <= 0 || point.x < destination.x
		|| point.y < destination.y || point.x >= destination.x2() || point.y >= destination.y2() {
		return none
	}
	return Vec2{int(i64(point.x - destination.x) * 320 / destination.w), int(i64(point.y - destination.y) * 240 / destination.h)}
}
