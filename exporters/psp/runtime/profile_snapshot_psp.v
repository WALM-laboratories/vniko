module main

import encoding.binary
import hash.crc32

// Stable order on disk; a missing entry and a present zero-length entry differ.
const psp_profile_names = ['desktop.dat', 'fs.dat', 'input_mapping.dat', 'input_mapping_v.json',
	'language.dat', 'p-settings.dat', 'save.dat', 'settings.conf']

fn encode_psp_profile(files map[string]string) ![]u8 {
	mut length := i64(12)
	for name, data in files {
		if name !in psp_profile_names { return error('unknown profile component: ${name}') }
		length += 6 + name.len + i64(data.len)
	}
	if length > max_i32 { return error('profile exceeds addressable memory') }
	mut out := []u8{cap: int(length)}
	out << 'OSPF'.bytes()
	out << binary.little_endian_get_u16(1)
	out << binary.little_endian_get_u16(u16(files.len))
	for name in psp_profile_names {
		data := files[name] or { continue }
		out << binary.little_endian_get_u16(u16(name.len))
		out << binary.little_endian_get_u32(u32(data.len))
		out << name.bytes()
		out << data.bytes()
	}
	out << binary.little_endian_get_u32(crc32.sum(out))
	return out
}

fn decode_psp_profile(data []u8) !map[string]string {
	if data.len < 12 || data[..4].bytestr() != 'OSPF' || binary.little_endian_u16_at(data, 4) != 1 {
		return error('invalid profile header or version')
	}
	end := data.len - 4
	if crc32.sum(data[..end]) != binary.little_endian_u32_at(data, end) {
		return error('profile checksum mismatch')
	}
	count := int(binary.little_endian_u16_at(data, 6))
	if count > psp_profile_names.len { return error('too many profile components') }
	mut files := map[string]string{}
	mut pos := 8
	for _ in 0 .. count {
		if end - pos < 6 { return error('short profile entry') }
		name_len := int(binary.little_endian_u16_at(data, pos))
		size := binary.little_endian_u32_at(data, pos + 2)
		pos += 6
		if name_len > end - pos { return error('short component name') }
		name := data[pos..pos + name_len].bytestr()
		pos += name_len
		if name !in psp_profile_names || name in files { return error('invalid profile component: ${name}') }
		if size > u32(end - pos) { return error('short component: ${name}') }
		files[name] = data[pos..pos + int(size)].bytestr()
		pos += int(size)
	}
	if pos != end { return error('unexpected profile trailer') }
	return files
}
