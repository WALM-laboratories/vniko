module main

import core
import core.gamescript
import math

// Keep different exact color variants of the same atlas alive simultaneously.
// Bound the additional GPU cache; the decoded source is shared between variants.
const shaded_cache_budget = i64(64 * 1024 * 1024)
const shaded_cache_entries = 256

struct ShadedTexture {
	texture GameTexture
	tone    gamescript.GameTone
	hue     int
	gamma   int
mut:
	last_used u64
	frame_used u64
	transient bool
}

// Called after SDL_RenderPresent, never while a caller holds a texture for drawing.
fn (mut assets GameAssets) trim_shaded() {
	// All queued draws from the previous frame have been presented.
	assets.shade_frame++
	for assets.shaded_count > 0 && (assets.shaded_bytes > shaded_cache_budget
		|| assets.shaded_count > shaded_cache_entries) {
		mut oldest_path := ''
		mut oldest_index := -1
		mut oldest := assets.shaded_serial + 1
		for path, variants in assets.shaded {
			for i, variant in variants {
				if variant.last_used < oldest {
					oldest = variant.last_used
					oldest_path = path
					oldest_index = i
				}
			}
		}
		if oldest_index < 0 { break }
		mut variants := assets.shaded[oldest_path] or { break }
		victim := variants[oldest_index].texture
		if victim.texture != 0 { C.SDL_DestroyTexture(victim.texture) }
		assets.shaded_bytes -= i64(victim.w) * victim.h * 4
		assets.shaded_count--
		variants.delete(oldest_index)
		if variants.len == 0 {
			assets.shaded.delete(oldest_path)
			assets.shade_sources.delete(oldest_path)
		} else {
			assets.shaded[oldest_path] = variants
		}
	}
}

fn (mut assets GameAssets) load_shaded(name string, tone gamescript.GameTone, hue int) !GameTexture {
	normalized := hue % 360
	if tone.equals(gamescript.tone_zero) && normalized == 0 && assets.gamma == 100 {
		return assets.load_plain(name)
	}
	resolved := assets.resolve_texture(name)!
	assets.shaded_serial++
	if variants := assets.shaded[resolved] {
		for i, cached in variants {
			if cached.hue == normalized && cached.gamma == assets.gamma && cached.tone.equals(tone) {
				// The bucket and index were just checked above.
				unsafe {
					assets.shaded[resolved][i].last_used = assets.shaded_serial
					assets.shaded[resolved][i].frame_used = assets.shade_frame
					if !assets.transient_shading { assets.shaded[resolved][i].transient = false }
				}
				assets.shade_hits++
				return cached.texture
			}
		}
	}
	assets.shade_misses++
	source := assets.shade_sources[resolved] or {
		image := load_xnb_file(resolved) or {
			return error('texture ${name}: resolved=${resolved}, stage=decode: ${err}')
		}
		assets.shade_sources[resolved] = image
		image
	}
	// During a tone tween, each tick produces a new exact RGB variant.
	// Reuse only a temporary texture from a *presented* frame, never a
	// texture still referenced by pending draws or a stable cached variant.
	if assets.transient_shading {
		if variants := assets.shaded[resolved] {
			for i, cached in variants {
				if !cached.transient || cached.frame_used == assets.shade_frame
					|| cached.hue != normalized || cached.texture.w != source.w
					|| cached.texture.h != source.h { continue }
				shade_xnb_gamma_into(source, tone, normalized, assets.gamma, mut assets.shade_scratch)
				if C.SDL_UpdateTexture(cached.texture.texture, unsafe { nil },
					voidptr(&assets.shade_scratch[0]), source.w * 4) != 0 {
					return error('could not update transient shaded texture ${name}')
				}
				unsafe {
					assets.shaded[resolved][i] = ShadedTexture{
						texture: cached.texture
						tone: tone
						hue: normalized
						gamma: assets.gamma
						last_used: assets.shaded_serial
						frame_used: assets.shade_frame
						transient: true
					}
				}
				assets.shade_reuses++
				return cached.texture
			}
		}
	}
	pixels := shade_xnb_gamma(source, tone, normalized, assets.gamma)
	// Do not destroy a live variant on a hit, or repeatedly re-upload an
	// atlas just because the next entity uses another hue.
	mut exporter := Exporter{renderer: assets.renderer}
	texture := exporter.make_texture(pixels)
	if texture == 0 {
		return error('could not upload shaded texture ${name}')
	}
	asset := GameTexture{texture, pixels.w, pixels.h}
	if resolved !in assets.shaded { assets.shaded[resolved] = []ShadedTexture{} }
	unsafe { assets.shaded[resolved] << ShadedTexture{
		texture: asset
		tone: tone
		hue: normalized
		gamma: assets.gamma
		last_used: assets.shaded_serial
		frame_used: assets.shade_frame
		transient: assets.transient_shading
	} }
	assets.shaded_bytes += i64(asset.w) * asset.h * 4
	assets.shaded_count++
	return asset
}

