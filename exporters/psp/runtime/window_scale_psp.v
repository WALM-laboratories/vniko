module main

import core.gamescript
import math

fn psp_direct_fullscreen_rect(screen gamescript.Vec2, mode gamescript.FullscreenScaling) ?gamescript.Rect {
	if mode != .sharp { return none }
	return gamescript.game_fullscreen_rect(screen, mode) or { return none }
}

fn psp_map_camera(map_id int, player_on_screen gamescript.Vec2) ?gamescript.Rect {
	if map_id < 2 { return none }
	// Crop in the original 320×240 scene coordinates, without moving the
	// simulation camera or changing the renderer's framebuffer dimensions.
	return gamescript.Rect{
		math.min(80, math.max(0, player_on_screen.x - 120)),
		math.min(60, math.max(0, player_on_screen.y - 90)),
		240, 180,
	}
}

fn psp_map_pointer(point gamescript.Vec2, camera gamescript.Rect) gamescript.Vec2 {
	return gamescript.Vec2{camera.x + point.x * camera.w / 320,
		camera.y + point.y * camera.h / 240}
}

fn psp_instruction_x(width int, right_aligned bool) int {
	return math.max(16, if right_aligned { 590 - width } else { (640 - width) / 2 })
}

fn psp_instruction_y(index int, count int, preferred_step int) int {
	return 40 + index * math.min(preferred_step, 400 / math.max(1, count - 1))
}

fn psp_tune_wake_intro(map_id int, mut events gamescript.MapEvents) {
	if map_id !in [1, 2] { return }
	for mut event in events.events {
		if event.id != (if map_id == 1 { 1 } else { 7 }) || event.pages.len == 0 { continue }
		mut commands := event.pages[0].list.clone()
		marker := if map_id == 1 { 54 } else { 10 }
		picture := if map_id == 1 { 'cg_wake1' } else { 'cg_wake5' }
		if commands.len <= marker || commands[marker].code != 231
			|| (commands[marker].parameters[1] or { '' }) != picture { continue }
		// 106: wait (parameter 0); 232: picture tween (parameter 1).
		changes := if map_id == 1 {
			[[55, 232, 20, 14]!, [56, 106, 50, 32]!, [70, 106, 60, 38]!]
		} else {
			[[11, 232, 30, 20]!, [12, 232, 30, 20]!, [13, 106, 30, 20]!,
				[14, 232, 20, 14]!, [16, 106, 40, 26]!]
		}
		for change in changes {
			index, code := change[0], change[1]
			param := if code == 232 { 1 } else { 0 }
			if index < commands.len && commands[index].code == code
				&& (commands[index].parameters[param] or { '' }) == change[2].str() {
				commands[index].parameters[param] = change[3].str()
			}
		}
		event.pages[0].list = commands
	}
}

fn psp_oneshot_window() gamescript.OneshotWindow {
	mut oneshot := gamescript.new_oneshot_window()
	// 4:3, with room for the title bar and taskbar on the 576×324 desktop.
	oneshot.window.content_size = gamescript.Vec2{352, 264}
	return oneshot
}

fn psp_add_oneshot_window(mut desktop gamescript.WindowManager, window gamescript.TWMWindow) !int {
	count := desktop.windows.len
	id := desktop.add_window(.oneshot, '', window)!
	if desktop.windows.len != count {
		// Cascading can push the larger window underneath the taskbar.
		index := desktop.index(id)
		bounds := desktop.windows[index].window.bounds()
		last_y := math.max(0, desktop.screen.y - gamescript.taskbar_height - bounds.h)
		desktop.windows[index].window.position.y = math.min(math.max(bounds.y, 0), last_y)
	}
	return id
}
