module main

import os

struct PspProfile {
	dir string // Empty for the existing read-only HostFS and benchmark paths.
mut:
	files map[string]string
}

fn psp_store_verified(data []u8) ! {
	psp_storage_write(data)!
	if psp_storage_read()! != data { return error('AUTOLOAD: снимок отличается после записи') }
}

fn (p PspProfile) finish_pending(path string) ! {
	os.rm(path)!
	sync_profile_path(p.dir)!
}

// An unretired journal is the last confirmed generation, never a bag of backups.
fn (p PspProfile) recover_pending() ! {
	path := os.join_path(p.dir, 'pending.bin')
	psp_recover_profile_swap(path)!
	if psp_kind(path)! == 0 { return }
	previous := os.read_bytes(path)!
	decode_psp_profile(previous)!
	on_card := psp_storage_read() or {
		if u32(err.code()) != u32(0x80110306) { return err }
		[]u8{}
	}
	if on_card != previous { psp_store_verified(previous)! }
	p.finish_pending(path)!
}

fn (mut p PspProfile) publish(data []u8) ! {
	next := decode_psp_profile(data)!
	previous := encode_psp_profile(p.files)!
	path := os.join_path(p.dir, 'pending.bin')
	psp_recover_profile_swap(path)!
	if psp_kind(path)! == 0 {
		durable_profile_write(path, previous.bytestr())!
	} else if os.read_bytes(path)! != previous {
		return error('другой незавершённый снимок на Memory Stick')
	}
	psp_store_verified(data)!
	p.finish_pending(path)!
	p.files = next.clone()
}
