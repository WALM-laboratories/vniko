module gamescript

import x.json2

pub struct LocaleFile {
pub:
	category   string
	path       string
	parse_keys bool = true
}

pub struct LanguageManager {
pub mut:
	languages            []LanguageMetaData
	current              LanguageMetaData
	catalogs             map[string]map[string]string
	map_strings          map[string]string
	previous_map_strings map[string]string
	was_setting_present  bool = true
}

pub fn (mut l LanguageManager) load_metadata(data LanguageMetaDatas) {
	l.languages = data.languages.clone()
}

pub fn (l LanguageManager) has_language(code string) bool {
	return l.languages.any(it.lang_code == code)
}

pub fn default_language_code(platform_code string, culture string) string {
	if platform_code != '' { return platform_code }
	parts := culture.to_lower().split('-')
	return match parts[0] {
		'es', 'fr', 'it', 'ja', 'ko', 'ru' {
			parts[0]
		}
		'pt' {
			'pt_br'
		}
		'zh' {
			if parts.len == 2 && parts[1] in ['tw', 'cht'] {
				'zh_cht'
			} else {
				'zh_cn'
			}
		}
		else {
			'en'
		}
	}
}

pub fn (mut l LanguageManager) initialize(saved string, platform_code string, culture string) ! {
	code := saved.trim_space()
	l.was_setting_present = l.has_language(code)
	mut chosen := if l.was_setting_present {
		code
	} else {
		default_language_code(platform_code, culture)
	}
	if !l.has_language(chosen) {
		if l.has_language('en') {
			chosen = 'en'
		} else if l.languages.len > 0 {
			chosen = l.languages[0].lang_code
		} else {
			return error('no languages')
		}
	}
	l.set_language(chosen)!
}

pub fn (mut l LanguageManager) set_language(code string) ! {
	for lang in l.languages {
		if lang.lang_code == code {
			l.current = lang
			l.catalogs.clear()
			l.map_strings.clear()
			l.previous_map_strings.clear()
			return
		}
	}
	return error('unknown language: ${code}')
}

pub fn (l LanguageManager) save_request() SaveRequest {
	return SaveRequest{
		file_name: 'language.dat'
		data:      l.current.lang_code
	}
}

pub fn (l LanguageManager) files() []LocaleFile {
	p := 'loc/${l.current.lang_code}/'
	return [
		LocaleFile{
			category:   'common'
			path:       p + 'common_event_strs.po'
			parse_keys: false
		},
		LocaleFile{
			category: 'item'
			path:     p + 'item_strs.po'
		},
		LocaleFile{
			category: 'map_name'
			path:     p + 'map_name_strs.po'
		},
		LocaleFile{
			category: 'zone'
			path:     p + 'map_zone_name_strs.po'
		},
		LocaleFile{
			category: 'cg'
			path:     p + 'twm/cg_name_strs.po'
		},
		LocaleFile{
			category: 'contact'
			path:     p + 'twm/contacts_strs.po'
		},
		LocaleFile{
			category: 'theme'
			path:     p + 'twm/themes_strs.po'
		},
		LocaleFile{
			category: 'wallpaper'
			path:     p + 'twm/wallpaper_strs.po'
		},
		LocaleFile{
			category: 'music'
			path:     p + 'music/music_strs.po'
		},
		LocaleFile{
			category: 'achievement'
			path:     p + 'twm/achievements_strs.po'
		},
		LocaleFile{
			category: 'twm'
			path:     p + 'twm/twm_strs.po'
		},
	]
}

pub fn (l LanguageManager) map_file(id int) LocaleFile {
	return LocaleFile{
		category:   'map'
		path:       'loc/${l.current.lang_code}/maps/eventstrs_map${id}.po'
		parse_keys: false
	}
}

pub fn (mut l LanguageManager) load_catalog(file LocaleFile, contents string) ! {
	parsed := parse_po(contents, file.parse_keys)!
	if file.category == 'map' {
		l.previous_map_strings = l.map_strings.clone()
		l.map_strings = parsed.clone()
	} else {
		l.catalogs[file.category] = parsed.clone()
	}
}

pub fn (l LanguageManager) get(category string, key string, fallback string) string {
	if category !in l.catalogs { return fallback }
	return l.catalogs[category][key] or { fallback }
}

pub fn (l LanguageManager) map_text(page int, original string) string {
	if page < 0 { return l.get('common', original, original) }
	s := l.map_strings[original] or { original }
	if s == original { return l.previous_map_strings[original] or { original } }
	return s
}

pub fn (l LanguageManager) item_text(id int, kind string, original string) string {
	return l.get('item', '${id}:${kind}', original)
}

pub fn (l LanguageManager) twm_text(id string) string {
	return l.get('twm', id, id)
}

pub fn (l LanguageManager) options() []ChooserItem {
	return l.languages.map(ChooserItem{ key: it.lang_code, name: it.display_name })
}

// Match ScriptParser.HandleEdText: normalize the source before catalog lookup.
pub fn (l LanguageManager) ed_text_message(page int, script string, player_name string) !string {
	raw := json2.decode[string](script.all_after_first('(').all_before_last(')'))!
	text := raw.replace('\n', ' ').split(' ').filter(it != '').join(' ')
	return l.map_text(page, text).replace('\\p', player_name)
}
