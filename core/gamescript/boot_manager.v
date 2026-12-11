module gamescript

import strconv

// Source: src/BootManager.cs. No texture, audio, file, or platform operations here.
// Host performs resource jobs and acknowledges completion through BootInput.
pub enum BootStep {
	begin
	break_before_felix
	felix_fadein
	felix_display
	felix_fadeout
	futurecat_logo_fadein
	futurecat_logo_display
	futurecat_logo_fadeout
	komodo_logo_fadein
	komodo_logo_display
	komodo_logo_fadeout
	fmod_logo_fadein
	fmod_logo_display
	fmod_logo_fadeout
	language_select_fadein
	language_select
	language_select_fadeout
	autosave_explain_fadein
	autosave_explain
	autosave_explain_fadeout
	demo_title_fadein
	demo_title_display
	demo_title_fadeout
	demo_explain_fadein
	demo_explain_display
	demo_explain_fadeout
	demo_end_fadein
	demo_end_display
	demo_end_fadeout
	break_before_console
	console_show_bios_logo
	console_text
	console_load_sounds
	console_text2
	console_load_textures
	console_text3
	break_before_big_logo
	big_logo_before_sound
	big_logo_after_sound
	twm_logo_fadeout
	complete
}
pub enum BootCommandKind {
	play_sound
	play_song
	fade_song
	load_sound_list
	load_next_sound
	load_next_texture
	load_remaining_assets
	select_language
	init_desktop
	release_boot_assets
	shutdown
}
pub struct BootCommand {
pub:
	kind  BootCommandKind
	value string
}

pub struct BootInput {
pub:
	confirm     bool
	cancel      bool
	click       bool
	left        bool
	right       bool
	sound_count int
	// Set these from the engine's actual queues; never claim complete before all jobs finish.
	next_sound       string
	next_texture     string
	all_assets_ready bool
}

pub struct BootManager {
pub mut:
	step               BootStep
	timer              int
	opacity            f32
	bulb               SpinningBulbIcon
	lines              []string
	bios               []string // three localized text inputs in original order, host applies English fallback
	src_text           string
	text_offset        int
	text_delay         int = 12
	languages          []string
	language_index     int
	language_present   bool
	timed_demo         bool
	include_fmod_logo  bool // false by default, enable only when applicable to the actual backend
	skipping_console   bool
	shutdown_requested bool
	max_console_lines  int = 128 // bounded console scrollback for small-memory targets
}

pub fn (b BootManager) complete() bool {
	return b.step == .complete
}

pub fn (b BootManager) show_os() bool {
	return b.step in [.twm_logo_fadeout, .complete]
}

pub fn (b BootManager) force_boot_screen_size() bool {
	return int(b.step) < int(BootStep.break_before_big_logo)
}

fn (mut b BootManager) go(step BootStep) {
	b.step = step
	b.timer = 0
}

pub fn (mut b BootManager) restart() {
	b.go(.break_before_console)
	b.lines.clear()
	b.src_text = ''
	b.text_offset = 0
	b.text_delay = 12
	b.skipping_console = false
	b.shutdown_requested = false
	b.opacity = 0
}

pub fn (mut b BootManager) end_demo() {
	b.restart()
	b.go(.demo_end_fadein)
}

fn (mut b BootManager) fade(step BootStep, frames int, inwards bool) bool {
	b.opacity = if inwards { f32(b.timer) / frames } else { 1 - f32(b.timer) / frames }
	if b.timer >= frames {
		b.opacity = if inwards { f32(1) } else { f32(0) }
		b.go(step)
		return true
	}
	return false
}

fn (mut b BootManager) set_bios(index int) {
	b.src_text = if index < b.bios.len { b.bios[index] } else { '' }
	b.text_offset = 0
}

fn (mut b BootManager) add_console(text string) {
	if b.lines.len == 0 { b.lines << '' }
	b.lines[b.lines.len - 1] += text
}

fn (mut b BootManager) new_console_line() {
	if b.max_console_lines > 0 && b.lines.len >= b.max_console_lines { b.lines.delete(0) }
	b.lines << ''
}

fn (mut b BootManager) set_last(text string) {
	if b.lines.len == 0 { b.lines << '' }
	b.lines[b.lines.len - 1] = text
}

