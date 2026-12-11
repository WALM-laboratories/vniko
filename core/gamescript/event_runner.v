module gamescript

import strconv
import json

pub struct EventRunner {
pub mut:
	data             EventRunnerData
	waiting_ui       bool
	pending_kind     string
	pending_variable int
	child            ?&EventRunner
}

pub struct EventInput {
pub:
	button_pressed  bool
	pressed_buttons []int
	ui_done         bool
	choice          int = -1
	number          int
	transitioning   bool
	scrolling       bool
	modal_yes       bool
	condition_input ScriptConditionalInput
}

pub fn new_event_runner(commands []EventCommand, event_id int, page int, triggering int) EventRunner {
	return EventRunner{
		data: EventRunnerData{
			commands:             commands.clone()
			event_id:             event_id
			event_page_number:    page
			triggering_entity_id: triggering
		}
	}
}

pub fn restore_event_runner(data EventRunnerData) !&EventRunner {
	mut r := &EventRunner{
		data: data
	}
	if child := data.inner_runner {
		if child != 'null' && child != '' {
			mut payload := child
			if payload.starts_with('"') {
				parts := json.decode([]string, '[' + payload + ']')!
				payload = parts[0]
			}
			r.child = restore_event_runner(json.decode(EventRunnerData, payload)!)!
		}
	}
	return r
}

pub fn (r EventRunner) save() EventRunnerData {
	mut data := r.data
	data.inner_runner = none
	if child := r.child {
		data.inner_runner = json.encode(child.save())
	}
	return data
}

pub fn (r EventRunner) finished() bool {
	return r.data.command_index >= r.data.commands.len && !r.waiting_ui && r.data.wait_timer <= 0
		&& r.child == none && !r.data.wait_for_map_transition && r.data.button_input_var_id == 0
}

fn command_arg(c EventCommand, index int) !string {
	return c.parameters[index] or {
		return error('event code ${c.code}: missing parameter ${index}')
	}
}

fn command_int(c EventCommand, index int) !int {
	return strconv.atoi(command_arg(c, index)!)!
}

fn (mut r EventRunner) skip_indent(indent int) {
	for r.data.command_index < r.data.commands.len
		&& r.data.commands[r.data.command_index].indent != indent {
		r.data.command_index++
	}
}

fn (mut r EventRunner) branch(c EventCommand, yes bool) {
	if !yes {
		r.skip_indent(c.indent)
		if r.data.command_index < r.data.commands.len
			&& r.data.commands[r.data.command_index].code == 411 {
			r.data.command_index++
		}
	}
}

fn compare_values(a int, b int, op int) !bool {
	return match op {
		0 { a == b }
		1 { a >= b }
		2 { a <= b }
		3 { a > b }
		4 { a < b }
		5 { a != b }
		else { return error('unknown comparison ${op}') }
	}
}

fn (mut r EventRunner) condition(c EventCommand, mut w GameWorld, i EventInput) !bool {
	match command_int(c, 0)! {
		0 {
			return w.flags.is_flag_set(command_int(c, 1)!, w.flag_context) == (command_int(c, 2)! == 0)
		}
		1 {
			a := w.variables.get_variable(command_int(c, 1)!)
			mut b := command_int(c, 3)!
			if command_int(c, 2)! != 0 { b = w.variables.get_variable(b) }
			return compare_values(a, b, command_int(c, 4)!)
		}
		2 {
			return r.data.triggering_entity_id >= 0
				&& w.self_switches.is_self_switch_set(w.map_file, r.data.triggering_entity_id, command_arg(c, 1)!) == (command_int(c, 2)! == 0)
		}
		4 {
			return command_int(c, 2)! == 0 && command_int(c, 1)! in w.followers
		}
		6 {
			e := w.get_entity(command_int(c, 1)!, r.data.triggering_entity_id) or { return false }
			return int(e.state.direction) == command_int(c, 2)!
		}
		8 {
			return w.items[command_int(c, 1)!]
		}
		11 {
			return command_int(c, 1)! in i.pressed_buttons
		}
		12 {
			mut s := ScriptConditionalState{
				brute_force_start_frame: w.brute_force_start
				variables:               w.variables
				fast_travel:             w.fast_travel
				filesystem:              w.filesystem
			}
			result := s.evaluate(command_arg(c, 1)!, i.condition_input)!
			w.variables = s.variables
			w.brute_force_start = s.brute_force_start_frame
			w.fast_travel = s.fast_travel
			w.filesystem = s.filesystem
			if wallpaper := result.wallpaper_override {
				w.wallpaper_override = wallpaper
				w.effects << GameEffect{
					kind: 'wallpaper_override'
				}
			}
			if result.result == .ed_text {
				r.waiting_ui = true
				r.pending_kind = 'condition'
				w.effects << GameEffect{
					kind: 'ed_text'
					args: [command_arg(c, 1)!, r.data.event_page_number.str()]
				}
			}
			return result.result == .yes
		}
		else {
			return error('unsupported branch condition ${c.parameters[0]}')
		}
	}
}

