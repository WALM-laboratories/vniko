module gamescript

import math

// TileMapManager.cs: 949–963, 1060–1117, 1852–1855.
// State is advanced once per logical frame, never by the renderer.
pub struct MapVisualState {
pub mut:
	screen_tone  GameTone
	bulb_timer   int
	shake_offset f32
mut:
	start_tone      GameTone
	target_tone     GameTone
	tone_timer      int
	tone_duration   int
	shake_power     int
	shake_speed     int
	shake_duration  int
	shake_direction int = 1
}

pub fn (mut m MapVisualState) set_tone(tone GameTone, duration int) {
	m.tone_timer = 0
	m.tone_duration = duration
	if duration <= 0 {
		m.screen_tone = tone
		m.tone_duration = 0
	} else {
		m.start_tone = m.screen_tone
		m.target_tone = tone
	}
}

pub fn (mut m MapVisualState) start_shake(power int, speed int, duration int) {
	m.shake_power = power
	m.shake_speed = speed
	m.shake_duration = duration
}

pub fn (mut m MapVisualState) tick(has_bulb bool) {
	if m.shake_duration > 0 || m.shake_offset != 0 {
		delta := f32(m.shake_power * m.shake_speed * m.shake_direction) / 10
		if m.shake_duration <= 0 && math.abs(m.shake_offset) < math.abs(delta) {
			m.shake_offset = 0
		} else {
			m.shake_offset += delta
		}
		if m.shake_offset > f32(m.shake_power * 2) {
			m.shake_direction = -1
		} else if m.shake_offset < f32(-m.shake_power * 2) {
			m.shake_direction = 1
		}
		if m.shake_duration > 0 {
			m.shake_duration--
		} else {
			m.shake_duration = 0
		}
	}
	m.bulb_timer = if has_bulb {
		math.min(120, m.bulb_timer + 1)
	} else {
		math.max(0, m.bulb_timer - 1)
	}
	if m.tone_duration > 0 {
		m.tone_timer++
		if m.tone_timer >= m.tone_duration {
			m.tone_timer = 0
			m.tone_duration = 0
			m.screen_tone = m.target_tone
		} else {
			t := f32(m.tone_timer) / m.tone_duration
			m.screen_tone = m.start_tone.scale(1 - t) + m.target_tone.scale(t)
		}
	}
}

pub fn (m MapVisualState) draw_tone(ambient GameTone) GameTone {
	return ambient.scale(1 - f32(m.bulb_timer) / 120) + m.screen_tone
}

// The exporter can reuse temporary color textures during interpolation.
// This does not change the logical animation or its timing.
pub fn (m MapVisualState) tone_is_animating() bool {
	return m.tone_duration > 0
}