// Processes a bounded chunk per update, even for malformed or enormous text assets.
fn (mut b BootManager) process_text(sound_count int) ![]BootCommand {
	mut commands := []BootCommand{}
	mut budget := 4096
	for b.text_offset < b.src_text.len && b.text_delay <= 0 && budget > 0 {
		budget--
		offset := b.text_offset
		tail := b.src_text[offset..]
		if tail[0] == `@` {
			if n := tail.index(' ') {
				if n > 0 {
					name := tail[1..n]
					b.text_offset += n + 1
					match name {
						'WAIT' {
							rest := b.src_text[b.text_offset..]
							end := rest.index(' ') or { return error('invalid BIOS WAIT') }
							number := rest[..end]
							if number.len == 0
								|| number.runes().any(it !in [`0`, `1`, `2`, `3`, `4`, `5`, `6`, `7`, `8`, `9`, `.`]) {
								return error('invalid BIOS delay')
							}
							seconds := strconv.atof64(number)!
							if seconds < 0 || seconds > 3600 {
								return error('BIOS delay outside supported range')
							}
							b.text_delay = int(seconds * 60)
							b.text_offset += end + 1
						}
						'SOUNDS' {
							b.add_console(sound_count.str())
						}
						'SCANSOUNDS' {
							commands << BootCommand{
								kind: .load_sound_list
							}
							return commands
						}
						else {
							b.add_console('@' + name)
						}
					}

					continue
				}
			}
		}
		if tail[0] == `\n` {
			b.new_console_line()
			b.text_offset++
			b.text_delay = 12
			continue
		}
		mut end := offset + 1
		for end < b.src_text.len && (b.src_text[end] & 0xc0) == 0x80 {
			end++
		}
		b.add_console(b.src_text[offset..end])
		b.text_offset = end
	}
	return commands
}

