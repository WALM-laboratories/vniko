module gamescript

// All persistence operations are descriptions for the host. The host executes
// them serially and acknowledges success/failure; no filesystem access here.
pub enum SaveFileAction {
	write
	remove
	move
}
pub struct SaveFileOperation {
pub:
	action      SaveFileAction
	path        string
	destination string
	data        string
}

pub fn corrupt_filename(name string) string {
	parts := name.split('.')
	return if parts.len == 2 { parts[0] + '_corrupt.dat' } else { name + '_corrupt.dat' }
}

pub fn backup_filename(name string, slot int) string {
	parts := name.split('.')
	return 'backups/' + if parts.len == 2 {
		'${parts[0]}_backup_${slot}.${parts[1]}'
	} else {
		'${name}${slot}'
	}
}

pub fn save_write_plan(r SaveRequest, timed_demo bool, existing []string) []SaveFileOperation {
	mut ops := [SaveFileOperation{ action: .write, path: r.file_name, data: r.data }]
	if timed_demo || !r.backups_enabled { return ops }
	first := backup_filename(r.file_name, 1)
	second := backup_filename(r.file_name, 2)
	if second in existing { ops << SaveFileOperation{
			action: .remove
			path:   second
		} }
	if first in existing { ops << SaveFileOperation{
			action:      .move
			path:        first
			destination: second
		} }
	ops << SaveFileOperation{
		action: .write
		path:   first
		data:   r.data
	}
	return ops
}

pub struct SaveRecoveryPlan {
pub:
	source      string
	data        string
	operations  []SaveFileOperation
	use_default bool
}

// `valid` is the host's ordered decode+verify result for supplied files.
// Missing primary returns defaults, as in C#; corrupt primary tries backups 1,2.
pub fn save_recovery_plan(name string, files map[string]string, valid map[string]bool) SaveRecoveryPlan {
	if name !in files { return SaveRecoveryPlan{
			use_default: true
		} }
	if valid[name] { return SaveRecoveryPlan{
			source: name
			data:   files[name]
		} }
	corrupt := corrupt_filename(name)
	mut ops := []SaveFileOperation{}
	if corrupt in files { ops << SaveFileOperation{
			action: .remove
			path:   corrupt
		} }
	ops << SaveFileOperation{
		action:      .move
		path:        name
		destination: corrupt
	}
	for slot in 1 .. 3 {
		path := backup_filename(name, slot)
		if path in files && valid[path] {
			ops << SaveFileOperation{
				action:      .move
				path:        path
				destination: name
			}
			return SaveRecoveryPlan{
				source:     path
				data:       files[path]
				operations: ops
			}
		}
	}
	return SaveRecoveryPlan{
		use_default: true
		operations:  ops
	}
}

pub struct MasterSaveManager {
pub mut:
	bulb      SpinningBulbIcon
	fade_time int
	alpha     u8
	pending   []SaveRequest
	in_flight ?SaveRequest
}

// Synchronous hosts do not need to enqueue a second copy of a written file.
pub fn (mut m MasterSaveManager) notify_write() {
	m.fade_time = 90
}

pub fn (mut m MasterSaveManager) enqueue(r SaveRequest) {
	m.pending << r
	m.notify_write()
}

pub fn (m MasterSaveManager) is_writing() bool {
	return m.in_flight != none || m.pending.len > 0
}

pub fn (mut m MasterSaveManager) begin_next() ?SaveRequest {
	if m.in_flight != none || m.pending.len == 0 { return none }
	r := m.pending[0]
	m.pending.delete(0)
	m.in_flight = r
	return r
}

pub fn (mut m MasterSaveManager) acknowledge(success bool) {
	r := m.in_flight or { return }
	if !success { m.pending.prepend(r) }
	m.in_flight = none
}

pub fn (mut m MasterSaveManager) tick() {
	m.bulb.tick()
	if m.is_writing() {
		m.fade_time = 90
	} else {
		m.fade_time = clamp_int(m.fade_time - 1, 0, 90)
	}
	m.alpha = u8(clamp_int(m.fade_time, 0, 60) * 255 / 60)
}

pub fn (m MasterSaveManager) bulb_position(draw_size Vec2) Vec2 {
	return draw_size.div(2) - Vec2{68, 68}
}

// Validate only the serialized game state here; the host still checks that
// assets and the map can be loaded before it repairs the primary file.
pub fn game_save_recovery_plan(name string, files map[string]string) SaveRecoveryPlan {
	mut valid := map[string]bool{}
	for path, raw in files {
		data := decode_save_data(raw) or { continue }
		validate_game_save(data) or { continue }
		valid[path] = true
	}
	return save_recovery_plan(name, files, valid)
}
