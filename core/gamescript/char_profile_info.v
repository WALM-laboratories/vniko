// Source: src/TWM/CharProfileInfo.cs
module gamescript

pub struct CharProfileInfo {
pub mut:
	unlock_id        string @[json: 'unlockId']
	title            string
	subtitle         string
	bg_image         string @[json: 'bgImage']
	walksprite_id    string @[json: 'walkspriteId']
	facepics         []string
	info_text        string @[json: 'infoText']
	single_sprite    bool   @[json: 'singleSprite']
	walk_animation   bool   = true   @[json: 'walkAnimation']
	ux_color_theme   string = 'white' @[json: 'uxColorTheme']
	text_drop_shadow bool   = true   @[json: 'textDropShadow']
}
