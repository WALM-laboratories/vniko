// Source: src/TWM/LaunchableWindowType.cs
module gamescript

@[json_as_number]
pub enum LaunchableWindowType {
	oneshot                  = 0
	photo                    = 1
	document                 = 2
	journal                  = 3
	customize                = 4
	jukebox                  = 5
	gallery                  = 6
	contacts                 = 7
	achievement              = 8
	author_profile           = 9
	niko_profile             = 10
	fromniko_wallpaper       = 11
	tutorial_delete_file     = 12
	tutorial_intro_file      = 13
	tutorial_move_file       = 14
	dummy_file_for_tutorials = 15
	debug_cheat_app          = 16
	wallpaper                = 17
	theme                    = 18
	timer                    = 19
	controls                 = 20
	shutdown                 = 21
}
