module gamescript

// Source: src/Menus/FastTravelMenu.cs. The host supplies image dimensions and consumes transfers.
pub struct FastTravelMenuInput {
pub:
	up      bool
	down    bool
	left    bool
	right   bool
	confirm bool
	cancel  bool
}

pub struct FastTravelMenuAction {
pub mut:
	sound           string
	fade_to_black   bool
	fade_from_black bool
	transfer        ?FastTravelLocation
}

// FastTravelMenu.cs: fade the map tone, not the completed framebuffer.
// The actor lightmap pass uses tone_zero and therefore remains emissive.
pub fn (a FastTravelMenuAction) apply_screen_tone(mut visual MapVisualState) {
	if a.fade_to_black {
		visual.set_tone(tone_black, 30)
	} else if a.fade_from_black {
		visual.set_tone(tone_zero, 30)
	}
}

pub struct FastTravelMenu {
pub mut:
	state          MenuState
	opacity        int
	fade_timer     int
	current_map    int
	current_option int
	options        []FastTravelLocation
	minimap        []MinimapInfo
	edges          map[string][]MinimapEdge
	image_sizes    map[string]Vec2
	current_edges  []MinimapEdge
	selected       ?FastTravelLocation
	cursor         Vec2
	cursor_start   Vec2
	cursor_target  Vec2
	cursor_timer   int
	shake_timer    int
	shake          Vec2
	arrow_timer    int
	red_channel    AberrationState
	green_channel  AberrationState
	blue_channel   AberrationState
	minimap_glitches []GlitchEffect
}

pub fn (mut m FastTravelMenu) open(manager FastTravelManager, map_id int, sizes map[string]Vec2) ! {
	m.options = manager.current_fast_travels()
	if m.options.len == 0 { return error('no unlocked fast travel destination') }
	m.minimap = manager.current_minimap()
	m.edges = manager.current_minimap_edges()
	m.image_sizes = sizes.clone()
	m.current_map = map_id
	m.current_option = if m.options.any(it.map_id == map_id) { map_id } else { m.options[0].map_id }
	m.state = .opening
	m.opacity = 0
	m.selected = none
	m.fade_timer = 0
	m.set_target()
	m.cursor = m.cursor_target
	m.cursor_timer = 0
}

fn (mut m FastTravelMenu) set_target() {
	for p in m.minimap {
		if p.map_id == m.current_option {
			m.cursor_start = m.cursor
			m.cursor_target = if p.has_warp() {
				p.warp_point
			} else {
				p.offset + m.image_sizes[p.image].div(2)
			}
			m.cursor_timer = 20
			m.shake_timer = 4
			break
		}
	}
	m.current_edges.clear()
	for e in m.edges[m.current_option.str()] {
		if m.options.any(it.map_id == e.id) { m.current_edges << e }
	}
}

pub fn (mut m FastTravelMenu) tick(i FastTravelMenuInput) FastTravelMenuAction {
	mut action := FastTravelMenuAction{}
	match m.state {
		.opening {
			m.opacity += 20
			if m.opacity >= 255 {
				m.opacity = 255
				m.state = .open
			}
		}
		.closing {
			m.opacity -= 20
			if m.opacity <= 0 {
				m.opacity = 0
				if s := m.selected {
					if s.map_id != m.current_map {
						m.state = .fast_travel_fade_out
						m.fade_timer = 0
						action.fade_to_black = true
					} else {
						m.state = .closed
					}
				} else {
					m.state = .closed
				}
			}
		}
		.fast_travel_fade_out {
			m.fade_timer++
			if m.fade_timer >= 30 {
				action.transfer = m.selected
				action.fade_from_black = true
				m.state = .fast_travel_fade_in
				m.fade_timer = 0
			}
		}
		.fast_travel_fade_in {
			m.fade_timer++
			if m.fade_timer >= 30 {
				m.state = .closed
				m.fade_timer = 0
			}
		}
		.open {
			mut directions := []EdgeDirection{}
			if i.up { directions << EdgeDirection.up }
			if i.down { directions << EdgeDirection.down }
			if i.left { directions << EdgeDirection.left }
			if i.right { directions << EdgeDirection.right }
			mut id := m.current_option
			for d in directions {
				for e in m.current_edges {
					if e.direction == d {
						id = e.id
						break
					}
				}
				if id != m.current_option { break
				 }
			}
			if id != m.current_option {
				m.current_option = id
				m.set_target()
				action.sound = 'menu_cursor'
			}
			if i.confirm {
				for s in m.options {
					if s.map_id == m.current_option {
						m.selected = s
						m.state = .closing
						m.opacity = 255
						action.sound = 'menu_decision'
						break
					}
				}
			} else if i.cancel {
				m.selected = none
				m.state = .closing
				m.opacity = 255
				action.sound = 'menu_cancel'
			}
		}
		.closed {}
	}

	if m.state == .closed { return action }
	if m.cursor_timer > 0 {
		m.cursor_timer--
		m.cursor = Vec2{ease_in(m.cursor_start.x, m.cursor_target.x, 20 - m.cursor_timer, 20), ease_in(m.cursor_start.y,
			m.cursor_target.y, 20 - m.cursor_timer, 20)}
	}
	if m.shake_timer > 0 {
		m.shake_timer--
		m.shake = Vec2{0, m.shake_timer % 2 * 2 - 1}
	} else {
		m.shake = Vec2{}
	}
	m.arrow_timer = (m.arrow_timer + 1) % 40
	return action
}

pub fn (m FastTravelMenu) arrows() []SpriteDraw {
	mut out := []SpriteDraw{}
	n := m.arrow_timer / 20
	for e in m.current_edges {
		offset := match e.direction {
			.up { Vec2{-8, -24 - n} }
			.down { Vec2{-8, n} }
			.left { Vec2{-20 - n, -12} }
			.right { Vec2{4 + n, -12} }
		}

		out << SpriteDraw{
			asset:    'ui/minimap/small_arrows'
			position: m.cursor + offset
			source:   Rect{int(e.direction) * 16, 0, 16, 16}
			opacity:  f32(m.opacity) / 255
		}
	}
	return out
}

// One visual timer per minimap piece, including the original placeholder pieces.
pub fn (mut m FastTravelMenu) init_visuals(mut rng RandomSource) ! {
	m.minimap_glitches.clear()
	for entry in m.minimap {
		size := if entry.map_id <= 0 { Vec2{16, 16} } else { m.image_sizes[entry.image] }
		m.minimap_glitches << new_glitch_effect(size, 50, 60, 180, 20, mut rng)!
	}
}

// Update independently of the chromatic-aberration setting, as in C#.
pub fn (mut m FastTravelMenu) tick_visuals(solstice bool, mut rng RandomSource) {
	if m.state == .closed { return }
	strength := if solstice { 2 } else { 1 }
	m.red_channel.update(mut rng, strength, 33)
	m.blue_channel.update(mut rng, strength, 33)
	m.green_channel.update(mut rng, strength, 33)
	if solstice {
		for mut effect in m.minimap_glitches {
			effect.tick(mut rng)
		}
	}
}

pub fn (m FastTravelMenu) channel_offsets() []Vec2 {
	return [m.red_channel.offset, m.green_channel.offset, m.blue_channel.offset]
}
