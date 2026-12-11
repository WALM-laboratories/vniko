// Source: src/FlagManager.cs
module gamescript

pub const flag_always_true = 25
pub const flag_on_roomba = 79
pub const flag_lock_camera_to_map = 98
pub const flag_lock_camera = 100
pub const made_final_choice = 147
pub const beat_solstice_flag = 160
pub const flag_colorblind_mode = 252
pub const glitches_appeared_on_silver_in_mines = 353
pub const flag_encounter_over = 317
pub const no_dangen_credits = 390
pub const flag_timed_demo = 395
pub const flag_demo_mode = 396
pub const flag_collectible_wp_lamp = 401
pub const flag_collectible_wp_factory = 402
pub const flag_collectible_wp_navigate = 403
pub const flag_collectible_wp_courtyard = 404
pub const flag_collectible_wp_ruins = 405
pub const flag_collectible_wp_catwalks = 406
pub const flag_collectible_wp_lamplighter = 407
pub const flag_collectible_wp_secret = 408
pub const flag_collectible_wp_library = 409
pub const flag_collectible_wp_cafe = 410
pub const flag_collectible_wp_plant = 411
pub const flag_collectible_wp_tower = 412
pub const flag_collectible_wp_minecart = 413
pub const flag_collectible_wp_siblings = 415
pub const flag_collectible_wp_world_machine = 416
pub const flag_collectible_prof_prophetbot = 426
pub const flag_collectible_prof_silver = 427
pub const flag_collectible_prof_rowbot = 428
pub const flag_collectible_prof_shepherd = 429
pub const flag_collectible_prof_magpie = 430
pub const flag_collectible_prof_calamus = 431
pub const flag_collectible_prof_alula = 432
pub const flag_collectible_prof_maize = 433
pub const flag_collectible_prof_ling = 434
pub const flag_collectible_prof_watcher = 435
pub const flag_collectible_prof_mason = 436
pub const flag_collectible_prof_lamplighter = 437
pub const flag_collectible_prof_kelvin = 438
pub const flag_collectible_prof_kip = 439
pub const flag_collectible_prof_george1 = 440
pub const flag_collectible_prof_george2 = 441
pub const flag_collectible_prof_george3 = 442
pub const flag_collectible_prof_george4 = 443
pub const flag_collectible_prof_george5 = 444
pub const flag_collectible_prof_george6 = 445
pub const flag_collectible_prof_prototype = 446
pub const flag_collectible_prof_cedric = 447
pub const flag_collectible_prof_rue = 448
pub const flag_collectible_prof_world_machine = 449
pub const flag_collectible_prof_author = 450
pub const flag_collectible_prof_niko = 451
pub const flag_collectible_theme_blue = 461
pub const flag_collectible_theme_teal = 462
pub const flag_collectible_theme_green = 463
pub const flag_collectible_theme_yellow = 464
pub const flag_collectible_theme_red = 465
pub const flag_collectible_theme_pink = 466
pub const flag_collectible_theme_orange = 467
pub const flag_collectible_theme_white = 468
pub const flag_collectible_theme_rainbow = 469

pub struct FlagContext {
pub mut:
	timed_demo      bool
	demo_mode       bool
	colorblind_mode bool
	wallpapers      []string
	profiles        []string
	themes          []string
}

pub struct FlagManager {
pub mut:
	total_flags int = 500
mut:
	data []u64
}

pub fn new_flag_manager(perma bool) FlagManager {
	n := if perma { 25 } else { 500 }
	return FlagManager{
		total_flags: n
		data:        []u64{len: n / 64 + 1}
	}
}

pub fn (mut m FlagManager) set_flag(index int) bool {
	if index < 0 || index / 64 >= m.data.len { return false }
	m.data[index / 64] |= u64(1) << (index % 64)
	return true
}

