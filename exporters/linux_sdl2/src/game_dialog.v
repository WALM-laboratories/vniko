module main

import core.gamescript
import time
import os
import json

struct GameDialog {
mut:
	kind     string
	text     gamescript.TextBox
	special  gamescript.SpecialBox
	tutorial TutorialText
	name     gamescript.NameInputMenu
	choice   int = -1
	number   int
	password string
	modal    gamescript.ModalWindow
	yes      bool
}

fn (s GameSession) text_context() gamescript.TextContext {
	return gamescript.TextContext{
		player_name:       s.saves.player_name
		player_sheet:      s.world.player.entity.graphic.character_name
		solstice_complete: s.world.flags.is_flag_set(160, s.world.flag_context)
	}
}

fn (mut s GameSession) open_dialog(effect gamescript.GameEffect, mut host WmeBootHost) ! {
	args := effect.args
	if args.len < (if effect.kind == 'text' {
		4
	} else {
		5
	}) {
		return error('dialog ${effect.kind}: missing presentation metadata')
	}
	style_pos := if effect.kind == 'text' { 1 } else { 2 }
	style := if args[style_pos] == 'no_border' {
		gamescript.TextBoxStyle.no_border
	} else {
		.gold_border
	}
	area := match args[style_pos + 1] {
		'up' { gamescript.TextBoxArea.up }
		'middle' { .middle }
		else { .down }
	}

	mut options := []string{}
	if effect.kind == 'choices' {
		options = json.decode([]string, s.locale.map_text(args[4].int(), args[0]))!
	}
	keep_text := effect.kind == 'choices' && options.len < 4 && s.dialog.text.choices_follow
		&& s.dialog.text.state == .closing && s.dialog.text.style == style
		&& s.dialog.text.area == area

	ctx := s.text_context()
	metrics := host.assets.fonts
	s.dialog.kind = effect.kind
	s.dialog.choice = -1
	s.dialog.number = 0
	if !keep_text {
		s.dialog.text = gamescript.new_text_box(style, area)
	} else {
		s.dialog.text.open()
	}
	s.dialog.text.choices_follow = false
	match effect.kind {
		'text' {
			page := args[3].int()
			mut original_parts := [args[0]]
			if args.len >= 8 {
				original_parts = json.decode([]string, args[4])!
			}
			parts := original_parts.map(s.locale.map_text(page, it))
			mut raw := parts.join(' ')
			if args[0].starts_with('$') {
				// Preserve paragraph boundaries before removing each document marker.
				mut paragraphs := []string{}
				for i, part in parts {
					if original_parts[i].starts_with('$') || paragraphs.len == 0 {
						paragraphs << part.trim_string_left('$')
					} else {
						paragraphs[paragraphs.len - 1] += ' ' + part
					}
				}
				raw = '$' + paragraphs.join('\n\n')
			} else if parts.len > 0 && (parts[0].starts_with('@tut ') || parts[0].starts_with('@tut2 ')) {
				raw = parts[0]
				for part in parts[1..] {
					raw += if part.starts_with('@tut ') { part[5..] } else { part }
				}
			}
			tag := raw.all_before(' ')
			if tag in ['@ed', '@desktop', '@credits', '@credits_small', '@tut', '@tut2']
				|| raw.starts_with('$') {
				kind := match tag {
					'@ed' { gamescript.SpecialBoxKind.ending }
					'@desktop' { .desktop }
					'@credits', '@credits_small' { .credits }
					'@tut', '@tut2' { .tutorial }
					else { .document }
				}

				text := if raw.starts_with('$') { raw[1..] } else { raw.all_after_first(' ') }
				s.dialog.kind = 'special'
				s.dialog.special = gamescript.new_special_box(kind)
				s.dialog.special.small_credits = tag == '@credits_small'
				s.dialog.special.red_document = s.world.flags.is_flag_set(124, s.world.flag_context)
				if kind == .tutorial {
					s.dialog.special.right_aligned = tag == '@tut2'
					s.dialog.tutorial = TutorialText{text: text}
					s.layout_tutorial(mut host)!
				} else {
					s.dialog.special.feed(text, ctx.player_name, s.world.variables, metrics)
					s.dialog.special.add_port_credits(original_parts, s.locale.current.lang_code)
				}
				sound := s.dialog.special.open()
				if kind == .desktop {
					host.play_sfx(sound, 90, 150)!
				} else {
					host.play_sfx(sound, 100, 100)!
				}
			} else {
				s.dialog.text.feed(raw, ctx, s.world.variables)
				if args.len >= 8 {
					s.dialog.text.choices_follow = args[5] == 'true'
					if args[6].int() >= 0 {
						s.dialog.text.setup_number(args[6].int(), args[7].int(), s.world.variables)!
						s.dialog.kind = 'number_input'
					}
				}
			}
		}
		'choices' {
			s.dialog.text.set_choices(options, args[1].int(), ctx, s.world.variables, metrics)
		}
		'number_input' {
			s.dialog.text.setup_number(args[0].int(), args[1].int(), s.world.variables)!
		}
		else {
			return error('unsupported dialog ${effect.kind}')
		}
	}
}

