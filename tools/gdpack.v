module main

import core
import os

// gdpack is a small CLI tool to inspect/pack gamedata for the core kernel.
// Usage: gdpack <gamedata_dir> [tilesets|maps|names]
fn main() {
	if os.args.len < 3 {
		println('usage: gdpack <gamedata_dir> [tilesets|names]')
		return
	}
	dir := os.args[1]
	cmd := os.args[2]
	match cmd {
		'tilesets' {
			ts := core.load_tilesets(os.join_path(dir, 'oneshot_tilesets.json')) or {
				println('ERR: ${err}')
				return
			}
			println('tilesets: ${ts.len}')
		}
		'names' {
			mn := core.load_map_names(os.join_path(dir, 'oneshot_map_names.json')) or {
				println('ERR: ${err}')
				return
			}
			println('map names: ${mn.len}')
		}
		else {
			println('unknown subcommand: ${cmd}')
		}
	}
}