pub fn (mut m FlagManager) unset_flag(index int) bool {
	if index < 0 || index / 64 >= m.data.len { return false }
	m.data[index / 64] &= ~(u64(1) << (index % 64))
	return true
}

pub fn (m FlagManager) is_flag_set(index int, context FlagContext) bool {
	match index {
		25, 390 {
			return true
		}
		395 {
			return context.timed_demo
		}
		396 {
			return context.demo_mode
		}
		252 {
			return context.colorblind_mode
		}
		401 {
			return 'lamp' in context.wallpapers
		}
		402 {
			return 'factory' in context.wallpapers
		}
		403 {
			return 'navigate' in context.wallpapers
		}
		404 {
			return 'courtyard' in context.wallpapers
		}
		405 {
			return 'ruins' in context.wallpapers
		}
		406 {
			return 'catwalks' in context.wallpapers
		}
		407 {
			return 'lamplighter' in context.wallpapers
		}
		408 {
			return 'secret' in context.wallpapers
		}
		409 {
			return 'library' in context.wallpapers
		}
		410 {
			return 'cafe' in context.wallpapers
		}
		411 {
			return 'plant' in context.wallpapers
		}
		412 {
			return 'tower' in context.wallpapers
		}
		413 {
			return 'minecart' in context.wallpapers
		}
		415 {
			return 'siblings' in context.wallpapers
		}
		416 {
			return 'world_machine' in context.wallpapers
		}
		426 {
			return 'prophetbot' in context.profiles
		}
		427 {
			return 'silver' in context.profiles
		}
		428 {
			return 'rowbot' in context.profiles
		}
		429 {
			return 'shepherd' in context.profiles
		}
		430 {
			return 'magpie' in context.profiles
		}
		431 {
			return 'calamus' in context.profiles
		}
		432 {
			return 'alula' in context.profiles
		}
		433 {
			return 'maize' in context.profiles
		}
		434 {
			return 'ling' in context.profiles
		}
		435 {
			return 'watcher' in context.profiles
		}
		436 {
			return 'mason' in context.profiles
		}
		437 {
			return 'lamplighter' in context.profiles
		}
		438 {
			return 'kelvin' in context.profiles
		}
		439 {
			return 'kip' in context.profiles
		}
		440 {
			return 'george1' in context.profiles
		}
		441 {
			return 'george2' in context.profiles
		}
		442 {
			return 'george3' in context.profiles
		}
		443 {
			return 'george4' in context.profiles
		}
		444 {
			return 'george5' in context.profiles
		}
		445 {
			return 'george6' in context.profiles
		}
		446 {
			return 'prototype' in context.profiles
		}
		447 {
			return 'cedric' in context.profiles
		}
		448 {
			return 'rue' in context.profiles
		}
		449 {
			return 'world_machine' in context.profiles
		}
		450 {
			return 'author' in context.profiles
		}
		451 {
			return 'niko' in context.profiles
		}
		461 {
			return 'blue' in context.themes
		}
		462 {
			return 'teal' in context.themes
		}
		463 {
			return 'green' in context.themes
		}
		464 {
			return 'yellow' in context.themes
		}
		465 {
			return 'red' in context.themes
		}
		466 {
			return 'pink' in context.themes
		}
		467 {
			return 'orange' in context.themes
		}
		468 {
			return 'white' in context.themes
		}
		469 {
			return 'rainbow' in context.themes
		}
		else {
			if index < 0 || index / 64 >= m.data.len { return false }
			return (m.data[index / 64] & (u64(1) << (index % 64))) != 0
		}
	}
}

pub fn (m FlagManager) get_raw_flag_data() []u64 {
	return m.data.clone()
}

pub fn (mut m FlagManager) set_raw_flag_data(data []u64) {
	m.data = data.clone()
}

pub fn (m FlagManager) is_soltice_glitch_time(context FlagContext) bool {
	return m.is_flag_set(353, context) && !m.is_flag_set(317, context)
}
