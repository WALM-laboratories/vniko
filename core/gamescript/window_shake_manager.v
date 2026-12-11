// Source: src/WindowShakeManager.cs
module gamescript

pub struct WindowShakeManager {
mut:
	total_shake_time int
	shake_timer      int
	start_position   Vec2
}

pub fn (mut m WindowShakeManager) shake(shake_time int, pos Vec2) {
	m.shake_timer = 0
	m.total_shake_time = shake_time
	m.start_position = pos
}

pub fn (mut m WindowShakeManager) update(mut rng RandomSource) ?Vec2 {
	if m.total_shake_time <= 0 { return none }
	m.shake_timer++
	if m.shake_timer >= m.total_shake_time {
		m.shake_timer = 0
		m.total_shake_time = 0
		return m.start_position
	}
	n := (m.total_shake_time - m.shake_timer) / 2
	x := rng.next_int(n * 2 + 1)
	y := rng.next_int(n * 2 + 1)
	return m.start_position + Vec2{x - n, y - n}
}
