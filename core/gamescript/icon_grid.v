module gamescript

pub struct IconGridEntry {
pub mut:
	icon FileIcon
	cell Vec2
}

pub enum IconGridActionKind {
	none
	selected
	launch
	open_folder
	begin_drag
}
pub struct IconGridAction {
pub:
	kind IconGridActionKind
	node TWMFileNode
	path string
}

pub struct IconGrid {
pub mut:
	path               string = '/'
	browser            bool
	bounds             Vec2
	columns            int
	rows               int
	visible_rows       int
	row_start          int
	entries            []IconGridEntry
	selected           string
	clicked            string
	held               string
	frames_since_click int = 30
	click_pos          Vec2
}

fn grid_node_key(n TWMFileNode) string {
	return '${n.parent_path}${n.name}:${n.is_folder}:${int(n.program)}'
}

pub fn new_icon_grid(path string, size Vec2, browser bool, mut fs TWMFilesystem) !IconGrid {
	mut g := IconGrid{
		path:    path
		browser: browser
	}
	g.refresh(size, mut fs)!
	return g
}

pub fn (g IconGrid) cell_position(cell Vec2) Vec2 {
	return Vec2{cell.x * 84 + 4, (cell.y - g.row_start) * 72 + 4}
}

pub fn (g IconGrid) cell_index(cell Vec2) int {
	for i, e in g.entries {
		if e.cell == cell { return i }
	}
	return -1
}

fn (g IconGrid) first_free() ?Vec2 {
	for i in 0 .. g.columns * g.rows {
		p := if g.browser {
			Vec2{i % g.columns, i / g.columns}
		} else {
			Vec2{i / g.rows, i % g.rows}
		}
		if g.cell_index(p) < 0 { return p }
	}
	return none
}

pub fn (mut g IconGrid) refresh(size Vec2, mut fs TWMFilesystem) ! {
	if size.x < 92 || size.y < 80 { return error('icon area too small') }
	mut dir := fs.get_dir(g.path) or { return error('virtual directory missing') }
	g.bounds = size
	g.columns = (size.x - 8) / 84
	g.visible_rows = (size.y - 8) / 72
	g.rows = g.visible_rows
	if g.browser {
		g.rows = clamp_int((dir.contents.len + g.columns - 1) / g.columns, g.visible_rows,
			2147483647)
	} else if g.path == '/' && dir.contents.len > g.columns * g.rows {
		fs.move_files_off_desktop(g.columns * g.rows)
		dir = fs.get_dir(g.path) or { return error('virtual directory missing') }
	}
	if dir.contents.len > g.columns * g.rows { return error('error_too_many_items') }
	old := g.entries.clone()
	g.entries.clear()
	if !g.browser {
		for e in old {
			if e.cell.x < g.columns && e.cell.y < g.rows
				&& dir.contents.any(grid_node_key(it) == grid_node_key(e.icon.file)) {
				g.entries << e
			}
		}
	}
	for n in dir.contents {
		if g.entries.any(grid_node_key(it.icon.file) == grid_node_key(n)) { continue
		 }
		p := g.first_free() or { return error('error_too_many_items') }
		mut icon := new_file_icon(n)
		for previous in old {
			if grid_node_key(previous.icon.file) == grid_node_key(n) {
				icon = previous.icon
				icon.file = n
				break
			}
		}
		g.entries << IconGridEntry{
			icon: icon
			cell: p
		}
	}
	g.row_start = clamp_int(g.row_start, 0, g.rows - g.visible_rows)
	if !g.entries.any(grid_node_key(it.icon.file) == g.selected) {
		g.selected = ''
		g.clicked = ''
	}
}

pub fn (g IconGrid) selected_icon() ?FileIcon {
	for e in g.entries {
		if grid_node_key(e.icon.file) == g.selected { return e.icon }
	}
	return none
}

pub fn (g IconGrid) hit(pos Vec2) ?FileIcon {
	if !(Rect{0, 0, g.bounds.x, g.bounds.y}).is_vec2_in_rect(pos) { return none }
	for e in g.entries {
		if e.cell.y >= g.row_start && e.cell.y < g.row_start + g.visible_rows
			&& e.icon.click_area(g.cell_position(e.cell)).is_vec2_in_rect(pos) {
			return e.icon
		}
	}
	return none
}