fn (mut s GameSession) open_script_modal(script string, page int, mut host WmeBootHost) ! {
	action := script.all_before('(')
	kind := match action {
		'EdText.info' { gamescript.ModalType.info }
		'EdText.err' { .error_message }
		'EdText.yesno' { .yes_no }
		else { return error('unknown dialog ${action}') }
	}

	localized := s.locale.ed_text_message(page, script, s.saves.player_name)!
	lines := host.assets.fonts.wrap_twm(localized.replace('\\n', '\n'), .os, 2, 152)
	s.dialog.modal = gamescript.new_modal_window(kind, lines, true)
	s.dialog.kind = 'modal'
	if os.getenv('ONESHOT_WINDOW_TRACE') == '1' {
		eprintln('TWM child modal: map=${s.world.tilemap.map_id} window=${s.oneshot_id} type=${kind} maximized=${s.oneshot.window.maximized}')
	}
	s.dialog.yes = false
	if s.oneshot.window.maximized { s.toggle_oneshot_maximize() }
	if i := s.oneshot_window_index() {
		s.dialog.modal.window.position = s.windows.windows[i].window.attach_modal(s.dialog.modal.window.content_size,
			s.windows.screen)
		s.oneshot.window = s.windows.windows[i].window
		s.windows.bring_to_front(s.oneshot_id)
	}
	host.play_sfx(s.modal_noise.next_noise(time.now().unix()), 50, 100)!
}

fn (mut s GameSession) tick_dialog(mut host WmeBootHost) !gamescript.EventInput {
	confirm := s.logical.is_pressed(.ok)
	cancel := s.logical.is_pressed(.cancel)
	match s.dialog.kind {
		'modal' {
			mut response := s.dialog.modal.response
			if response == .none_value && s.dialog.modal.kind == .yes_no {
				if s.logical.is_pressed(.left) {
					s.dialog.yes = true
				} else if s.logical.is_pressed(.right) {
					s.dialog.yes = false
				}
				if confirm {
					response = if s.dialog.yes { .yes } else { .no }
				} else if cancel {
					response = .no
				}
			} else if response == .none_value && (confirm || cancel
				|| (s.dialog.modal.updated_once && s.dialog.modal.automashable
				&& s.logical.automashing())) {
				response = .ok
			}
			s.dialog.modal.updated_once = true
			if response != .none_value && s.dialog.modal.respond(response, false) {
				s.dialog.kind = ''
				if i := s.oneshot_window_index() {
					s.windows.windows[i].window.close_modal(response)
					s.oneshot.window = s.windows.windows[i].window
				}
				return gamescript.EventInput{
					ui_done:   true
					modal_yes: response == .yes
				}
			}
		}
		'enter_name' {
			action := s.dialog.name.tick(s.logical)
			if action.submitted {
				if action.password {
					s.dialog.password = action.value
				} else {
					s.saves.player_name = action.value
				}
			}
			for sound in action.sounds {
				host.play_sfx(sound, 100, 100)!
			}
			if s.dialog.name.state == .closed {
				s.dialog.kind = ''
				return gamescript.EventInput{
					ui_done: true
				}
			}
		}
		'special' {
			if s.dialog.special.kind == .tutorial { s.layout_tutorial(mut host)! }
			s.dialog.special.tick(gamescript.SpecialBoxInput{
				up:       s.logical.is_pressed(.up)
				down:     s.logical.is_pressed(.down)
				confirm:  confirm
				cancel:   cancel
				automash: s.logical.automashing()
			})
			if s.dialog.special.is_finished() {
				s.dialog.kind = ''
				return gamescript.EventInput{
					ui_done: true
				}
			}
		}
		'text', 'choices', 'number_input' {
			ctx := s.text_context()
			action := s.dialog.text.tick(gamescript.TextBoxInput{
				confirm:  confirm
				cancel:   cancel
				up:       s.logical.is_pressed(.up)
				down:     s.logical.is_pressed(.down)
				left:     s.logical.is_pressed(.left)
				right:    s.logical.is_pressed(.right)
				automash: s.logical.automashing()
			}, ctx, host.assets.fonts, mut s.world.variables)
			for sound in action.sounds {
				host.play_sfx(sound, 100, 100)!
			}
			if selected := action.choice {
				s.dialog.choice = selected
			}
			if number := action.number {
				s.dialog.number = number
			}
			if s.dialog.kind == 'text' && s.dialog.text.choices_follow
				&& s.dialog.text.state == .closing {
				return gamescript.EventInput{
					ui_done: true
				}
			}
			if s.dialog.text.state == .closed {
				s.dialog.kind = ''
				return gamescript.EventInput{
					ui_done: true
					choice:  s.dialog.choice
					number:  s.dialog.number
				}
			}
		}
		else {}
	}

	return gamescript.EventInput{}
}

// Headless playback supplies input to the same menu and message state
// machines used by SDL. It never completes an EventRunner wait directly.
fn (s GameSession) probe_input(tick int) FrameInput {
	if tick % 2 != 0 {
		return FrameInput{}
	}
	if s.dialog.kind == 'enter_name' {
		menu := s.dialog.name
		if menu.value == '' {
			return FrameInput{
				confirm: true
			}
		}
		if menu.cursor.y < 5 {
			return FrameInput{
				down: true
			}
		}
		return FrameInput{
			right:   menu.cursor.x == 0
			confirm: menu.cursor.x == 1
		}
	}
	return FrameInput{
		confirm: true
	}
}