fn (r EventRunner) operand(c EventCommand, w GameWorld, mut random RandomSource) !int {
	match command_int(c, 3)! {
		0 {
			return command_int(c, 4)!
		}
		1 {
			return w.variables.get_variable(command_int(c, 4)!)
		}
		2 {
			lo := command_int(c, 4)!
			hi := command_int(c, 5)!
			if hi < lo || i64(hi) - lo >= 2147483647 { return error('invalid random range') }
			return lo + random.next_int(hi - lo + 1)
		}
		3 {
			return if w.items[command_int(c, 4)!] { 1 } else { 0 }
		}
		6 {
			e := w.get_entity(command_int(c, 4)!, r.data.triggering_entity_id) or { return 0 }
			return match command_int(c, 5)! {
				0 { e.current_tile().x }
				1 { e.current_tile().y }
				2 { int(e.state.direction) }
				else { return error('unsupported entity operand') }
			}
		}
		7 {
			if command_int(c, 4)! == 0 { return w.tilemap.map_id }
			return error('unsupported other operand')
		}
		else {
			return error('unsupported variable operand')
		}
	}
}

fn (r EventRunner) any_forced(w GameWorld) bool {
	if w.player.entity.state.move_route_forcing { return true }
	for _, e in w.entities {
		if e.state.move_route_forcing { return true }
	}
	return false
}

pub fn (mut r EventRunner) tick(mut w GameWorld, i EventInput, mut random RandomSource, budget int) ! {
	// A runner can yield on a dialog, wait, common event or forced route.
	// Unlock only once the complete event is finished, not per message.
	r.tick_commands(mut w, i, mut random, budget)!
	if r.finished() && r.data.triggering_entity_id >= 0 {
		id := r.data.triggering_entity_id
		if mut actor := w.entities[id] {
			actor.unlock_interaction()
			w.entities[id] = actor
		}
	}
}

