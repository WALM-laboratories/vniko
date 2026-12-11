// Source: src/TWM/TutorialStep.cs
module gamescript

pub enum TutorialStep {
	begin                    = 0
	wait_for_hintbox_fadeout = 1
	preamble                 = 2
	move_cursor              = 3
	drag_file                = 4
	launch_application       = 5
	move_window              = 6
	minimize_window          = 7
	unminimize_window        = 8
	close_window             = 9
	wrap_up                  = 10
	oneshot_appears          = 11
	complete                 = 12
	delete_click_file        = 13
	delete_click_delete      = 14
	delete_confirm_deletion  = 15
	delete_congratulations   = 16
	movefile_drag_file       = 17
	movefile_drop_file       = 18
	movefile_congratulations = 19
	wait                     = 20
}
