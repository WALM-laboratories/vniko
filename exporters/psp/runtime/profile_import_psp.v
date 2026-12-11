module main

import core.gamescript
import os

fn psp_valid_component(name string, raw string) ! {
	match name {
		'language.dat' {
			if raw.len == 0 || raw.len > 32 || !raw.bytes().all((it >= `a` && it <= `z`)
				|| (it >= `A` && it <= `Z`) || it == `-` || it == `_`) { return error('код языка') }
		}
		'input_mapping_v.json' {
			mapping := gamescript.decode_portable_input_mapping(raw)!
			if !mapping.control_keys_valid() { return error('недопустимые привязки') }
		}
		'input_mapping.dat' { gamescript.decode_legacy_input_mapping(raw)! }
		else { validate_profile_data(name, raw)! }
	}
}

fn psp_import_archive(dir string) !map[string]string {
	mut files := map[string]string{}
	mut invalid_mapping := ''
	for name in psp_profile_names {
		primary := os.join_path(dir, name)
		if name == gamescript.game_save_name && psp_kind(primary)! == 0 { continue }
		mut invalid := false
		for version in 0 .. 3 {
			path := if version == 0 { primary } else { os.join_path(dir, gamescript.backup_filename(name, version)) }
			if psp_kind(path)! == 0 { continue }
			raw := os.read_file(path)!
			psp_valid_component(name, raw) or { invalid = true; continue }
			files[name] = raw
			break
		}
		if invalid && name !in files {
			// Either encoding, including its backups, can recover the controls.
			if name in ['input_mapping.dat', 'input_mapping_v.json'] {
				invalid_mapping = name
				continue
			}
			return error_with_code('Нет исправной копии ${name}', psp_invalid_legacy)
		}
	}
	if invalid_mapping != '' && 'input_mapping.dat' !in files && 'input_mapping_v.json' !in files {
		return error_with_code('Нет исправной копии ${invalid_mapping}', psp_invalid_legacy)
	}
	if 'input_mapping_v.json' !in files && 'input_mapping.dat' in files {
		mapping := gamescript.decode_legacy_input_mapping(files['input_mapping.dat'])!
		files['input_mapping_v.json'] = mapping.portable_save_request()!.data
	}
	return files
}