pub fn (mut g IconGrid) tick(offset Vec2, input PointerInput, consumed bool, tutorial TutorialStep, allow_launch bool) IconGridAction {
	if g.frames_since_click <= 30 { g.frames_since_click++ }
	pos := input.position - offset
	if g.clicked != '' {
		if !input.held {
			g.clicked = ''
			return IconGridAction{}
		}
		if f := g.selected_icon() {
			dummy := !f.file.is_folder && f.file.program == .dummy_file_for_tutorials
			dx := pos.x - g.click_pos.x
			dy := pos.y - g.click_pos.y
			if (tutorial in [.drag_file, .complete] || (tutorial == .movefile_drag_file && dummy))
				&& (dx > 3 || dx < -3 || dy > 3 || dy < -3) {
				g.held = g.clicked
				g.clicked = ''
				return IconGridAction{
					kind: .begin_drag
					node: f.file
					path: g.path
				}
			}
		}
		return IconGridAction{}
	}
	if consumed || !input.clicked
		|| tutorial !in [.complete, .drag_file, .launch_application, .delete_click_file, .movefile_drag_file] {
		return IconGridAction{}
	}
	if !(Rect{0, 0, g.bounds.x, g.bounds.y}).is_vec2_in_rect(pos) { return IconGridAction{} }
	f := g.hit(pos) or {
		g.selected = ''
		return IconGridAction{}
	}
	key := grid_node_key(f.file)
	if g.frames_since_click < 30 && g.selected == key {
		g.frames_since_click = 30
		if allow_launch { return IconGridAction{
				kind: if g.browser && f.file.is_folder { .open_folder } else { .launch }
				node: f.file
				path: if f.file.is_folder { f.file.parent_path + f.file.name + '/' } else { g.path }
			}
		 }
		return IconGridAction{}
	}
	g.selected = key
	g.clicked = key
	g.click_pos = pos
	g.frames_since_click = 0
	return IconGridAction{
		kind: .selected
		node: f.file
		path: g.path
	}
}

pub fn (mut g IconGrid) tick_icons(tutorial TutorialStep, solstice bool, mut rng RandomSource) {
	for mut entry in g.entries {
		entry.icon.tick(tutorial)
		entry.icon.tick_glitch(solstice, mut rng)
	}
}

pub fn (mut g IconGrid) finish_drag() {
	g.held = ''
	g.clicked = ''
}

// reposition places a desktop icon at the drop cell, swapping any occupant.
pub fn (mut g IconGrid) reposition(node TWMFileNode, pos Vec2) bool {
	if g.browser || node.parent_path != g.path || pos.x < 4 || pos.y < 4 { return false }
	target := Vec2{(pos.x - 4) / file_icon_cell.x, (pos.y - 4) / file_icon_cell.y}
	if target.x >= g.columns || target.y >= g.rows { return false }
	for i, entry in g.entries {
		if grid_node_key(entry.icon.file) == grid_node_key(node) && entry.cell != target {
			j := g.cell_index(target)
			if j >= 0 { g.entries[j].cell = entry.cell }
			g.entries[i].cell = target
			return true
		}
	}
	return false
}

pub struct IconDropResult {
pub:
	moved       bool
	error_key   string
	destination string
}

// Pure virtual move policy: caller routes a drop to the frontmost target grid, then refreshes affected grids.
pub fn (mut g IconGrid) drop(mut fs TWMFilesystem, node TWMFileNode, pos Vec2, tutorial TutorialStep) IconDropResult {
	cross := node.parent_path != g.path
	if node.is_folder && cross { return IconDropResult{
			error_key: 'error_move_folder'
		} }
	if node.move_restricted && cross { return IconDropResult{
			error_key: 'error_move_restricted'
		} }
	mut dest := g.path
	if f := g.hit(pos) {
		if f.file.is_folder && !node.is_folder { dest = f.file.parent_path + f.file.name + '/' }
	}
	if dest != node.parent_path {
		if node.move_restricted || fs.is_path_move_restricted(dest) { return IconDropResult{
				error_key: 'error_move_restricted'
			} }
		if tutorial != .complete && node.program == .dummy_file_for_tutorials
			&& dest != folder_movefile_folder2 {
			return IconDropResult{}
		}
		if dest == g.path && !g.browser && g.entries.len >= g.columns * g.rows { return IconDropResult{
				error_key: 'error_too_many_items'
			} }
		from := fs.get_dir(node.parent_path) or { return IconDropResult{} }
		if !from.contents.any(grid_node_key(it) == grid_node_key(node)) { return IconDropResult{} }
		_ := fs.get_dir(dest) or { return IconDropResult{} }
		fs.move_file(node, dest)
		return IconDropResult{
			moved:       true
			destination: dest
		}
	}
	return IconDropResult{}
}
