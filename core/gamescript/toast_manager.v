module gamescript

pub struct Toast {
pub mut:
	timer int = 200
	icon  string
	lines []string
}

pub struct ToastManager {
pub mut:
	active        []Toast
	pending       []Toast
	card_offset   int
	release_timer int
}

pub fn (mut m ToastManager) add(icon string, text string) {
	m.pending << Toast{
		icon:  if icon == '' { '' } else { 'the_world_machine/' + icon }
		lines: text.split('\n')
	}
}

pub fn (m ToastManager) count() int {
	return m.active.len + m.pending.len
}

pub fn (mut m ToastManager) update() {
	for mut toast in m.active {
		toast.timer--
	}
	for m.active.len > 0 && m.active[0].timer <= 0 {
		m.active.delete(0)
		m.card_offset -= 44
	}
	if m.release_timer > 0 {
		m.release_timer--
	} else if m.pending.len > 0 {
		m.active << m.pending[0]
		m.pending.delete(0)
		m.release_timer = 10
	}
	target := m.active.len * 44
	if m.card_offset < target {
		delta := (target - m.card_offset) / 10
		m.card_offset += if delta > 1 { delta } else { 1 }
	} else {
		m.card_offset = target
	}
}

pub struct ToastDraw {
pub:
	bounds Rect
	alpha  u8
	icon   string
	lines  []string
}

pub fn (m ToastManager) draw_states(screen Vec2) []ToastDraw {
	mut result := []ToastDraw{}
	mut y := m.card_offset
	for t in m.active {
		y -= 44
		result << ToastDraw{
			bounds: Rect{screen.x - 184, y, 180, 44}
			alpha:  u8(clamp_int(t.timer * 255 / 20, 0, 255))
			icon:   t.icon
			lines:  t.lines
		}
	}
	return result
}
