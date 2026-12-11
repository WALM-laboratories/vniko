module main

import os

fn test_texture_resolver_case_and_localization() {
	root := os.join_path(os.temp_dir(), 'oneshot-resolver-${os.getpid()}')
	os.mkdir_all(os.join_path(root, 'npc'))!
	os.mkdir_all(os.join_path(root, 'pictures/ru'))!
	defer { os.rmdir_all(root) or {} }
	for p in ['npc/DOORS.xnb', 'pictures/clue.xnb', 'pictures/ru/clue.xnb', 'enlogo.xnb', 'logo.xnb',
		'npc/Dup.xnb', 'npc/DUP.xnb'] {
		os.write_file(os.join_path(root, p), '')!
	}
	mut r := TextureResolver{}
	r.initialize(root)!
	assert r.resolve('npc/doors', 'en')! == os.join_path(root, 'npc/DOORS.xnb')
	assert r.resolve('pictures/clue', 'ru')! == os.join_path(root, 'pictures/ru/clue.xnb')
	assert r.resolve('pictures/clue', 'ja')! == os.join_path(root, 'pictures/clue.xnb')
	assert r.resolve('logo', 'en')! == os.join_path(root, 'enlogo.xnb')
	assert r.resolve('npc/Dup', '')! == os.join_path(root, 'npc/Dup.xnb')
	mut rejected := false
	r.resolve('npc/dup', '') or {
		rejected = true
		''
	}
	assert rejected
	rejected = false
	r.resolve('map2', 'en') or {
		rejected = true
		assert err.msg().contains('stage=resolve')
		''
	}
	assert rejected
}
