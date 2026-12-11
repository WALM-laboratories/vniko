module gamescript

pub struct GeorgeSelectMenu {
pub mut:
	state   MenuState
	opacity int
	index   int = 1
}

pub fn (mut g GeorgeSelectMenu) open(vars VariableManager) string {
	g.index = clamp_int(vars.get_variable(47), 1, 6)
	g.state = .opening
	g.opacity = 0
	return 'menu_decision'
}

pub fn (mut g GeorgeSelectMenu) close(mut vars VariableManager) {
	vars.set_variable(47, g.index)
	g.state = .closing
	g.opacity = 255
}

pub fn (mut g GeorgeSelectMenu) tick(i MainMenuInput, mut vars VariableManager) []string {
	mut sounds := []string{}
	match g.state {
		.opening {
			g.opacity += 48
			if g.opacity >= 255 {
				g.opacity = 255
				g.state = .open
			}
		}
		.closing {
			g.opacity -= 48
			if g.opacity <= 0 {
				g.opacity = 0
				g.state = .closed
			}
		}
		.open {
			if i.in_script { return sounds }
			old := g.index
			if i.left {
				g.index = clamp_int(old - 1, 1, 6)
			} else if i.right {
				g.index = clamp_int(old + 1, 1, 6)
			}
			if g.index != old { sounds << 'menu_cursor' }
			if i.confirm {
				sounds << 'menu_decision'
				g.close(mut vars)
			}
		}
		else {}
	}

	return sounds
}
