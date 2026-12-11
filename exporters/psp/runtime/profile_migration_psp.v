module main

import os

const psp_invalid_legacy = 10001 // Irrecoverable *content* error; never an I/O error.

fn (mut p PspProfile) open_slot(slot string, start_new bool) ! {
	marker := os.join_path(p.dir, 'migration')
	psp_recover_profile_swap(marker)!
	stage := if psp_kind(marker)! == 0 { '' } else { os.read_file(marker)! }
	if stage !in ['', 'copying', 'archived', 'done'] {
		return error('повреждён журнал переноса')
	}
	p.recover_pending()!
	raw := psp_storage_read() or {
		if stage != 'archived' || u32(err.code()) != u32(0x80110306) { return err }
		[]u8{}
	}
	if raw.len != 0 {
		if files := decode_psp_profile(raw) {
			if stage != 'done' { durable_profile_write(marker, 'done')! }
			p.files = files.clone()
			return
		} else {
			if stage != 'archived' { return err }
		}
	}
	kind := psp_kind(slot)!
	if kind == 0 && stage in ['', 'done'] {
		p.files.clear()
		return
	}
	if stage == 'done' || (kind != 2 && stage != 'archived') {
		return error('неполная карточка: ${slot}')
	}
	archive := os.join_path(p.dir, 'legacy', os.file_name(slot))
	if stage != 'archived' {
		if stage == '' {
			if psp_kind(archive)! != 0 { return error('каталог архива уже занят: ${archive}') }
			mut known := false
			for name in psp_profile_names {
				if psp_kind(os.join_path(slot, name))! == 1 { known = true; break }
			}
			if !known { return error('нет узнаваемых файлов старого профиля: ${slot}') }
			durable_profile_write(marker, 'copying')!
		}
		psp_ensure_ms_directory(os.dir(archive))!
		psp_archive(slot, archive, stage == 'copying')!
		durable_profile_write(marker, 'archived')!
	}
	files := psp_import_archive(archive) or {
		if !start_new || err.code() != psp_invalid_legacy { return err }
		map[string]string{}
	}
	psp_store_verified(encode_psp_profile(files)!)!
	durable_profile_write(marker, 'done')!
	p.files = files.clone()
}
