module gamescript

pub struct BrowserWindow {
pub mut:
	window   TWMWindow = TWMWindow{
		icon:         'folder'
		content_size: Vec2{360, 200}
		buttons:      [TWMWindowButtonType.close, .minimize]
	}
	path     string = '/'
	selected ?TWMFileNode
}

pub fn (mut b BrowserWindow) navigate(fs TWMFilesystem, path string) ! {
	_ := fs.get_dir(path) or { return error('virtual directory not found ${path}') }
	b.path = path
	b.window.title = path.trim_right('/')
	b.selected = none
}

pub fn (b BrowserWindow) breadcrumbs() []string {
	return b.path.split('/').filter(it != '')
}

pub fn (mut b BrowserWindow) folder_up(fs TWMFilesystem, tutorial_complete bool) ! {
	if tutorial_complete && b.path != '/' { b.navigate(fs, twm_parent_path(b.path))! }
}

pub fn (b BrowserWindow) entries(fs TWMFilesystem) []TWMFileNode {
	dir := fs.get_dir(b.path) or { return []TWMFileNode{} }
	return dir.contents.clone()
}

pub fn (b BrowserWindow) delete_request() GameEffect {
	node := b.selected or {
		return GameEffect{
			kind: 'modal_error'
			args: ['delete_no_file_selected_modal']
		}
	}

	if node.delete_restricted { return GameEffect{
			kind: 'modal_error'
			args: ['delete_restricted_modal']
		} }
	return GameEffect{
		kind: 'modal_confirm'
		args: ['delete_confirmation_modal', node.name]
	}
}

pub fn (mut b BrowserWindow) confirm_delete(mut fs TWMFilesystem, response ModalResponse) {
	if response != .yes { return }
	node := b.selected or { return }
	if !node.delete_restricted {
		fs.delete_node(node)
		b.selected = none
	}
}