pub fn (mut b BootManager) tick(i BootInput) ![]BootCommand {
	mut out := []BootCommand{}
	if b.complete() || b.shutdown_requested { return out }
	b.timer++
	b.bulb.tick()
	skip := i.confirm || i.cancel || i.click
	if b.skipping_console {
		if i.all_assets_ready {
			b.skipping_console = false
			b.go(.break_before_big_logo)
		}
		return out
	}
	if skip
		&& b.step in [.console_show_bios_logo, .console_text, .console_text2, .console_text3, .console_load_sounds, .console_load_textures] {
		b.skipping_console = true
		b.opacity = 0
		b.timer = 0
		return [BootCommand{ kind: .fade_song, value: '1' }, BootCommand{
			kind: .load_remaining_assets
		}]
	}
	match b.step {
		.begin {
			b.lines.clear()
			b.go(.break_before_felix)
		}
		.break_before_felix {
			if b.timer >= 30 || skip { b.go(.felix_fadein) }
		}
		.felix_fadein {
			b.fade(.felix_display, 30, true)
		}
		.felix_display {
			if b.timer >= 120 || skip { b.go(.felix_fadeout) }
		}
		.felix_fadeout {
			b.fade(.futurecat_logo_fadein, 30, false)
		}
		.futurecat_logo_fadein {
			b.fade(.futurecat_logo_display, 30, true)
		}
		.futurecat_logo_display {
			if b.timer >= 120 || skip { b.go(.futurecat_logo_fadeout) }
		}
		.futurecat_logo_fadeout {
			b.fade(.komodo_logo_fadein, 30, false)
		}
		.komodo_logo_fadein {
			b.fade(.komodo_logo_display, 30, true)
		}
		.komodo_logo_display {
			if b.timer >= 120 || skip { b.go(.komodo_logo_fadeout) }
		}
		.komodo_logo_fadeout, .fmod_logo_fadeout {
			next := if b.step == .komodo_logo_fadeout && b.include_fmod_logo {
				BootStep.fmod_logo_fadein
			} else if b.language_present || b.languages.len == 0 {
				BootStep.autosave_explain_fadein
			} else {
				BootStep.language_select_fadein
			}
			b.fade(next, 30, false)
		}
		.fmod_logo_fadein {
			b.fade(.fmod_logo_display, 30, true)
		}
		.fmod_logo_display {
			if b.timer >= 120 || skip { b.go(.fmod_logo_fadeout) }
		}
		.language_select_fadein {
			b.fade(.language_select, 30, true)
		}
		.language_select {
			if b.languages.len == 0 {
				b.go(.autosave_explain_fadein)
			} else if i.left || i.right {
				b.language_index = (b.language_index + b.languages.len + if i.left { -1 } else { 1 }) % b.languages.len
				out << BootCommand{
					kind:  .play_sound
					value: 'menu_cursor'
				}
			} else if i.confirm {
				b.go(.language_select_fadeout)
				out << BootCommand{
					kind:  .play_sound
					value: 'menu_decision'
				}
			}
		}
		.language_select_fadeout {
			if b.fade(.autosave_explain_fadein, 30, false) && b.language_index >= 0 && b.language_index < b.languages.len { out << BootCommand{
					kind:  .select_language
					value: b.languages[b.language_index]
				} }
		}
		.autosave_explain_fadein {
			b.fade(.autosave_explain, 30, true)
		}
		.autosave_explain {
			if b.timer >= 300 || skip { b.go(.autosave_explain_fadeout) }
		}
		.autosave_explain_fadeout {
			b.fade(if b.timed_demo {
				BootStep.demo_title_fadein
			} else {
				BootStep.break_before_console
			}, 30, false)
		}
		.demo_title_fadein {
			b.fade(.demo_title_display, 30, true)
		}
		.demo_title_display {
			if i.confirm {
				b.go(.demo_title_fadeout)
				out << BootCommand{
					kind:  .play_sound
					value: 'menu_decision'
				}
			}
		}
		.demo_title_fadeout {
			b.fade(.demo_explain_fadein, 30, false)
		}
		.demo_explain_fadein {
			b.fade(.demo_explain_display, 30, true)
		}
		.demo_explain_display {
			if b.timer >= 600 || skip { b.go(.demo_explain_fadeout) }
		}
		.demo_explain_fadeout {
			b.fade(.break_before_console, 30, false)
		}
		.demo_end_fadein {
			b.fade(.demo_end_display, 30, true)
		}
		.demo_end_display {
			if b.timer >= 900 || skip { b.go(.demo_end_fadeout) }
		}
		.demo_end_fadeout {
			if b.timer >= 30 {
				if b.timed_demo {
					b.opacity = 0
					b.go(.begin)
				} else {
					b.shutdown_requested = true
					out << BootCommand{
						kind: .shutdown
					}
				}
			} else {
				b.opacity = 1 - f32(b.timer) / 30
			}
		}
		.break_before_console {
			if b.timer >= 60 || skip {
				b.go(.console_show_bios_logo)
				out << BootCommand{
					kind:  .play_song
					value: 'computer_startup'
				}
			}
		}
		.console_show_bios_logo {
			b.opacity = 1
			if b.timer >= 60 {
				b.go(.console_text)
				b.set_bios(0)
			}
		}
		.console_text, .console_text2, .console_text3 {
			if b.timer >= b.text_delay {
				b.timer = 0
				b.text_delay = 0
				if b.text_offset < b.src_text.len {
					out << b.process_text(i.sound_count)!
				} else {
					if b.step == .console_text {
						b.go(.console_load_sounds)
					} else if b.step == .console_text2 {
						b.go(.console_load_textures)
					} else {
						b.opacity = 0
						b.go(.break_before_big_logo)
						out << BootCommand{
							kind:  .fade_song
							value: '1'
						}
					}
				}
			}
		}
		.console_load_sounds {
			if i.next_sound != '' {
				b.set_last(i.next_sound)
				out << BootCommand{
					kind:  .load_next_sound
					value: i.next_sound
				}
			} else {
				b.set_last('')
				b.set_bios(1)
				b.go(.console_text2)
			}
		}
		.console_load_textures {
			if b.timer > 1 {
				b.timer = 0
				if i.next_texture != '' {
					b.set_last(if i.next_texture.starts_with('the_world_machine/') {
						i.next_texture.trim_string_left('the_world_machine/') + '.xnb'
					} else {
						i.next_texture
					})
					out << BootCommand{
						kind:  .load_next_texture
						value: i.next_texture
					}
				} else {
					b.set_last('')
					b.set_bios(2)
					b.go(.console_text3)
				}
			}
		}
		.break_before_big_logo {
			if b.timer >= 60 || skip {
				b.opacity = 0
				b.go(.big_logo_before_sound)
				out << BootCommand{
					kind: .play_song
				}
				out << BootCommand{
					kind: .init_desktop
				}
			}
		}
		.big_logo_before_sound {
			b.opacity = f32(b.timer / 3) / 20
			if b.timer == 30 { out << BootCommand{
					kind:  .play_sound
					value: 'twm_startup'
				} }
			if b.timer >= 60 {
				b.opacity = 1
				b.go(.big_logo_after_sound)
			}
		}
		.big_logo_after_sound {
			if b.timer >= 120 || skip { b.go(.twm_logo_fadeout) }
		}
		.twm_logo_fadeout {
			b.opacity = 1 - f32(b.timer / 3) / 40
			if b.timer >= 120 {
				b.opacity = 0
				b.go(.complete)
				out << BootCommand{
					kind: .release_boot_assets
				}
			}
		}
		.complete {}
	}

	return out
}
