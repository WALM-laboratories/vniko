module core

import os

// Fs is the platform-agnostic file seam (core/interfaces.v). OsFs is the
// host-FS implementation the Linux/SDL2 exporter ships: it reads
// game/gamedata directly (no .pak) and resolves relative paths from the
// repo dir the exporter passes as wd. Console exporters map these to
// disc IO; nothing in core calls os directly for gamedata reads.
pub struct OsFs {
pub:
	wd string
}

// rel resolves a gamedata path relative to wd (absolute paths pass
// through untouched) — the "относительные пути" half of the Fs seam;
// read_file/exists resolve through the same rule before touching the host
// FS, so console exporters map one function to disc IO.
pub fn (fs OsFs) rel(base string, path string) string {
	if os.is_abs_path(path) {
		return path
	}
	return os.join_path(base, path)
}

// read_file resolves a path relative to wd (absolute paths pass through)
// and returns the file text — the one gamedata primitive the kernel needs
// (TMX, events json, tsx lookups go through the exporter for now; the
// seam is proven by os_fs_roundtrip in cmd/loadtest).
pub fn (fs OsFs) read_file(path string) !string {
	abs := if os.is_abs_path(path) { path } else { os.join_path(fs.wd, path) }
	return os.read_file(abs)
}

pub fn (fs OsFs) read(path string) !string {
	return fs.read_file(path)
}

// exists resolves relative to wd and reports presence.
pub fn (fs OsFs) exists(path string) bool {
	abs := if os.is_abs_path(path) { path } else { os.join_path(fs.wd, path) }
	return os.is_file(abs)
}

// gamedata_rel is the canonical relative root the kernel reads data from
// (matches game/gamedata in the repo; README pub const game_data_rel).
pub const game_data_rel = 'game/gamedata'
