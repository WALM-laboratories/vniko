// Source: src/EngineSpecificCode/ButtonGlyphMap.cs
module gamescript

import json

pub struct ButtonGlyphMap {
pub mut:
	buttons_to_glyphes map[string]string @[json: 'ButtonsToGlyphes']
}

pub fn button_glyph_path(steam_deck_layout bool) string {
	return if steam_deck_layout {
		'button_glyph_map_steamdeck.json'
	} else {
		'button_glyph_map_xbox.json'
	}
}

pub fn parse_button_glyph_map(data string) !ButtonGlyphMap {
	return json.decode(ButtonGlyphMap, data)
}