fn (mut r EventRunner) tick_commands(mut w GameWorld, i EventInput, mut random RandomSource, budget int) ! {
	if r.waiting_ui {
		if !i.ui_done { return }
		match r.pending_kind {
			'choice' {
				r.data.selected_choice = i.choice
			}
			'number' {
				w.variables.set_variable(r.pending_variable, i.number)
			}
			'condition' {
				c := r.data.commands[r.data.command_index - 1]
				r.branch(c, i.modal_yes)
			}
			else {}
		}

		r.waiting_ui = false
		r.pending_kind = ''
	}
	if r.data.wait_for_map_transition {
		if i.transitioning { return }
		r.data.wait_for_map_transition = false
	}
	if mut child := r.child {
		effects_before := w.effects.len
		child.tick(mut w, i, mut random, budget)!
		// A save at the very end of a common event must still stop the parent.
		// Keep the child in the snapshot, just as the C# caller does.
		for effect in w.effects[effects_before..] {
			if effect.kind in ['save_game', 'erase_game_save'] {
				r.child = child
				return
			}
		}
		if !child.finished() {
			r.child = child
			return
		}
		r.child = none
	}
	if r.data.wait_timer > 0 {
		r.data.wait_timer--
		return
	}
	if r.data.button_input_var_id > 0 {
		if !i.button_pressed { return }
		w.variables.set_variable(22, 1)
		r.data.button_input_var_id = 0
	}
	for _ in 0 .. budget {
		if r.data.command_index >= r.data.commands.len { return }
		if r.data.command_index < 0 { return error('invalid event command index') }
		c := r.data.commands[r.data.command_index]
		r.data.command_index++
		match c.code {
			0, 108, 112, 118, 131, 401, 408, 412, 404, 655 {}
			101 {
				mut text := command_arg(c, 0)!
				if text == '' { continue
				 }
				mut fragments := [text]
				tutorial := text.starts_with('@tut ') || text.starts_with('@tut2 ')
				for r.data.command_index < r.data.commands.len {
					next := r.data.commands[r.data.command_index]
					if next.code != 401 && (!tutorial || next.code != 101
						|| !(next.parameters[0] or { '' }).starts_with('@tut ')) {
						break
					}
					fragment := command_arg(next, 0)!
					fragments << fragment
					text += ' ' + fragment
					r.data.command_index++
				}
				// DocBox in C# consumes consecutive $ messages as paragraphs of one note.
				if text.starts_with('$') {
					for r.data.command_index < r.data.commands.len {
						next := r.data.commands[r.data.command_index]
						if next.code != 101 || next.parameters.len == 0 || !next.parameters[0].starts_with('$') {
							break
						}
						fragments << next.parameters[0]
						r.data.command_index++
					}
				}
				mut follow_choices := false
				mut number_var := -1
				mut number_digits := 0
				if !text.starts_with('$') && text.all_before(' ').to_lower() !in ['@ed', '@desktop', '@credits', '@credits_small', '@tut', '@tut2'] && r.data.command_index < r.data.commands.len {
					next := r.data.commands[r.data.command_index]
					if next.code == 102 {
						follow_choices = json.decode([]string, command_arg(next, 0)!)!.len < 4
					} else if next.code == 103 {
						number_var = command_int(next, 0)!
						number_digits = command_int(next, 1)!
						r.data.command_index++
					}
				}
				style_name := r.data.current_text_box_style.str()
				area_name := r.data.current_text_box_area.str()
				page_name := r.data.event_page_number.str()
				fragments_json := json.encode(fragments)
				follow_name := follow_choices.str()
				number_var_name := number_var.str()
				number_digits_name := number_digits.str()
				w.effects << GameEffect{
					kind: 'text'
					code: c.code
					args: [text, style_name, area_name, page_name, fragments_json, follow_name, number_var_name, number_digits_name]
				}
				r.waiting_ui = true
				r.pending_variable = number_var
				r.pending_kind = if number_var >= 0 { 'number' } else { 'text' }
				return
			}
			102 {
				choices := command_arg(c, 0)!
				cancel := command_int(c, 1)!
				r.data.current_choices_indent = c.indent
				r.data.selected_choice = -1
				style_name := r.data.current_text_box_style.str()
				area_name := r.data.current_text_box_area.str()
				page_name := r.data.event_page_number.str()
				cancel_name := cancel.str()
				w.effects << GameEffect{
					kind: 'choices'
					code: c.code
					args: [choices, cancel_name, style_name, area_name, page_name]
				}
				r.waiting_ui = true
				r.pending_kind = 'choice'
				return
			}
			103 {
				r.pending_variable = command_int(c, 0)!
				style_name := r.data.current_text_box_style.str()
				area_name := r.data.current_text_box_area.str()
				page_name := r.data.event_page_number.str()
				variable_name := command_arg(c, 0)!
				digits_name := command_arg(c, 1)!
				w.effects << GameEffect{
					kind: 'number_input'
					code: c.code
					args: [variable_name, digits_name, style_name, area_name, page_name]
				}
				r.waiting_ui = true
				r.pending_kind = 'number'
				return
			}
			104 {
				area := command_int(c, 0)!
				r.data.current_text_box_area = match area {
					0 { TextBoxArea.up }
					1 { TextBoxArea.middle }
					2 { TextBoxArea.down }
					else { return error('invalid text area') }
				}

				r.data.current_text_box_style = if command_int(c, 1)! == 0 {
					TextBoxStyle.gold_border
				} else {
					TextBoxStyle.no_border
				}
			}
			105 {
				r.data.button_input_var_id = command_int(c, 0)!
				r.data.wait_timer = 1
				return
			}
			106 {
				r.data.wait_timer = command_int(c, 0)! * 2
				return
			}
			111 {
				yes := r.condition(c, mut w, i)!
				if r.waiting_ui { return }
				r.branch(c, yes)
			}
			411 {
				r.skip_indent(c.indent)
			}
			402, 403 {
				choice := if c.code == 403 { 4 } else { command_int(c, 0)! }
				if choice == r.data.selected_choice && c.indent == r.data.current_choices_indent {
					r.data.selected_choice = -1
				} else {
					r.skip_indent(c.indent)
				}
			}
			413 {
				mut j := r.data.command_index - 2
				for j >= 0 {
					if r.data.commands[j].code == 112 && r.data.commands[j].indent == c.indent { break
					 }
					j--
				}
				if j < 0 { return error('repeat without loop') }
				r.data.command_index = j
			}
			113 {
				for j := r.data.command_index; j < r.data.commands.len; j++ {
					if r.data.commands[j].code == 413 && r.data.commands[j].indent < c.indent {
						r.data.command_index = j + 1
						break
					}
				}
			}
			115 {
				r.data.command_index = r.data.commands.len
				return
			}
			116 {
				w.entities.delete(r.data.triggering_entity_id)
				r.data.triggering_entity_id = -1
			}
			117 {
				id := command_int(c, 0)!
				if ce := w.common_events[id] {
					mut child := &EventRunner{
						data: EventRunnerData{
							commands:          ce.list
							event_id:          id
							event_page_number: -1
						}
					}
					r.child = child
					return
				} else {
					return error('unknown common event ${id}')
				}
			}
			119 {
				label := command_arg(c, 0)!
				for j, cmd in r.data.commands {
					if cmd.code == 118 && command_arg(cmd, 0)! == label {
						r.data.command_index = j
						break
					}
				}
			}
			121 {
				a := command_int(c, 0)!
				b := command_int(c, 1)!
				yes := command_int(c, 2)! == 0
				if b >= a && i64(b) - a > 10000 { return error('switch range too large') }
				for id := a; id <= b; id++ {
					w.set_flag(id, yes)
				}
			}
			122 {
				a := command_int(c, 0)!
				b := command_int(c, 1)!
				op := command_int(c, 2)!
				n := i64(r.operand(c, w, mut random)!)
				if b >= a && i64(b) - a > 10000 { return error('variable range too large') }
				for id := a; id <= b; id++ {
					v := i64(w.variables.get_variable(id))
					next := match op {
						0 {
							n
						}
						1 {
							v + n
						}
						2 {
							v - n
						}
						3 {
							v * n
						}
						4 {
							if n == 0 { v } else { v / n }
						}
						5 {
							if n == 0 { v } else { v % n }
						}
						else {
							return error('invalid arithmetic operation')
						}
					}

					w.variables.set_variable(id, int(if next > 99999999 {
						i64(99999999)
					} else if next < -99999999 {
						i64(-99999999)
					} else {
						next
					}))
				}
			}
			123 {
				if r.data.triggering_entity_id >= 0 {
					name := command_arg(c, 0)!
					if command_int(c, 1)! == 0 {
						w.self_switches.set_self_switch(w.map_file, r.data.triggering_entity_id,
							name)
					} else {
						w.self_switches.unset_self_switch(w.map_file, r.data.triggering_entity_id,
							name)
					}
				}
			}
			126 {
				id := command_int(c, 0)!
				mut value := command_int(c, 3)!
				if command_int(c, 2)! != 0 { value = w.variables.get_variable(value) }
				if command_int(c, 1)! != 0 { value = -value }
				if value != 0 { w.items[id] = value > 0 }
			}
			129 {
				actor := command_int(c, 0)!
				add := command_int(c, 1)! == 0
				if actor == 1 {
					if add { w.player.entity.graphic.character_name = 'niko' }
				} else if actor in [2, 3, 6, 7, 8] {
					w.change_follower(actor, add)!
				} else {
					return error('unknown follower ${actor}')
				}
			}
			322 {
				w.player.entity.graphic.character_name = command_arg(c, 1)!
				w.player.entity.graphic.character_hue = command_int(c, 2)!
			}
			201 {
				mut dest := [command_int(c, 1)!, command_int(c, 2)!,
					command_int(c, 3)!]
				if command_int(c, 0)! != 0 {
					for j in 0 .. 3 {
						dest[j] = w.variables.get_variable(dest[j])
					}
				}
				fade := command_int(c, 5)! == 0
				// Avoid V C-backend temporary declaration bug in mixed string array literals.
				map_name := dest[0].str()
				x_name := dest[1].str()
				y_name := dest[2].str()
				direction_name := command_arg(c, 4)!
				fade_name := if fade { '0.5' } else { '0' }
				w.effects << GameEffect{
					kind: 'transfer_player'
					code: c.code
					args: [map_name, x_name, y_name, direction_name, fade_name]
				}
				r.data.wait_for_map_transition = fade
				// The host must replace the active map before subsequent
				// commands can address its entities, even without a fade.
				return
			}
			202 {
				id := command_int(c, 0)!
				mut e := w.get_entity(id, r.data.triggering_entity_id) or { continue }
				mode := command_int(c, 1)!
				if mode == 0 || mode == 1 {
					mut pos := Vec2{command_int(c, 2)!, command_int(c, 3)!}
					if mode == 1 {
						pos = Vec2{w.variables.get_variable(pos.x), w.variables.get_variable(pos.y)}
					}
					e.set_tile(pos)
				} else {
					other_id := command_int(c, 2)!
					mut other := w.get_entity(other_id, r.data.triggering_entity_id) or { continue }
					old := e.current_tile()
					e.set_tile(other.current_tile())
					other.set_tile(old)
					w.store_entity(other_id, r.data.triggering_entity_id, other)
				}
				e.state.direction = direction_from_code(command_int(c, 4)!)!
				w.store_entity(id, r.data.triggering_entity_id, e)
			}
			204 {
				mode := command_int(c, 0)!
				if mode !in [0, 1] { return error('unsupported map setting ${mode}') }
				w.effects << GameEffect{
					kind: if mode == 0 { 'panorama' } else { 'fog' }
					code: c.code
					args: c.parameters
				}
			}
			203 {
				// C# starts a scroll immediately. Our host consumes effects after tick,
				// so a queued scroll also counts as active, including one from a child.
				// Otherwise a second command in the same tick overwrites its direction.
				if i.scrolling || w.effects.any(it.kind == 'scroll_map' && it.args[1].int() > 0) {
					r.data.command_index--
					return
				}
				w.effects << GameEffect{
					kind: 'scroll_map'
					code: c.code
					args: c.parameters
				}
			}
			209 {
				id := command_int(c, 0)!
				route := c.move_route or { return error('missing move route') }
				mut e := w.get_entity(id, r.data.triggering_entity_id)!
				e.force_route(route)
				// C# ForceMoveRoute calls MoveTypeCustom immediately. In particular
				// ThroughOn must take effect before the next NPC collision update.
				e.tick_route(mut w, mut random)!
				w.store_entity(id, r.data.triggering_entity_id, e)
			}
			210 {
				if r.any_forced(w) {
					r.data.command_index--
					return
				}
			}
			355 {
				mut script := command_arg(c, 0)!
				for r.data.command_index < r.data.commands.len
					&& r.data.commands[r.data.command_index].code == 655 {
					script += '\n' + command_arg(r.data.commands[r.data.command_index], 0)!
					r.data.command_index++
				}
				out := handle_game_script(mut w, script, r.data.triggering_entity_id, r.data.event_page_number)!
				if out.wait_ui {
					r.waiting_ui = true
					r.pending_kind = 'script'
				}
				if out.yield_frame || out.wait_ui { return }
			}
			241, 242, 245, 246, 247, 248, 249, 250, 251 {
				w.effects << GameEffect{
					kind:  'audio'
					code:  c.code
					args:  c.parameters
					audio: c.audio_file
				}
			}
			// Only external presentation commands are emitted; gameplay commands not yet adapted fail explicitly.
			221 { /* PrepareTransition is explicitly inert in WME. */ }
			223 {
				values := command_arg(c, 0)!.trim_space().trim('()').split(',')
				if values.len < 3 { return error('invalid screen tone') }
				mut tone := []i16{cap: 3}
				for value in values[..3] {
					n := strconv.atof64(value.trim_space())!
					tone << i16(if n < -255 { -255.0 } else if n > 255 { 255.0 } else { n })
				}
				w.tilemap.visual.set_tone(GameTone{tone[0], tone[1], tone[2]}, command_int(c, 1)! * 2)
			}
			225 {
				w.tilemap.visual.start_shake(command_int(c, 0)!, command_int(c, 1)!, command_int(c, 2)! * 2)
			}
			207 {
				id := command_int(c, 0)!
				_ := w.get_entity(id, r.data.triggering_entity_id) or { continue }
				w.effects << GameEffect{kind: 'moodbubble', entity_id: if id == 0 { r.data.triggering_entity_id } else { id }, args: [command_arg(c, 1)!]}
			}
			222 {
				mask := command_arg(c, 0)!
				w.effects << GameEffect{kind: 'special_transition', code: 222, args: [mask]}
				r.data.wait_for_map_transition = true
				return
			}
			224, 231, 232, 234, 235 {
				w.effects << GameEffect{
					kind: 'visual'
					code: c.code
					args: c.parameters
				}
			}
			352 {
				w.effects << GameEffect{kind: 'debug_save_menu', code: 352}
				// Original does not wait on a modal response. Host owns the menu.
				return
			}
			303 {
				w.effects << GameEffect{
					kind: 'ui'
					code: c.code
					args: c.parameters
				}
				r.waiting_ui = true
				r.pending_kind = 'ui'
				return
			}
			else {
				r.data.command_index--
				return error('unported event command ${c.code} at ${r.data.command_index}')
			}
		}
	}
}
