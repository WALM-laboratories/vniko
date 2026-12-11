"""Route the copied exporter's profile entry points through the PSP session."""

from adapt_v_c import replace_once


def adapt_profile(directory):
    def edit(file, replacements):
        path = directory / file
        text = path.read_text()
        for old, new in replacements:
            text = replace_once(text, old, new)
        path.write_text(text)

    edit('main.v', [
        ("\theadless := os.getenv('HEADLESS') == '1'\n\tif !headless {",
         "\tprofile := psp_open_profile(save_dir) or { eprintln('profile: ${err}'); return }\n"
         "\theadless := os.getenv('HEADLESS') == '1'\n\tif !headless {"),
        ('read_startup_desktop(save_dir)', 'read_startup_desktop(profile, save_dir)'),
        ('\t\tread_only_profile: save_arg >= 0', '\t\tpsp_profile: profile\n\t\tread_only_profile: save_arg >= 0'),
    ])
    edit('twm_settings.v', [
        ('fn read_startup_desktop(dir string)', 'fn read_startup_desktop(profile PspProfile, dir string)'),
        ("read_profile_data(dir, 'desktop.dat', false)", "profile.component(dir, 'desktop.dat', false)"),
    ])
    edit('wme_boot.v', [
        ('read_startup_desktop(save_dir)', 'read_startup_desktop(session.psp_profile, save_dir)'),
        ("read_optional_game_file(os.join_path(save_dir, 'language.dat'))", "session.psp_profile.optional(save_dir, 'language.dat')"),
    ])
    edit('twm_controls.v', [
        ('fn (mut s GameSession) load_controls(dir string) {',
         'fn (mut s GameSession) load_controls(dir string) {\n'
         "\t// The PSP reserves R for the desktop pointer, with either saved mapping.\n"
         "\tdefer { s.controls_mapping.gamepad['mouse_button'] = 'right_trigger' }"),
        ("s.controls_mapping = gamescript.default_input_mapping()\n\ts.sync_control_runtime()",
         "s.controls_mapping = gamescript.default_input_mapping()\n"
         "\tif s.psp_profile.dir != '' {\n"
         "\t\ts.controls_mapping.gamepad['move_mouse'] = 'left_stick'\n"
         "\t\ts.controls_mapping.gamepad['move'] = 'right_stick'\n\t}\n\ts.sync_control_runtime()"),
        *[(f"read_optional_game_file(os.join_path(dir, '{name}'))", f"s.psp_profile.optional(dir, '{name}')")
          for name in ('input_mapping_v.json', 'input_mapping.dat')],
    ])
    edit('game_session.v', [
        ('\tread_only_profile bool\nmut:', '\tread_only_profile bool\nmut:\n\tpsp_profile PspProfile\n\tpsp_abandon bool'),
        *[(f"read_profile_data(save_dir, '{name}'", f"s.psp_profile.component(save_dir, '{name}'")
          for name in ('settings.conf', 'fs.dat', 'desktop.dat')],
        ('read_profile_data(s.save_dir, gamescript.permanent_save_name', 's.psp_profile.component(s.save_dir, gamescript.permanent_save_name'),
        ("os.is_file(os.join_path(save_dir, 'save.dat'))", 's.psp_checkpoint_exists()'),
        ("os.is_file(os.join_path(s.save_dir,\n\t\t'save.dat'))", 's.psp_checkpoint_exists()'),
    ])
    edit('twm_story_picture.v', [
        ('os.read_file(os.join_path(s.save_dir, gamescript.game_save_name))',
         's.psp_profile.optional(s.save_dir, gamescript.game_save_name)'),
    ])
    edit('game_effects.v', [
        ('read_game_save_recovery(s.save_dir, name)', 's.psp_game_recovery(name)'),
        ('\t\t\t\tpath := os.join_path(s.save_dir, gamescript.game_save_name)\n'
         '\t\t\t\tif os.exists(path) { os.rm(path)! }\n\t\t\t\ts.save_desktop(false)!',
         '\t\t\t\ts.psp_write_requests(s.desktop_requests(), true, true)!'),
    ])
    edit('game_save.v', [
        ('\twrite_game_file(s.save_dir, request)!\n\ts.master_save.notify_write()',
         '\tif request.file_name !in psp_profile_names {\n'
         '\t\twrite_game_file(s.save_dir, request)!\n\t\ts.master_save.notify_write()\n\t\treturn\n\t}\n'
         '\ts.psp_write_requests([request], false, false)!'),
        ('\ts.unlocks.populate_desktop(mut s.layout)',
         '\ts.psp_write_requests(s.desktop_requests(), false, false)!\n}\n\n'
         'fn (mut s GameSession) desktop_requests() []gamescript.SaveRequest {\n\ts.unlocks.populate_desktop(mut s.layout)'),
        ('\tfor request in filesystem.take_writes() {\n\t\ts.write_profile_file(request)!\n\t}', '\treturn filesystem.take_writes()'),
        ('\tfor request in s.saves.make_write_requests(s.world, data)! {\n\t\ts.write_profile_file(request)!\n\t}',
         '\tmut requests := s.saves.make_write_requests(s.world, data)!'),
        ('\ts.save_desktop(host.headless)!', '\trequests << s.desktop_requests()\n\ts.psp_write_requests(requests, false, true)!'),
    ])
