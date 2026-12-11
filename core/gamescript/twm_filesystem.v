// Source: src/TWM/Filesystem/TWMFilesystem.cs
module gamescript

pub const folder_desktop = '/'
pub const folder_mydocuments = '/docs_foldername/'
pub const folder_mygames = '/docs_foldername/mygames_foldername/'
pub const folder_mygamesoneshot = '/docs_foldername/mygames_foldername/oneshot_foldername/'
pub const folder_help = '/help_foldername/'
pub const folder_portals = '/portals_foldername/'
pub const folder_wallpapers = '/wallpapers_foldername/'
pub const folder_themes = '/themes_foldername/'
pub const folder_movefile_folder1 = '/movefile_tutorial_folder1_name/'
pub const folder_movefile_folder2 = '/movefile_tutorial_folder2_name/'
pub const tutorial_dummy_file_name = 'tutorial_dummyfile_filename'

pub enum FilesystemEventKind {
	write_or_delete
	move
	move_documents_to_top_left
}
pub struct FilesystemEvent {
pub:
	kind FilesystemEventKind
	path string
}

pub struct FilesystemSaveData {
pub mut:
	files   []TWMFileNode
	folders []string
}

pub struct TWMFilesystem {
mut:
	directories  map[string]TWMFolder
	folder_order []string
	events       []FilesystemEvent
}

// A queue replaces C# delegates; the virtual desktop drains it after an operation.
pub fn (mut fs TWMFilesystem) take_events() []FilesystemEvent {
	result := fs.events.clone()
	fs.events.clear()
	return result
}

fn (mut fs TWMFilesystem) notify(kind FilesystemEventKind, path string) {
	fs.events << FilesystemEvent{
		kind: kind
		path: path
	}
}

pub fn twm_parent_path(path string) string {
	if path.len == 0 { return '' }
	trimmed := path[..path.len - 1]
	i := trimmed.last_index('/') or { return '' }
	return trimmed[..i + 1]
}

pub fn twm_file_name_from_path(path string) string {
	i := path.last_index('/') or { return path }
	return path[i + 1..]
}

pub fn (fs TWMFilesystem) get_dir(path string) ?TWMFolder {
	return fs.directories[path] or { return none }
}

pub fn (fs TWMFilesystem) file_exists(path string) bool {
	dir := fs.get_dir(twm_parent_path(path)) or { return false }
	name := twm_file_name_from_path(path)
	return dir.contents.any(it.name == name)
}

pub fn (fs TWMFilesystem) is_path_move_restricted(path string) bool {
	return path == folder_wallpapers || path == folder_themes
}

fn (mut fs TWMFilesystem) remove_at(path string, i int) {
	mut dir := fs.directories[path] or { return }
	if i < 0 || i >= dir.contents.len { return }
	dir.contents.delete(i)
	fs.directories[path] = dir
}

pub fn (mut fs TWMFilesystem) delete(path string) {
	mut name := twm_file_name_from_path(path)
	if dir := fs.get_dir(path) {
		name = dir.node.name
		fs.directories.delete(path)
		fs.folder_order = fs.folder_order.filter(it != path)
	}
	parent := twm_parent_path(path)
	dir := fs.get_dir(parent) or { return }
	for i, node in dir.contents {
		if node.name == name {
			fs.remove_at(parent, i)
			fs.notify(.write_or_delete, parent)
			return
		}
	}
}

pub fn (mut fs TWMFilesystem) delete_node(node TWMFileNode) {
	dir := fs.get_dir(node.parent_path) or { return }
	for i, entry in dir.contents {
		if entry.name == node.name && entry.is_folder == node.is_folder
			&& (entry.is_folder || entry.program == node.program) {
			fs.remove_at(node.parent_path, i)
			break
		}
	}
	fs.notify(.write_or_delete, node.parent_path)
}

