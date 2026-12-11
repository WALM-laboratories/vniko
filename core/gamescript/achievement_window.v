module gamescript

pub struct AchievementRow {
pub:
	id          string
	title       string
	description string
	icon        string
	unlocked    bool
	y           int
}

pub struct AchievementWindow {
pub mut:
	window   TWMWindow
	metadata []AchievementInfo
	unlocked []string
	scroll   int
}

pub fn new_achievement_window(metadata []AchievementInfo, unlocked []string) AchievementWindow {
	return AchievementWindow{
		metadata: metadata.clone()
		unlocked: unlocked.clone()
		window:   TWMWindow{
			icon:         'achievements'
			title:        'achievements_app_name'
			content_size: Vec2{if metadata.len > 4 { 316 } else { 300 }, 224}
			buttons:      [TWMWindowButtonType.close, .minimize]
		}
	}
}

pub fn (mut a AchievementWindow) add_unlock(id string) {
	if id !in a.unlocked { a.unlocked << id }
}

pub fn (mut a AchievementWindow) set_scroll(value int) {
	a.scroll = clamp_int(value, 0, if a.metadata.len > 4 { a.metadata.len - 4 } else { 0 })
}

pub fn (a AchievementWindow) visible_rows() []AchievementRow {
	mut rows := []AchievementRow{}
	for i := a.scroll; i < a.metadata.len && i < a.scroll + 4; i++ {
		m := a.metadata[i]
		unlocked := m.id in a.unlocked
		rows << AchievementRow{
			id:          m.id
			title:       m.title
			description: if unlocked { m.description } else { '' }
			icon:        if unlocked {
				'the_world_machine/achievements/' + m.id.to_lower()
			} else {
				'the_world_machine/achievements/unknown'
			}
			unlocked:    unlocked
			y:           (i - a.scroll) * 58
		}
	}
	return rows
}
