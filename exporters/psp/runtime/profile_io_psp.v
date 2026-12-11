module main

#include "psp_savedata.h"
#include "profile_archive.h"

fn C.psp_slot_active() int
fn C.psp_slot_directory() &char
fn C.psp_slot_capacity() int
fn C.psp_slot_load(dst voidptr, capacity u32, used &u32) int
fn C.psp_slot_save(src voidptr, size u32) int
fn C.psp_slot_question(message &char, default_no int, in_game int) int
fn C.psp_profile_kind(path &char) int
fn C.psp_archive_tree(src &char, dst &char, resume int) int

fn psp_io_error(operation string, rc int) IError {
	return error_with_code('${operation}: 0x${u32(rc):08x}', rc)
}

fn psp_kind(path string) !int {
	rc := C.psp_profile_kind(&char(path.str))
	if rc < 0 { return psp_io_error(path, rc) }
	return rc
}

fn psp_archive(src string, dst string, resume bool) ! {
	rc := C.psp_archive_tree(&char(src.str), &char(dst.str), int(resume))
	if rc < 0 { return psp_io_error('архив ${dst}', rc) }
}

fn psp_storage_read() ![]u8 {
	capacity := C.psp_slot_capacity()
	if capacity < 0 { return psp_io_error('размер DATA.BIN', capacity) }
	buf := C.GC_malloc_atomic(usize(capacity))
	if buf == 0 { return error('недостаточно памяти для DATA.BIN') }
	mut used := u32(0)
	rc := C.psp_slot_load(buf, u32(capacity), &used)
	if rc == 1 { return []u8{} }
	if rc != 0 { return psp_io_error('AUTOLOAD', rc) }
	return unsafe { buf.vbytes(int(used)) }
}

fn psp_storage_write(data []u8) ! {
	rc := C.psp_slot_save(data.data, u32(data.len))
	if rc != 0 { return psp_io_error('AUTOSAVE', rc) }
}

fn psp_question(message string, default_no bool, in_game bool) int {
	return C.psp_slot_question(&char(message.str), int(default_no), int(in_game))
}

fn psp_open_profile(dir string) !PspProfile {
	if C.psp_slot_active() == 0 { return PspProfile{} }
	mut profile := PspProfile{dir: dir}
	slot := unsafe { cstring_to_vstring(C.psp_slot_directory()) }
	mut start_new := false
	for {
		profile.open_slot(slot, start_new) or {
			eprintln('profile: ${err}')
			start_new = false
			retry := psp_question('${err}\nПовторить чтение или перенос?', false, false)
			if retry == 1 { continue }
			if retry == 0 && err.code() == psp_invalid_legacy {
				start_new = psp_question('Начать заново? Старая карточка останется в архиве. Нет — выйти из игры.', true, false) == 1
				if start_new { continue }
			}
			return err
		}
		println('profile: slot=${slot} components=${profile.files.len} checkpoint=${'save.dat' in profile.files}')
		return profile
	}
	return error('операция прервана')
}