pub fn (mut fs TWMFilesystem) move_file(file TWMFileNode, to string) {
	from := file.parent_path
	src := fs.get_dir(from) or { return }
	if to !in fs.directories { return }
	for i, entry in src.contents {
		if !entry.is_folder && entry.program == file.program && entry.name == file.name {
			fs.remove_at(from, i)
			break
		}
	}
	mut target := fs.directories[to]
	mut moved := file
	moved.parent_path = to
	target.contents << moved
	fs.directories[to] = target
	fs.notify(.move, from)
	fs.notify(.move, to)
}

pub fn (mut fs TWMFilesystem) create_default_files() {
	fs.directories = map[string]TWMFolder{}
	fs.folder_order.clear()
	fs.add_dir('/')
}

pub fn (mut fs TWMFilesystem) create_documents_folder() {
	fs.add_dir(folder_mygamesoneshot)
}

pub fn (mut fs TWMFilesystem) add_dir(path string) {
	if path in fs.directories || path == '' { return }
	parts := path.split('/').filter(it != '')
	name := if parts.len == 0 { 'desktop_foldername' } else { parts.last() }
	mut folder := new_twm_folder(name)
	parent := twm_parent_path(path)
	folder.node.parent_path = parent
	fs.directories[path] = folder
	fs.folder_order << path
	if parent != '' { fs.add_dir(parent) }
	if parent in fs.directories {
		mut dir := fs.directories[parent]
		dir.contents << folder.node
		fs.directories[parent] = dir
		fs.notify(.write_or_delete, parent)
	}
}

pub fn (fs TWMFilesystem) item_count(path string) int {
	dir := fs.get_dir(path) or { return 0 }
	return dir.contents.len
}

pub fn (fs TWMFilesystem) find_named_file(file TWMFileNode) ?TWMFileNode {
	for path in fs.folder_order {
		dir := fs.get_dir(path) or { continue }
		for node in dir.contents {
			if !node.is_folder && node.program == file.program && node.name == file.name {
				return node
			}
		}
	}
	return none
}

pub fn (mut fs TWMFilesystem) write_file(path string, file TWMFileNode) ! {
	if old := fs.find_named_file(file) { fs.delete_node(old) }
	if path !in fs.directories {
		return error('could not find path when creating ${file.name}: ${path}')
	}
	mut node := file
	node.parent_path = path
	mut dir := fs.directories[path]
	dir.contents << node
	fs.directories[path] = dir
	fs.notify(.write_or_delete, path)
}

fn (mut fs TWMFilesystem) put(path string, icon string, name string, program LaunchableWindowType, args []string, del bool, mov bool) ! {
	mut node := new_twm_file(icon, name, program, args)
	node.delete_restricted = del
	node.move_restricted = mov
	fs.write_file(path, node)!
}

pub fn (mut fs TWMFilesystem) create_oneshot_file() ! {
	fs.notify(.move_documents_to_top_left, '/')
	fs.put('/', 'oneshot', 'oneshot_appname', .oneshot, [], true, false)!
}

pub fn (mut fs TWMFilesystem) create_tutorial_complete_files(wallpapers []string, themes []string) ! {
	fs.put('/', 'customize', 'customize_app_name', .customize, [], true, false)!
	fs.create_help_files()!
	fs.create_wallpaper_files(wallpapers)!
	fs.create_theme_files(themes)!
	fs.create_extra_system_files()!
}

pub fn (mut fs TWMFilesystem) create_extra_system_files() ! {
	if !fs.file_type_exists(.timer) {
		fs.put(folder_mygamesoneshot, 'timer', 'timer_app_filename', .timer, [], true, false)!
	}
	if !fs.file_type_exists(.controls) {
		fs.put('/', 'controls', 'controls_app_filename', .controls, [], true, false)!
	}
	if !fs.file_type_exists(.shutdown) {
		fs.put('/', 'exit', 'shutdown_app_filename', .shutdown, [], true, true)!
	}
}

