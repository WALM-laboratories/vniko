// Source: src/EngineSpecificCode/KeyGlyphMap.cs
module gamescript

import json
// Key names are engine-neutral strings. Caller supplies asset text.

pub struct KeyGlyphMap {
pub mut:
	keys_to_glyphes map[string]string @[json: 'KeysToGlyphes']
}

pub fn parse_key_glyph_map(data string) !KeyGlyphMap {
	return json.decode(KeyGlyphMap, data)
}
