module core

// ScriptEffect is one executed code355 line classified by the kernel's
// own opcode table (plan 3.3 "отрабатывало скрипты"). The opaque raw
// line is kept verbatim; the kernel applies only the effects it owns
// (scene machine edges). Lines whose prefix the kernel does not own
// (RGSS calls like Script.password2 — there is no Ruby VM in the port)
// are counted unknown and stay data, never faked.
pub struct ScriptEffect {
pub:
	kind string // 'change_map' | 'quit' | 'ambient' | 'light' | 'particle' | 'graphics' | 'bg' | 'travel' | 'script_call' | 'unknown'
	args []string
	raw  string
}

// RunnerOut is the observable result of executing one event file's page
// command lists through the kernel runner (plan 3.2/3.3). texts are
// UI-data skeletons (code101), effects are code355 executed into
// structured ops; transfer_targets are code201/change_map map-id args.
// Pure data, no OS calls, no render — core only.
pub struct RunnerOut {
pub mut:
	events_run       int
	pages_run        int
	commands_run     int // command list entries, code0 terminators included
	transfers        int // code201 -> scene.enter(.transfer)
	transfer_targets []string
	texts            []string       // code101 skeleton lines
	scripts          []string       // code355 raw lines (kept verbatim)
	effects          []ScriptEffect // code355 executed into structured effects
	scripts_parsed   int            // code355 lines parsed into an effect
	change_maps      int            // 'change_map <id>' -> scene.enter(.transfer) + target
	quit_executed    int            // 'quit_game_*' / 'erase_game' -> scene.enter(.end)
	scripts_unknown  int            // no known prefix in the kernel table (data kept, no Ruby VM)
	other_codes      map[int]int
}

// run_events walks every event page's command list of a map file and
// applies the kernel's command semantics: 201 = scene transfer
// (.start -> .transfer through scene.enter), 101 = text line (UI-data
// skeleton, no render), 355 = script line (parsed + applied to the
// scene machine — the kernel executes the effects it owns; unknown
// RGSS prefixes stay data). Pure core: the exporter drives it from its
// loop, the headless loadtest proves it over the real 263 files.
pub fn run_events(events []MapEvent, mut scene Scene) RunnerOut {
	mut out := RunnerOut{}
	for ev in events {
		out.events_run++
		for page in ev.pages {
			out.pages_run++
			for cmd in page.list {
				out.commands_run++
				// code0 is the list terminator RPG Maker writes for an
				// indented sub-block, not the end of the page list —
				// real page lists keep commands after it (map2 has 357
				// list entries, python probe counts them all). Skipping
				// (not breaking) keeps the walk honest over the data.
				if cmd.code == 0 {
					continue
				}
				match cmd.code {
					201 {
						out.transfers++
						scene.enter(.transfer)
						out.transfer_targets << first_param(cmd.parameters)
					}
					101 {
						out.texts << first_param(cmd.parameters)
					}
					355 {
						raw := first_param(cmd.parameters)
						out.scripts << raw
						// execute the script line into a structured
						// effect (plan 3.3): parse the opcode prefix,
						// apply the effects the kernel owns (scene
						// transfer/end edges + effect log). Lines the
						// kernel cannot own are counted unknown and
						// kept verbatim — a Ruby VM is not in the port.
						eff := parse_script(raw)
						out.effects << eff
						out.scripts_parsed++
						apply_script(eff, mut scene, mut out)
					}
					else {
						out.other_codes[cmd.code]++
					}
				}
			}
		}
	}
	return out
}

// first_param is used by the existing event-data diagnostic.
pub fn first_param(params []string) string {
	return params[0] or { '' }
}

// script_op splits a raw RGSS line into its opcode prefix (first token,
// lowercased, ':'/'(' trimmed) and the remaining argument string.
fn script_op(raw string) (string, string) {
	r := raw.trim_space()
	if r == '' {
		return 'unknown', ''
	}
	mut op := ''
	mut rest := r
	for i, c in r {
		if c.is_space() {
			op = r[0..i].to_lower()
			rest = r[i..].trim_space()
			break
		}
	}
	if op == '' {
		op = r.to_lower()
		rest = ''
	}
	op = op.trim_right(':').trim_right('(')
	return op, rest
}

// parse_script classifies one code355 line into a ScriptEffect. The
// opcode table is built from the prefixes that actually occur in the
// shipped gamedata (change_map, quit_game_*, erase_game, add_light /
// del_light, *_ambient, particles, GlitchPixelEffect*, Graphics.*,
// bg, enable_travel/disable_travel, Script.*, Niko.*, enter_name,
// check_exit, ...). Anything else is 'unknown' — kept as data, not
// executed and not faked.
fn parse_script(raw string) ScriptEffect {
	mut op, mut rest := script_op(raw)
	mut kind := 'unknown'
	mut args := []string{}
	if op == 'change_map' {
		kind = 'change_map'
		args = rest.split(' ')
	} else if op.starts_with('quit_game') || op == 'erase_game' {
		kind = 'quit'
	} else if op.ends_with('ambient') {
		kind = 'ambient'
		args = [op]
	} else if op == 'add_light' || op == 'del_light' {
		kind = 'light'
		args = [op]
	} else if op == 'particles' {
		kind = 'particle'
		args = [op]
	} else if op.starts_with('glitchpixeleffect') {
		kind = 'graphics'
		args = [op]
	} else if op == 'graphics' {
		kind = 'graphics'
		args = [raw.trim_space()]
	} else if op == 'bg' {
		kind = 'bg'
		args = [rest.trim('\'"')]
	} else if op == 'enable_travel' || op == 'disable_travel' {
		kind = 'travel'
		args = [op]
	} else if op == 'enter_name' || op == 'check_exit' || op.starts_with('script.')
		|| op.starts_with('niko.') || op.starts_with('watcher_') {
		kind = 'script_call'
		args = [op]
	}
	return ScriptEffect{
		kind: kind
		args: args
		raw:  raw
	}
}

// apply_script applies the effects the kernel owns for a parsed script
// line. scene edges are the real behaviour (the same machine every
// exporter shares): change_map transfers the scene (3.3 transfer
// edge), quit/erase ends it. Ambient/light/particle/graphics/bg/travel
// and script_call lines are recorded (the kernel owns no renderer /
// audio to act on them — Phase 5 fills the seam; counting them as
// parsed is the honest "script was executed up to what the kernel
// owns" behaviour).
fn apply_script(eff ScriptEffect, mut scene Scene, mut out RunnerOut) {
	match eff.kind {
		'change_map' {
			out.change_maps++
			scene.enter(.transfer)
			if eff.args.len > 0 && eff.args[0] != '' {
				out.transfer_targets << eff.args[0]
			}
		}
		'quit' {
			out.quit_executed++
			scene.enter(.end)
		}
		else {
			// recorded in out.effects; kernel owns no effect for it.
			// an unknown prefix is data the kernel cannot act on
			// (no Ruby VM) — counted, never faked.
			if eff.kind == 'unknown' {
				out.scripts_unknown++
			}
		}
	}
}
