module gamescript

// IconGrid interaction, file drops and layout rendering remain separate.
// The host fills the initial occupied cells from the virtual filesystem.
pub struct TWMDesktopManager {
pub mut:
	grid_size   Vec2
	icons       map[string]Vec2
	wallpapers  map[string]WallpaperInfoSaveData
	wallpaper   WallpaperInfo
	remembered  ?WallpaperInfo
	in_solstice bool
}

pub fn (mut d TWMDesktopManager) load_wallpaper_metadata(data WallpaperMetadata) {
	d.wallpapers.clear()
	for w in data.wallpapers {
		if w.image_file !in d.wallpapers { d.wallpapers[w.image_file] = w }
	}
}

pub fn (mut d TWMDesktopManager) set_wallpaper(id string, size Vec2) bool {
	data := d.wallpapers[id] or { return false }
	d.wallpaper = WallpaperInfo{
		data:       data
		image_size: size
	}
	return true
}

pub fn (mut d TWMDesktopManager) override_wallpaper(w WallpaperInfo) {
	d.remembered = d.wallpaper
	d.wallpaper = w
}

pub fn (mut d TWMDesktopManager) restore_wallpaper() {
	if w := d.remembered {
		d.wallpaper = w
		d.remembered = none
	}
}

pub fn (d TWMDesktopManager) current_wallpaper() WallpaperInfo {
	return d.remembered or { d.wallpaper }
}

pub fn (d TWMDesktopManager) overridden() bool {
	return d.remembered != none
}

pub fn (d TWMDesktopManager) layout(mut data DesktopSaveData) {
	data.icon_positions = d.icons.clone()
	data.current_wallpaper = d.wallpaper.data.image_file
	data.in_solstice = d.in_solstice
}

pub fn (d TWMDesktopManager) valid_cell(cell Vec2) bool {
	return cell.x >= 0 && cell.y >= 0 && cell.x < d.grid_size.x && cell.y < d.grid_size.y
}

pub fn (mut d TWMDesktopManager) move_icon(name string, to Vec2) bool {
	if !d.valid_cell(to) || name !in d.icons { return false }
	from := d.icons[name]
	if from.equals(to) { return true }
	for other, cell in d.icons {
		if cell.equals(to) {
			d.icons[other] = from
			break
		}
	}
	d.icons[name] = to
	return true
}

pub fn (mut d TWMDesktopManager) apply_layout(data DesktopSaveData, sizes map[string]Vec2) ! {
	// C# dictionary order follows JSON insertion; V map order is not an API
	// guarantee. Valid saves have distinct target cells, so swaps converge.
	for name, pos in data.icon_positions {
		d.move_icon(name, pos)
	}
	id := if data.current_wallpaper in d.wallpapers {
		data.current_wallpaper
	} else {
		default_wallpapers[0]
	}
	size := sizes[id] or { return error('wallpaper dimensions not supplied: ${id}') }
	if !d.set_wallpaper(id, size) { return error('wallpaper metadata missing: ${id}') }
	d.in_solstice = data.in_solstice
}

pub fn (d TWMDesktopManager) is_full(fs TWMFilesystem) bool {
	return fs.item_count('/') >= d.grid_size.x * d.grid_size.y
}
