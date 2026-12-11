module main

import core.gamescript
import os

// Native pixels are retained only for the currently displayed photo/journal.
// The normal resource resolver supplies the same localized image to the renderer.
struct StoryPictureView {
mut:
	asset      string
	scale      int = 1
	pixels     XnbTexture
	journal    ?gamescript.JournalWindow
	held       bool
	last_mouse gamescript.Vec2
}

fn (p StoryPictureView) hit(w gamescript.TWMWindow, point gamescript.Vec2) bool {
	local := (point - w.content_origin()).scale(2 / p.scale)
	if local.x < 0 || local.y < 0 || local.x >= p.pixels.w || local.y >= p.pixels.h { return false }
	if p.journal == none { return true }
	i := (local.y * p.pixels.w + local.x) * 4 + 3
	return i < p.pixels.pixels.len && p.pixels.pixels[i] > 128
}

// A solid page/header consumes the mouse; the transparent cutout does not.
fn (s GameSession) journal_blocks_game_pointer(point gamescript.Vec2) bool {
	for managed in s.windows.display_order() {
		if managed.id == s.oneshot_id { break }
		if managed.program != .journal || managed.window.minimized { continue }
		w := managed.window
		if (gamescript.Rect{w.position.x, w.position.y, w.content_size.x + 4, 24}).is_vec2_in_rect(point) {
			return true
		}
		if view := s.desktop_views[managed.id] {
			if picture := view.story_picture {
				if picture.held || picture.hit(w, point) { return true }
			}
		}
	}
	return false
}

fn (mut s GameSession) open_story_photo(node gamescript.TWMFileNode, mut host WmeBootHost) ! {
	name := node.argument[0] or { return error('missing photo resource') }
	scale := (node.argument[1] or { '1' }).int()
	asset := 'the_world_machine/photos/' + name
	image := load_xnb_file(host.assets.resolve_texture(asset)!)!
	photo := gamescript.new_photo_window(name, node.name, scale, gamescript.Vec2{image.w, image.h})!
	id := s.windows.add_window(.photo, asset, photo.window)!
	if id !in s.desktop_views {
		s.desktop_views[id] = TwmWindowView{
			story_picture: StoryPictureView{
				asset:  asset
				scale:  scale
				pixels: image
			}
		}
		s.taskbar.add_window(id)
	}
}

fn (mut s GameSession) open_story_journal(mut host WmeBootHost) ! {
	mut journal := gamescript.JournalWindow{}
	data := read_game_data[gamescript.CloverLocations](host.wd, 'twm/journal_clover_data.json')!
	for location in data.clover_locations {
		journal.clovers[location.id] = location
	}
	if s.has_save() {
		if raw := os.read_file(os.join_path(s.save_dir, gamescript.game_save_name)) {
			if saved := gamescript.decode_save_data(raw) {
				mut flags := gamescript.new_flag_manager(false)
				flags.set_raw_flag_data(saved.flag_data)
				if flags.is_flag_set(147, gamescript.FlagContext{}) { journal.set_picture('save') }
			}
		}
	}
	asset := journal.asset()
	image := load_xnb_file(host.assets.resolve_texture(asset)!)!
	id := s.windows.add_window(.journal, '', journal.window)!
	if id !in s.desktop_views {
		s.desktop_views[id] = TwmWindowView{
			story_picture: StoryPictureView{
				asset:   asset
				pixels:  image
				journal: journal
			}
		}
		s.taskbar.add_window(id)
	}
}

fn (mut s GameSession) set_open_journal_page(page string, mut host WmeBootHost) ! {
	for managed in s.windows.windows {
		if managed.program != .journal { continue
		 }
		if page == '' {
			s.windows.request_close(managed.id)
			return
		}
		mut view := s.desktop_views[managed.id] or { return }
		mut picture := view.story_picture or { return }
		mut journal := picture.journal or { return }
		journal.set_picture(page)
		asset := journal.asset()
		picture.pixels = load_xnb_file(host.assets.resolve_texture(asset)!)!
		picture.asset = asset
		picture.journal = journal
		view.story_picture = picture
		s.desktop_views[managed.id] = view
		return
	}
}