pub fn (mut fs TWMFilesystem) create_help_files() ! {
	fs.add_dir(folder_help)
	fs.put(folder_help, 'help', 'tutorial_delete_file_filename', .tutorial_delete_file, [], true,
		true)!
	fs.put(folder_help, 'help', 'tutorial_move_file_filename', .tutorial_move_file, [], true, true)!
	fs.put(folder_help, 'help', 'tutorial_introduction_filename', .tutorial_intro_file, [], true,
		true)!
	fs.put(folder_help, 'doc', 'credits_filename', .document, ['credits'], true, false)!
	fs.put(folder_mydocuments, 'doc', 'readme_filename', .document, ['readme'], true, false)!
}

pub fn (mut fs TWMFilesystem) create_delete_tutorial_files() ! {
	fs.add_dir(folder_mydocuments)
	fs.put(folder_mydocuments, 'doc', tutorial_dummy_file_name, .dummy_file_for_tutorials, [
		'readme',
	], false, true)!
}

pub fn (mut fs TWMFilesystem) create_move_tutorial_files() ! {
	fs.add_dir(folder_movefile_folder1)
	fs.add_dir(folder_movefile_folder2)
	fs.put(folder_movefile_folder1, 'doc', tutorial_dummy_file_name, .dummy_file_for_tutorials, [
		'readme',
	], true, false)!
}

pub fn (mut fs TWMFilesystem) create_wallpaper_files(ids []string) ! {
	fs.delete(folder_wallpapers)
	fs.add_dir(folder_wallpapers)
	for id in ids {
		fs.create_wallpaper_file(id)!
	}
}

pub fn (mut fs TWMFilesystem) create_wallpaper_file(id string) ! {
	fs.put(folder_wallpapers, 'wallpaper_thumbs/' + id, id, .wallpaper, [id], true, true)!
}

pub fn (mut fs TWMFilesystem) create_theme_files(ids []string) ! {
	fs.delete(folder_themes)
	fs.add_dir(folder_themes)
	for id in ids {
		fs.create_theme_file(id)!
	}
}

pub fn (mut fs TWMFilesystem) create_theme_file(id string) ! {
	fs.put(folder_themes, 'theme', id, .theme, [id], true, true)!
}

pub fn (fs TWMFilesystem) get_save_data() FilesystemSaveData {
	mut result := FilesystemSaveData{
		folders: fs.folder_order.clone()
	}
	for path in result.folders {
		dir := fs.get_dir(path) or { continue }
		for node in dir.contents {
			if !node.is_folder { result.files << node }
		}
	}
	return result
}

fn (mut fs TWMFilesystem) delete_entire_filesystem() {
	mut nodes := []TWMFileNode{}
	for path in fs.folder_order {
		dir := fs.get_dir(path) or { continue }
		nodes << dir.contents
	}
	for node in nodes {
		fs.delete_node(node)
	}
}

pub fn (mut fs TWMFilesystem) load_save_data(data FilesystemSaveData) ! {
	fs.delete_entire_filesystem()
	fs.directories = map[string]TWMFolder{}
	fs.folder_order.clear()
	for folder in data.folders {
		fs.add_dir(folder)
	}
	for file in data.files {
		fs.write_file(file.parent_path, file)!
	}
}

pub fn (fs TWMFilesystem) file_type_exists(program LaunchableWindowType) bool {
	for path in fs.folder_order {
		dir := fs.get_dir(path) or { continue }
		if dir.contents.any(!it.is_folder && it.program == program) { return true }
	}
	return false
}

pub fn (mut fs TWMFilesystem) move_files_off_desktop(desktop_capacity int) {
	dir := fs.get_dir('/') or { return }
	mut count := dir.contents.len
	mut candidates := dir.contents.filter(!it.is_folder && !it.move_restricted
		&& int(it.program) in [1, 2, 9, 10, 11])
	for count > desktop_capacity && candidates.len > 0 {
		file := candidates.pop()
		fs.move_file(file, folder_mydocuments)
		count--
	}
}
