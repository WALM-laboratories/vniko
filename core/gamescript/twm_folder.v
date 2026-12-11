// Source: src/TWM/Filesystem/TWMFolder.cs
module gamescript

pub struct TWMFolder {
pub mut:
	node     TWMFileNode
	contents []TWMFileNode
}

pub fn (f TWMFolder) path() string {
	return f.node.parent_path + f.node.name + '/'
}

pub fn new_twm_folder(name string) TWMFolder {
	icon := match name {
		'themes_foldername' { 'theme' }
		'wallpapers_foldername' { 'wallpapers_folder' }
		'help_foldername' { 'help' }
		else { 'folder' }
	}

	return TWMFolder{
		node: TWMFileNode{
			name:              name
			icon:              icon
			is_folder:         true
			delete_restricted: true
		}
	}
}
