module gamescript

// Window lifecycle and the original game-logic order. The coordinator calls
// each phase on the single owning game state; this does not implement the
// missing TileMapManager scheduler or native drawing.
pub enum GamePhase {
	menus
	selected_item
	glitch
	fullscreen_border
	tilemap
	film
	window_shake
	event_runners
	pictures
	flash
	title
}
pub enum GameDrawPhase {
	tilemap
	selected_item
	menus
	pictures
	film
	flash
	event_runners
	map_transition
	title
	glitch
}
pub enum GameCloseAction {
	none
	exit
	common_event_35
	cutscene_modal
}
pub struct OneshotWindow {
pub mut:
	window             TWMWindow
	border_frame       int
	border_timer       int
	can_mouse_interact bool
}

pub fn new_oneshot_window() OneshotWindow {
	return OneshotWindow{
		window: TWMWindow{
			icon:         'oneshot'
			title:        'oneshot_appname'
			content_size: Vec2{320, 240}
			buttons:      [TWMWindowButtonType.close, .maximize, .minimize]
		}
	}
}

pub fn (mut w OneshotWindow) frame_begin(mouse_on_other_window bool, global_modal bool, title_open bool, mut saves GameSaveManager) []GamePhase {
	w.border_timer++
	if w.border_timer >= 6 {
		w.border_timer = 0
		w.border_frame = (w.border_frame + 1) % 2
	}
	w.can_mouse_interact = !mouse_on_other_window && !global_modal
	if w.window.modal_open || global_modal { return []GamePhase{} }
	if saves.play_time_frame_count < 9223372036854775807 { saves.play_time_frame_count++ }
	mut phases := [GamePhase.menus, .selected_item, .glitch, .fullscreen_border]
	if title_open {
		phases << .title
	} else {
		phases << [GamePhase.tilemap, .film, .window_shake, .event_runners, .pictures, .flash]
	}
	return phases
}

pub fn (w OneshotWindow) draw_phases(title_open bool, glitch_enabled bool) []GameDrawPhase {
	mut out := if title_open { [GameDrawPhase.title, .menus] } else { [
			GameDrawPhase.tilemap,
			.selected_item,
			.menus,
			.pictures,
			.film,
			.flash,
			.event_runners,
			.map_transition,
		] }
	if glitch_enabled { out << .glitch }
	return out
}

pub fn (w OneshotWindow) close_action(title_open bool, in_script bool) GameCloseAction {
	if title_open { return .exit }
	if !in_script { return .common_event_35 }
	if !w.window.modal_open { return .cutscene_modal }
	return .none
}

pub fn (mut w OneshotWindow) request_maximize(flags FlagManager, ctx FlagContext) bool {
	if w.window.modal_open || flags.is_flag_set(123, ctx) { return false }
	w.window.toggle_maximize()
	return true
}

pub fn game_fullscreen_rect(screen Vec2, scaling FullscreenScaling) !Rect {
	if screen.x <= 0 || screen.y <= 0 { return error('invalid display size') }
	mut r := Rect{}
	if i64(screen.x) * 3 >= i64(screen.y) * 4 {
		r.w = int(i64(320) * screen.y / 240)
		r.h = screen.y
		if scaling == .integer && screen.y >= 480 {
			r.w = 640 * (screen.y / 480)
			r.h = 480 * (screen.y / 480)
		}
	} else {
		r.w = screen.x
		r.h = int(i64(240) * screen.x / 320)
		if scaling == .integer && screen.x >= 640 {
			r.w = 640 * (screen.x / 640)
			r.h = 480 * (screen.x / 640)
		}
	}
	r.x = (screen.x - r.w) / 2
	r.y = (screen.y - r.h) / 2
	return r
}

pub fn is_clover_equipped(vars VariableManager) bool {
	return vars.get_variable(1) == 58
}