fn (mut s GameSession) tick_story_picture(id int, pointer gamescript.PointerInput) bool {
	i := s.windows.index(id)
	if i < 0 { return false }
	mut view := s.desktop_views[id] or { return false }
	mut p := view.story_picture or { return false }
	w := s.windows.windows[i].window
	hit := p.hit(w, pointer.position)
	if p.held && pointer.held && hit {
		s.windows.windows[i].window.position = w.position + pointer.position - p.last_mouse
		p.last_mouse = pointer.position
	} else {
		p.held = hit && pointer.clicked
		if p.held {
			p.last_mouse = pointer.position
			s.windows.bring_to_front(id)
		}
	}
	view.story_picture = p
	s.desktop_views[id] = view
	return hit
}

fn (mut s GameSession) align_story_journal() {
	id := s.windows.focused_id()
	i := s.windows.index(id)
	if i < 0 || s.windows.windows[i].program != .journal { return }
	ones := s.oneshot_window_index() or { return }
	mut view := s.desktop_views[id] or { return }
	mut p := view.story_picture or { return }
	mut j := p.journal or { return }
	j.window = s.windows.windows[i].window
	j.align_clover(s.windows.windows[ones].window.position, true,
		gamescript.is_clover_equipped(s.world.variables))
	s.windows.windows[i].window.position = j.window.position
	p.journal = j
	view.story_picture = p
	s.desktop_views[id] = view
}

fn (e Exporter) draw_story_picture(mut assets GameAssets, w gamescript.TWMWindow, picture StoryPictureView) ! {
	tex := assets.load(picture.asset)!
	pos := w.content_origin()
	mut offset := gamescript.Vec2{}
	if j := picture.journal {
		if clover := j.clovers[j.picture_id] { offset = clover.draw_offset }
	}
	divisor := f32(2 / picture.scale)
	C.SDL_SetTextureScaleMode(tex.texture, C.SDL_ScaleModeNearest)
	C.SDL_SetTextureBlendMode(tex.texture, C.SDL_BLENDMODE_BLEND)
	C.SDL_SetTextureAlphaMod(tex.texture, 255)
	C.SDL_SetTextureColorMod(tex.texture, 255, 255, 255)
	src := SdlRect{0, 0, tex.w, tex.h}
	dst :=
		SdlFloatRect{f32(pos.x) + f32(offset.x) / 2, f32(pos.y) + f32(offset.y) / 2, f32(tex.w) / divisor, f32(tex.h) / divisor}
	if C.SDL_RenderCopyF(e.renderer, tex.texture, voidptr(&src), voidptr(&dst)) != 0 {
		return error('could not draw story picture ${picture.asset}')
	}
}

fn (mut s GameSession) open_story_gift(node gamescript.TWMFileNode, mut host WmeBootHost) ! {
	kind := if node.program == .fromniko_wallpaper {
		gamescript.UnlockKind.wallpaper
	} else {
		gamescript.UnlockKind.profile
	}
	id := match node.program {
		.author_profile { 'author' }
		.niko_profile { 'niko' }
		.fromniko_wallpaper { 'from_niko' }
		else { return error('invalid story gift') }
	}

	s.world.filesystem.delete_node(node)
	host.play_sfx('pc_granted', 80, 150) or { eprintln('gift sound: ${err}') }
	s.tutorial.flash.start_flash(gamescript.GameColor{0, 255, 255, 63}, 20)
	s.unlocks.unlock(kind, id)
	for notice in s.unlocks.take_notices() {
		gamescript.apply_unlock_filesystem(notice, mut s.world.filesystem)!
		s.queue_twm_unlock_toast(notice, host.locale)
	}
	s.world.flag_context = s.unlocks.flag_context(s.world.flag_context)
	s.save_desktop(host.headless) or { eprintln('gift retained in memory: ${err}') }
}

fn (mut s GameSession) release_story_pictures() {
	for id, mut view in s.desktop_views {
		if mut p := view.story_picture {
			if p.held {
				p.held = false
				view.story_picture = p
				s.desktop_views[id] = view
			}
		}
	}
}
