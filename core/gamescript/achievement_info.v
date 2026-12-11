// Source: src/TWM/AchievementInfo.cs
module gamescript

pub struct AchievementInfo {
pub mut:
	id               string
	title            string
	description      string
	shown_by_default bool = true @[json: 'shownByDefault']
}
