module gamescript

// ScriptParser.cs:260-280, 791-889, 1160-1177. Virtual filesystem only.
pub fn (mut fs TWMFilesystem) write_safe_document(code int, postgame bool) ! {
	fs.put(folder_mydocuments, 'doc', 'app_safe_document', .document, [if postgame {
		'document_postgame'
	} else {
		'document'
	}, code.str()], false, false)!
}

pub fn (mut fs TWMFilesystem) write_password_photos(scenario int) ! {
	if scenario !in [1, 2] { return error('invalid password scenario') }
	for i in 1 .. 5 {
		fs.put(folder_mydocuments, 'photo', 'oneshot_password_image_${i}_filename', .photo, [
			'scenario${scenario}/pw${i}',
		], false, false)!
	}
}

pub fn (mut fs TWMFilesystem) copy_journal() ! {
	fs.add_dir(folder_mygamesoneshot)
	fs.put(folder_mygamesoneshot, 'clover', 'app_journal', .journal, [], true, true)!
}

pub fn (mut fs TWMFilesystem) create_portal_boxes() {
	for folder in ['portal_1_foldername', 'portal_2_foldername', 'portal_3_foldername',
		'big_portal_foldername'] {
		fs.add_dir(folder_portals + folder + '/')
	}
}

pub fn (mut fs TWMFilesystem) clear_portal_boxes() {
	for i, files in [
		['prototype_npcsheet_filename', 'prototype_facepic_filename', 'key_b_filename'],
		['cedric_npcsheet_filename', 'cedric_facepic_filename', 'key_g_filename'],
		['rue_npcsheet_filename', 'rue_facepic_filename', 'key_r_filename'],
	] {
		for name in files {
			fs.delete('${folder_portals}portal_${i + 1}_foldername/${name}')
		}
	}
	for name in ['key_b_filename', 'key_g_filename', 'key_r_filename'] {
		fs.delete(folder_portals + 'big_portal_foldername/' + name)
	}
}

pub fn (mut fs TWMFilesystem) put_portal_key(box int) ! {
	if box < 1 || box > 3 { return error('invalid portal box') }
	i := box - 1
	path := '${folder_portals}portal_${box}_foldername/'
	fs.put(path, 'photo', ['prototype_npcsheet_filename', 'cedric_npcsheet_filename',
		'rue_npcsheet_filename'][i], .photo, [['blue_npc_prototype', '2'],
		['green_npc_cedric', '2'], ['red_rue', '2']][i], true, false)!
	fs.put(path, 'photo', ['prototype_facepic_filename', 'cedric_facepic_filename',
		'rue_facepic_filename'][i], .photo, [['proto1', '2'],
		['cedric', '2'], ['rue', '2']][i], true, false)!
	fs.put(path, 'doc', ['key_b_filename', 'key_g_filename', 'key_r_filename'][i], .document, [
		['keyB'],
		['keyG'],
		['keyR'],
	][i], true, false)!
}

pub fn (mut fs TWMFilesystem) create_final_gifts(context FlagContext) ! {
	if 'author' !in context.profiles && !fs.file_type_exists(.author_profile) {
		fs.put(folder_mygamesoneshot, 'contacts', 'author_prof_filename', .author_profile, [],
			true, false)!
	}
	if 'niko' !in context.profiles && !fs.file_type_exists(.niko_profile) {
		fs.put(folder_mydocuments, 'contacts', 'niko_prof_filename', .niko_profile, [], true, false)!
	}
	if 'from_niko' !in context.wallpapers && !fs.file_type_exists(.fromniko_wallpaper) {
		fs.put(folder_mydocuments, 'photo', 'fromniko_wallpaper_filename', .fromniko_wallpaper, [],
			true, false)!
	}
}

// ScriptParser.cs:1066-1143. Search left, right, up, down in that order,
// increasing distance, clamping each candidate exactly like the original.
pub fn tower5_correct_tile(tile Vec2) ?Vec2 {
	x := clamp_int(tile.x - 5, 0, 10)
	y := clamp_int(tile.y - 2, 0, 11)
	for d in 0 .. 20 {
		for p in [Vec2{clamp_int(x - d, 0, 10), y}, Vec2{clamp_int(x + d, 0, 10), y},
			Vec2{x, clamp_int(y - d, 0, 11)}, Vec2{x, clamp_int(y + d, 0, 11)}] {
			if tower_puzzle_solution_5[p.y * 11 + p.x] != 0 { return p + Vec2{5, 2} }
		}
	}
	return none
}