// HueShader.xnb rotates RGB about the gray axis and then adds the
// signed channel offsets. Alpha is passed through unmodified.
fn shade_xnb(image XnbTexture, tone gamescript.GameTone, hue int) XnbTexture {
	return shade_xnb_gamma(image, tone, hue, 100)
}

fn shade_xnb_gamma(image XnbTexture, tone gamescript.GameTone, hue int, gamma int) XnbTexture {
	mut pixels := []u8{}
	shade_xnb_gamma_into(image, tone, hue, gamma, mut pixels)
	return XnbTexture{...image, pixels: pixels}
}

fn shade_xnb_gamma_into(image XnbTexture, tone gamescript.GameTone, hue int, gamma int, mut pixels []u8) {
	if pixels.len < image.pixels.len {
		pixels = []u8{len: image.pixels.len}
	}
	factor := f64(gamma) / 100
	// Normal map tone/brightness does not rotate RGB. Three 256-entry
	// tables preserve the exact rounding/clamping of the original math,
	// without floating-point round/clamp for every channel of every pixel.
	if hue % 360 == 0 {
		mut red := [256]u8{}
		mut green := [256]u8{}
		mut blue := [256]u8{}
		for i in 0 .. 256 {
			red[i] = u8(math.clamp(math.round((f64(i) + tone.r) * factor), 0, 255))
			green[i] = u8(math.clamp(math.round((f64(i) + tone.g) * factor), 0, 255))
			blue[i] = u8(math.clamp(math.round((f64(i) + tone.b) * factor), 0, 255))
		}
		for i := 0; i < image.pixels.len; i += 4 {
			pixels[i] = red[image.pixels[i]]
			pixels[i + 1] = green[image.pixels[i + 1]]
			pixels[i + 2] = blue[image.pixels[i + 2]]
			pixels[i + 3] = image.pixels[i + 3]
		}
		return
	}
	angle := f64(hue % 360) * math.pi / 180
	cosine := math.cos(angle)
	sine := math.sin(angle) / math.sqrt(3)
	for i := 0; i < image.pixels.len; i += 4 {
		r, g, b := f64(image.pixels[i]), f64(image.pixels[i + 1]), f64(image.pixels[i + 2])
		gray := (r + g + b) * (1 - cosine) / 3
		pixels[i] = u8(math.clamp(math.round((r * cosine + (b - g) * sine + gray + tone.r) * factor),
			0, 255))
		pixels[i + 1] = u8(math.clamp(math.round((g * cosine + (r - b) * sine + gray + tone.g) * factor),
			0, 255))
		pixels[i + 2] = u8(math.clamp(math.round((b * cosine + (g - r) * sine + gray + tone.b) * factor),
			0, 255))
		pixels[i + 3] = image.pixels[i + 3]
	}
}

fn gamma_color(color core.Color, gamma int) core.Color {
	return core.Color{gamescript.brightness_channel(color.r, gamma), gamescript.brightness_channel(color.g,
		gamma), gamescript.brightness_channel(color.b, gamma), color.a}
}

fn (mut e Exporter) set_scene_gamma(mut assets GameAssets, gamma int) {
	e.gamma = gamma
	assets.gamma = gamma
	assets.fonts.gamma = gamma
}
