module main

import os

// Index actual paths, retaining spelling and detecting ambiguous case folds.
// CacheAndManager.cs: GetTexture selects a localized asset before the base one.
struct TextureResolver {
mut:
	root  string
	paths map[string][]string
	ready bool
}

fn (mut r TextureResolver) initialize(root string) ! {
	if r.ready { return }
	r.root = os.abs_path(root)
	if !os.is_dir(r.root) { return error('texture content root not found: ${r.root}') }
	for path in os.walk_ext(r.root, '.xnb') {
		key := path[r.root.len + 1..].replace('\\', '/')
		folded := key.to_lower()
		mut list := r.paths[folded]
		list << key
		r.paths[folded] = list
	}
	r.ready = true
}

fn (r TextureResolver) resolve_candidate(candidate string) !string {
	matches := r.paths[candidate.to_lower()]
	if candidate in matches { return os.join_path(r.root, candidate) }
	if matches.len == 1 { return os.join_path(r.root, matches[0]) }
	if matches.len > 1 { return error('ambiguous texture path ${candidate}: ${matches}') }
	return ''
}

fn (r TextureResolver) resolve(name string, language string) !string {
	key := name.replace('\\', '/')
	parts := key.split('/')
	if key == '' || parts.any(it == '' || it == '.' || it == '..') || key.contains(':') {
		return error('invalid texture resource key: ${name}')
	}
	if language != '' {
		// The C# root-level convention intentionally concatenates the locale.
		localized := if parts.len > 1 {
			parts[..parts.len - 1].join('/') + '/' + language + '/' + parts.last()
		} else {
			language + key
		}
		path := r.resolve_candidate(localized + '.xnb')!
		if path != '' { return path }
	}
	path := r.resolve_candidate(key + '.xnb')!
	if path != '' { return path }
	return error('texture not found: key=${name}, locale=${language}, root=${r.root}, stage=resolve')
}
