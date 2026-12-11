module gamescript

pub struct TimerWindow {
pub mut:
	window    TWMWindow = TWMWindow{
		icon:         'timer'
		title:        'timer_app_name'
		content_size: Vec2{120, 86}
		buttons:      [TWMWindowButtonType.close, .minimize]
	}
	help_page int
}

pub struct TimerDisplay {
pub:
	text         string
	flash_colons bool
	active       bool
}

pub fn timer_display(frames i64, system_frames i64, active bool) TimerDisplay {
	n := if frames < 0 { i64(0) } else { frames }
	seconds := n / 60
	mut h := seconds / 3600
	mut m := seconds / 60 % 60
	mut s := seconds % 60
	mut ms := (n % 60) * 1000 / 60
	if h > 999 {
		h = 999
		m = 59
		s = 59
		ms = 999
	}
	return TimerDisplay{
		text:         '${h:03}:${m:02}:${s:02}.${ms:03}'
		flash_colons: system_frames / 20 % 2 == 1
		active:       active
	}
}

pub fn (mut t TimerWindow) next_help() ?string {
	if t.help_page >= 3 {
		t.help_page = 0
		return none
	}
	t.help_page++
	return 'timer_explanation_${t.help_page}'
}
