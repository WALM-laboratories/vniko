"""Use PSP texture storage dimensions in the copied V exporter sources."""

import sys
from pathlib import Path

from adapt_v_c import replace_once
from adapt_profile import adapt_profile


def adapt(directory):
    session = directory / "game_session.v"
    source = replace_once(session.read_text(), "s.oneshot = gamescript.new_oneshot_window()",
                          "s.oneshot = psp_oneshot_window()")
    session.write_text(replace_once(source, "s.windows.add_window(.oneshot, '', s.oneshot.window)!",
                                    "psp_add_oneshot_window(mut s.windows, s.oneshot.window)!"))

    main = directory / "main.v"
    source = main.read_text()
    source = replace_once(
        source,
        "fn (mut e Exporter) make_texture(xnb XnbTexture) voidptr {",
        "fn C.psp_sdl_upload_texture(texture voidptr, pixels voidptr, w int, h int) int\n\n"
        "fn C.psp_sdl_upload_texture_rows(texture voidptr, pixels voidptr, w int, h int, page_height int) int\n\n"
        "fn C.psp_render_upload_staging(bytes u32)\n\n"
        "fn (mut e Exporter) make_texture(xnb XnbTexture) voidptr {\n"
        "\treturn e.psp_make_texture(xnb, '')\n"
        "}\n\n"
        "fn (mut e Exporter) psp_make_texture(xnb XnbTexture, path string) voidptr {\n"
        "\tpixel_w, pixel_h := xnb.pixel_width(), xnb.pixel_height()\n"
        "\tif C.psp_perf_enabled() != 0 {\n"
        "\t\tC.psp_render_upload_staging(u32(xnb.storage_bytes()))\n"
        "\t}\n"
        "\tdefer {\n"
        "\t\tif C.psp_perf_enabled() != 0 { C.psp_render_upload_staging(0) }\n"
        "\t}",
    )
    source = replace_once(source, "xnb.pixels.len < xnb.w * xnb.h * 4",
                          "xnb.pixels.len < pixel_w * pixel_h * 4")
    source = replace_once(
        source,
        "\tif C.SDL_UpdateTexture(tex, unsafe { nil }, voidptr(&xnb.pixels[0]), xnb.w * 4) != 0 {",
        "\t// The jars use point sampling. Smaller pages preserve their existing RGBA pixels.\n"
        "\tlocation_strip := (pixel_w > 512 || pixel_h > 512) && !path.ends_with('/tilesets/start.xnb')\n"
        "\t\t&& (path.contains('/tilesets/') || path.contains('/autotiles/'))\n"
        "\tmut status := if location_strip || (pixel_w == 160 && pixel_h == 160 && path.ends_with('/npc/jars_light.xnb')) {\n"
        "\t\tC.psp_sdl_upload_texture_rows(tex, xnb.pixels.data, pixel_w, pixel_h, 64)\n"
        "\t} else {\n"
        "\t\tC.psp_sdl_upload_texture(tex, xnb.pixels.data, pixel_w, pixel_h)\n"
        "\t}\n"
        "\t// Point-sampled panoramas can span smaller GE pages when the heap is fragmented.\n"
        "\t// Only retry native-size inputs: the rows uploader bypasses downsampling.\n"
        "\tif status != 0 && path.contains('/panoramas/') && pixel_w <= 512 && pixel_h > 64 && pixel_h <= 512 {\n"
        "\t\tstatus = C.psp_sdl_upload_texture_rows(tex, xnb.pixels.data, pixel_w, pixel_h, 64)\n"
        "\t}\n"
        "\tif status != 0 {",
    )
    source = replace_once(source, "across: xnb.w / 16", "across: xnb.w / 16\n"
                          "\t\t\tpixel_w: xnb.pixel_width()\n\t\t\tpixel_h: xnb.pixel_height()")
    old = "(src_y * sheet.w + src_x) * 4"
    if source.count(old) != 2:
        raise ValueError(f"{main}: expected two CPU sheet sampling sites")
    main.write_text(source.replace(old, "sheet.pixel_offset(src_x, src_y)"))

    story = directory / "twm_story_picture.v"
    story.write_text(replace_once(
        story.read_text(),
        "i := (local.y * p.pixels.w + local.x) * 4 + 3",
        "width, height := p.pixels.pixel_width(), p.pixels.pixel_height()\n"
        "\ti := ((local.y * height / p.pixels.h) * width + local.x * width / p.pixels.w) * 4 + 3",
    ))

    fonts = directory / "game_font.v"
    source = fonts.read_text()
    source = replace_once(source, "return advance * actual",
                          "return psp_font_metric(role, advance * actual)")
    source = replace_once(
        source,
        "fn (fonts GameFonts) draw(renderer",
        "fn psp_font_metric(role FontRole, pixels int) int {\n"
        "\t// The PSP panel is smaller than the desktop reference.  Enlarge the\n"
        "\t// document/TWM print and the OS/hint text so strokes stay distinct.\n"
        "\treturn match role {\n"
        "\t\t.small { (pixels * 8 + 2) / 5 }\n"
        "\t\t.os { (pixels * 8 + 2) / 5 }\n"
        "\t\telse { pixels }\n"
        "\t}\n"
        "}\n\nfn (fonts GameFonts) draw(renderer",
    )
    source = replace_once(
        source,
        "dst := SdlRect{pen + (int(math.max(glyph.left, 0)) + glyph.crop_x) * scale,\n"
        "\t\t\t\ty * paint.density + glyph.crop_y * scale + fonts.paint_offset(font, paint, scale), src.w * scale, src.h * scale}",
        "left := (int(math.max(glyph.left, 0)) + glyph.crop_x) * scale\n"
        "\t\t\theight := psp_font_metric(paint.role, src.h * scale)\n"
        "\t\t\tdst := SdlRect{pen + psp_font_metric(paint.role, left),\n"
        "\t\t\t\ty * paint.density + glyph.crop_y * scale + fonts.paint_offset(font, paint, scale)"
        " - (height - src.h * scale), psp_font_metric(paint.role, src.w * scale), height}",
    )
    fonts.write_text(source)
    source = replace_once(
        source,
        "\t}\n\treturn width\n}\n\nfn psp_font_metric(",
        "\t}\n\treturn psp_font_metric(.os, width)\n}\n\nfn psp_font_metric(",
    )
    source = replace_once(source, "\traw_os  bool", "\tpsp_menu bool\n\tpsp_dialogue bool\n\traw_os  bool")
    source = replace_once(source, "fn (fonts GameFonts) draw(renderer",
        "fn (paint FontPaint) psp_size(pixels int) int {\n"
        "\treturn if paint.psp_menu { pixels * 3 / 2 } else { pixels }\n}\n\n"
        "fn (fonts GameFonts) psp_fit_menu(text string, width int, paint FontPaint) string {\n"
        "\tif paint.psp_size(fonts.measure(text, .game, 1)) <= width { return text }\n"
        "\tmut used := fonts.measure('..', .game, 1)\n"
        "\tmut end := 0\n"
        "\tcharacters := text.runes()\n"
        "\tfor character in characters {\n"
        "\t\tfont, glyph := fonts.resolve(.game, character)\n"
        "\t\tused += fonts.pixel_advance(font, glyph, character, .game, 1)\n"
        "\t\tif paint.psp_size(used) > width { break }\n"
        "\t\tend++\n"
        "\t}\n"
        "\treturn characters[..end].string() + '..'\n"
        "}\n\n"
        "fn (fonts GameFonts) draw(renderer")
    source = replace_once(source, "mut pen := x * paint.density", "mut advance := 0")
    source = replace_once(source, "height := psp_font_metric(paint.role, src.h * scale)",
                          "cyrillic := (character >= `А` && character <= `я`) || character == `Ё` || character == `ё`\n"
                          "\t\t\t// Give thin Cyrillic strokes a little more coverage after PSP scaling.\n"
                          "\t\t\textra := if cyrillic && paint.role != .os { 1 } else { 0 }\n"
                          "\t\t\theight := paint.psp_size(psp_font_metric(paint.role, src.h * scale)) + extra")
    source = replace_once(source, "pen + psp_font_metric(paint.role, left)",
                          "x * paint.density + paint.psp_size(advance + psp_font_metric(paint.role, left))")
    source = replace_once(source, "psp_font_metric(paint.role, src.w * scale), height}",
                          "paint.psp_size(psp_font_metric(paint.role, src.w * scale)) + extra, height}")
    source = replace_once(source, " - (height - src.h * scale),",
                          " - (if paint.psp_menu { 0 } else { height - src.h * scale }),")
    source = replace_once(source, "pen += fonts.pixel_advance(font, glyph, character, paint.role, paint.scale)",
                          "advance += fonts.pixel_advance(font, glyph, character, paint.role, paint.scale)")
    source = replace_once(source, "\t\t\tC.SDL_SetTextureBlendMode(font.atlas.texture,",
                          "\t\t\tC.SDL_SetTextureScaleMode(font.atlas.texture,"
                          " if paint.psp_menu || paint.psp_dialogue || extra != 0 { C.SDL_ScaleModeLinear } else { C.SDL_ScaleModeNearest })\n"
                          "\t\t\tC.SDL_SetTextureBlendMode(font.atlas.texture,")
    draw_start = source.index("fn (fonts GameFonts) draw(renderer")
    draw_end = source.index("\nfn (fonts GameFonts) draw_centered(", draw_start)
    draw_source = source[draw_start:draw_end]
    paint_start = draw_source.index("\t\tfont, glyph := fonts.resolve(paint.role, character)\n")
    paint_end = draw_source.index("\t\tadvance += fonts.pixel_advance", paint_start)
    paint_body = "\n".join(line[1:] for line in draw_source[paint_start:paint_end].splitlines())
    source = source[:draw_start] + (
        draw_source[:paint_start]
        + "\t\tadvance += fonts.psp_draw_glyph(renderer, character, x, y, advance, paint, true)\n"
        + "\t}\n}\n\n"
        + "fn (fonts GameFonts) psp_draw_glyph(renderer voidptr, character rune, x int, y int, advance int, paint FontPaint, measure bool) int {\n"
        + paint_body + "\n"
        + "\treturn if measure { fonts.pixel_advance(font, glyph, character, paint.role, paint.scale) } else { 0 }\n"
        + "}\n"
        + source[draw_end:]
    )
    fonts.write_text(source)

    boot = directory / "wme_boot.v"
    source = boot.read_text()
    source = replace_once(
        source,
        "\ttextures   map[string]GameTexture\n",
        "\ttextures   map[string]GameTexture\n"
        "\tpsp_texture_last_used map[string]u64\n"
        "\tpsp_texture_clock u64\n"
        "\tpsp_ground_cache PspGroundCache\n"
        "\tpsp_shade_source_bytes u32\n"
        "\tpsp_visible_sprites []gamescript.SpriteDraw\n"
        "\tpsp_depth_actors []DepthActor\n"
        "\tpsp_actor_sheets map[string]PspActorSheet\n"
        "\tpsp_actor_sheet_language string\n",
    )
    source = replace_once(
        source,
        "fn (mut assets GameAssets) load_plain(path string) !GameTexture {",
        "fn C.psp_gc_collect_under_pressure()\n\n"
        "fn C.psp_sdl_load_cg_tiles(renderer voidptr, path &char, w &int, h &int) voidptr\n"
        "fn C.psp_sdl_load_indexed_texture(renderer voidptr, path &char, w &int, h &int) voidptr\n\n"
        "fn C.psp_render_shade_memory(sources u32, scratch u32)\n\n"
        "fn (assets GameAssets) psp_report_shade_memory() {\n"
        "\tif C.psp_perf_enabled() != 0 {\n"
        "\t\tC.psp_render_shade_memory(assets.psp_shade_source_bytes, u32(assets.shade_scratch.cap))\n"
        "\t}\n"
        "}\n\n"
        "fn (mut assets GameAssets) psp_touch_texture(path string) {\n"
        "\tassets.psp_texture_last_used[path] = assets.psp_texture_clock\n"
        "}\n\n"
        "fn (mut assets GameAssets) psp_trim_textures() {\n"
        "\tassets.psp_ground_cache.trim(assets.psp_texture_clock, false)\n"
        "\t// Keep recently used assets resident, but release old map/CG pages.\n"
        "\t// They can be decoded and uploaded again when the next scene needs them.\n"
        "\tassets.psp_texture_clock++\n"
        "\tif assets.psp_texture_clock <= 120 { return }\n"
        "\tmut victims := []string{}\n"
        "\tfor path, used in assets.psp_texture_last_used {\n"
        "\t\t// SpriteFont atlases are uploaded under their bare catalog name\n"
        "\t\t// and are referenced directly by GameFonts.draw(), so they do\n"
        "\t\t// not appear as ordinary load_plain() hits every frame.\n"
        "\t\tif !path.contains('/') { continue }\n"
        "\t\tif assets.psp_texture_clock > used + 120 { victims << path }\n"
        "\t}\n"
        "\tfor path in victims {\n"
        "\t\tif texture := assets.textures[path] {\n"
        "\t\t\tif texture.texture != 0 { C.SDL_DestroyTexture(texture.texture) }\n"
        "\t\t\tassets.textures.delete(path)\n"
        "\t\t}\n"
        "\t\tassets.psp_texture_last_used.delete(path)\n"
        "\t}\n"
        "}\n\n"
        "fn (mut assets GameAssets) load_plain(path string) !GameTexture {",
    )
    source = replace_once(
        source,
        "\tif texture := assets.textures[resolved] {\n"
        "\t\treturn texture\n"
        "\t}",
        "\tif texture := assets.textures[resolved] {\n"
        "\t\tassets.psp_touch_texture(resolved)\n"
        "\t\treturn texture\n"
        "\t}",
    )
    source = replace_once(
        source,
        "\timage := load_xnb_file(resolved) or {",
        "\tif assets.renderer != 0 && (path.starts_with('pictures/cg_wake')"
        " || path in ['pictures/cg_niko_in_bed_zoom', 'pictures/cg_niko_in_bed_zoom_en',"
        " 'npc/vehicle_blue_minecart_square']) {\n"
        "\t\tmut w, mut h := 0, 0\n"
        "\t\tmut handle := voidptr(0)\n"
        "\t\tif resolved.ends_with('/pictures/cg_niko_in_bed_zoom.xnb') {\n"
        "\t\t\thandle = C.psp_sdl_load_cg_tiles(assets.renderer, (resolved + '.ptl4').str, &w, &h)\n"
        "\t\t}\n"
        "\t\tif handle == 0 {\n"
        "\t\t\thandle = C.psp_sdl_load_indexed_texture(assets.renderer, (resolved + '.pt8').str, &w, &h)\n"
        "\t\t}\n"
        "\t\tif handle != 0 {\n"
        "\t\t\ttexture := GameTexture{handle, w, h}\n"
        "\t\t\tassets.textures[resolved] = texture\n"
        "\t\t\tassets.psp_touch_texture(resolved)\n"
        "\t\t\treturn texture\n"
        "\t\t}\n"
        "\t}\n"
        "\tatlas := psp_atlas_header(resolved)!\n"
        "\tif assets.renderer != 0 && atlas.atlas_offset > 0 {\n"
        "\t\thandle := assets.psp_load_atlas(resolved, atlas, gamescript.tone_zero, 0, 100, voidptr(0))!\n"
        "\t\ttexture := GameTexture{handle, atlas.w, atlas.h}\n"
        "\t\tassets.textures[resolved] = texture\n"
        "\t\tassets.psp_touch_texture(resolved)\n"
        "\t\treturn texture\n"
        "\t}\n"
        "\t// The shade cache keeps the unmodified XNB pixels for its variants.\n"
        "\tif image := assets.shade_sources[resolved] {\n"
        "\t\treturn assets.upload(resolved, image)\n"
        "\t}\n"
        "\timage := load_xnb_file(resolved) or {",
    )
    source = replace_once(
        source,
        "\tassets.textures[path] = texture\n"
        "\treturn texture\n"
        "}\n\nfn (mut assets GameAssets) close()",
        "\tassets.textures[path] = texture\n"
        "\tassets.psp_touch_texture(path)\n"
        "\treturn texture\n"
        "}\n\nfn (mut assets GameAssets) close()",
    )
    source = replace_once(source, "handle = exporter.make_texture(image)",
                          "handle = exporter.psp_make_texture(image, path)")
    source = source.replace(
        "\tassets.textures.clear()\n",
        "\tassets.textures.clear()\n"
        "\tassets.psp_texture_last_used.clear()\n",
        1,
    )
    source = replace_once(source, "\tassets.psp_texture_last_used.clear()\n",
                          "\tassets.psp_texture_last_used.clear()\n\tassets.psp_actor_sheets.clear()\n")
    source = replace_once(source, "\tassets.shade_sources.clear()\n",
                          "\tassets.shade_sources = map[string]XnbTexture{}\n")
    source = replace_once(source, "\tassets.shade_scratch = []u8{}\n",
                          "\tassets.shade_scratch = []u8{}\n"
                          "\tassets.psp_shade_source_bytes = 0\n"
                          "\tassets.psp_report_shade_memory()\n")
    source = replace_once(source, "read_frame_input(inside_game bool)",
                          "read_frame_input(_ bool)")
    source = replace_once(source, "\tdesktop_frame  GameTexture\n",
                          "\tdesktop_frame  GameTexture\n\tpsp_desktop_key ?DesktopBaseKey\n"
                          "\tpsp_wallpaper_state gamescript.WallpaperDrawState\n"
                          "\tpsp_title_frame_key ?PspTitleFrameKey\n"
                          "\tpsp_direct_window ?SdlRect\n\tpsp_previous_window ?SdlRect\n"
                          "\tpsp_settings_backdrop ?PspSettingsBackdrop\n")
    source = replace_once(
        source,
        "\t\t\tif inside_game {\n"
        "\t\t\t\tinput = FrameInput{\n\t\t\t\t\t...input\n\t\t\t\t\tquit_game: true\n"
        "\t\t\t\t}\n\t\t\t} else {\n\t\t\t\te.quit = true\n\t\t\t}",
        "\t\t\te.quit = true",
    )
    boot.write_text(source)

    color = directory / "game_color.v"
    source = replace_once(
        replace_once(color.read_text(), "import math\n", "import math\nimport os\n"),
        "\tfor assets.shaded_count > 0 && (assets.shaded_bytes > shaded_cache_budget\n"
        "\t\t|| assets.shaded_count > shaded_cache_entries) {",
        "\tfor assets.shaded_count > 0 {\n"
        "\t\tover_limit := assets.shaded_bytes > shaded_cache_budget"
        " || assets.shaded_count > shaded_cache_entries\n"
        "\t\t// Age variants after presentation, and stagger ordinary sweeps.\n"
        "\t\tif !over_limit && assets.shade_frame % 30 != 0 { break }",
    )
    source = replace_once(
        source, "\t\t\t\tif variant.last_used < oldest {",
        "\t\t\t\tif (over_limit || assets.shade_frame - variant.frame_used > 120)"
        " && variant.last_used < oldest {",
    )
    source = replace_once(
        source, "\t\t\tassets.shade_sources.delete(oldest_path)",
        "\t\t\tassets.psp_drop_shade_source(oldest_path)",
    )
    source = replace_once(
        source, "fn (mut assets GameAssets) load_shaded(",
        "fn (mut assets GameAssets) psp_drop_shade_source(path string) {\n"
        "\tif source := assets.shade_sources[path] {\n"
        "\t\tassets.psp_shade_source_bytes -= u32(source.storage_bytes())\n"
        "\t\t// V's map.delete clears the key, but the GC still scans the value slot.\n"
        "\t\tassets.shade_sources[path] = XnbTexture{}\n"
        "\t\tassets.shade_sources.delete(path)\n"
        "\t\tassets.psp_report_shade_memory()\n"
        "\t}\n"
        "}\n\n"
        "fn (mut assets GameAssets) load_shaded(",
    )
    source = replace_once(
        source, "\tsource := assets.shade_sources[resolved] or {",
        "\tmut new_source := false\n"
        "\tsource := assets.shade_sources[resolved] or {",
    )
    source = replace_once(
        source, "\t\timage := load_xnb_file(resolved) or {",
        "\t\tatlas := psp_atlas_header(resolved)!\n"
        "\t\timage := if atlas.atlas_offset > 0 { atlas } else { load_xnb_file(resolved) or {",
    )
    source = replace_once(source, "\t\tassets.shade_sources[resolved] = image",
                          "\t\t}\n\t\tassets.shade_sources[resolved] = image")
    source = replace_once(
        source, "\t\tassets.shade_sources[resolved] = image",
        "\t\tassets.shade_sources[resolved] = image\n"
        "\t\tassets.psp_shade_source_bytes += u32(image.storage_bytes())\n"
        "\t\tassets.psp_report_shade_memory()\n"
        "\t\tnew_source = true",
    )
    source = replace_once(
        source, "assets.gamma, mut assets.shade_scratch)\n",
        "assets.gamma, mut assets.shade_scratch)\n"
        "\t\t\t\tassets.psp_report_shade_memory()\n",
    )
    source = replace_once(
        source, "\tif texture == 0 {\n\t\treturn error('could not upload shaded texture",
        "\tif texture == 0 {\n"
        "\t\tif new_source { assets.psp_drop_shade_source(resolved) }\n"
        "\t\treturn error('could not upload shaded texture",
    )
    source = replace_once(source, "XnbTexture{...image, pixels: pixels}",
                          "XnbTexture{...image, pixels: pixels, backing_bytes: 0}")
    source = replace_once(source,
        "\t\tassets.psp_shade_source_bytes -= u32(source.storage_bytes())",
        "\t\tassets.psp_shade_source_bytes -= u32(source.storage_bytes() + source.psp_indices.cap + source.psp_palette.cap)")
    source = replace_once(source,
        "\t\tassets.shade_sources[resolved] = image\n\t\tassets.psp_shade_source_bytes += u32(image.storage_bytes())",
        "\t\tindexed := psp_indexed_shade_source(image)\n"
        "\t\tassets.shade_sources[resolved] = indexed\n"
        "\t\tassets.psp_shade_source_bytes += u32(image.storage_bytes() + indexed.psp_indices.cap + indexed.psp_palette.cap)")
    source = replace_once(source, "\t\tnew_source = true\n\t\timage\n", "\t\tnew_source = true\n\t\tindexed\n")
    source = replace_once(source, "\ttransient bool\n", "\ttransient bool\n\tindexed bool\n")
    source = replace_once(source, "\tif assets.transient_shading {",
        "\treuse_picture := assets.transient_shading && name.starts_with('pictures/')\n"
        "\tif assets.transient_shading {")
    source = replace_once(source,
        "\t\t\t\tshade_xnb_gamma_into(source, tone, normalized, assets.gamma, mut assets.shade_scratch)\n"
        "\t\t\t\tassets.psp_report_shade_memory()\n"
        "\t\t\t\tif C.SDL_UpdateTexture(cached.texture.texture, unsafe { nil },\n"
        "\t\t\t\t\tvoidptr(&assets.shade_scratch[0]), source.w * 4) != 0 {\n"
        "\t\t\t\t\treturn error('could not update transient shaded texture ${name}')\n"
        "\t\t\t\t}",
         "\t\t\t\tif source.atlas_offset > 0 {\n"
         "\t\t\t\t\tassets.psp_load_atlas(resolved, source, tone, normalized, assets.gamma, cached.texture.texture)!\n"
         "\t\t\t\t} else if cached.indexed {\n"
        "\t\t\t\t\tpalette := psp_shaded_palette(source, tone, normalized, assets.gamma)\n"
        "\t\t\t\t\tif C.psp_sdl_update_indexed_palette(cached.texture.texture, palette.data) != 0 {\n"
        "\t\t\t\t\t\treturn error('could not update transient palette ${name}')\n"
        "\t\t\t\t\t}\n"
        "\t\t\t\t} else {\n"
        "\t\t\t\t\tshade_xnb_gamma_into(source, tone, normalized, assets.gamma, mut assets.shade_scratch)\n"
        "\t\t\t\t\tassets.psp_report_shade_memory()\n"
        "\t\t\t\t\tif C.SDL_UpdateTexture(cached.texture.texture, unsafe { nil },\n"
        "\t\t\t\t\t\tvoidptr(&assets.shade_scratch[0]), source.w * 4) != 0 {\n"
        "\t\t\t\t\t\treturn error('could not update transient shaded texture ${name}')\n"
        "\t\t\t\t\t}\n"
        "\t\t\t\t}")
    source = replace_once(source, "\t\t\t\t\t\ttransient: true\n",
                          "\t\t\t\t\t\ttransient: true\n\t\t\t\t\t\tindexed: cached.indexed\n")
    source = replace_once(source,
        "\tpixels := shade_xnb_gamma(source, tone, normalized, assets.gamma)",
        "\tmut texture := voidptr(0)\n"
        "\tif !reuse_picture {\n"
        "\t\ttexture = psp_upload_shade_palette(assets.renderer, source, tone, normalized, assets.gamma)\n\t}\n"
        "\tindexed := texture != 0")
    source = replace_once(source, "\tmut exporter := Exporter{renderer: assets.renderer}\n"
                          "\ttexture := exporter.make_texture(pixels)",
         "\tif source.atlas_offset > 0 {\n"
         "\t\ttexture = assets.psp_load_atlas(resolved, source, tone, normalized, assets.gamma, voidptr(0))!\n"
         "\t} else if texture == 0 {\n"
         "\t\tpixels := shade_xnb_gamma(source, tone, normalized, assets.gamma)\n"
                          "\t\tmut exporter := Exporter{renderer: assets.renderer}\n"
                          "\t\ttexture = exporter.psp_make_texture(pixels, resolved)\n\t}")
    source = replace_once(source, "asset := GameTexture{texture, pixels.w, pixels.h}",
                          "asset := GameTexture{texture, source.w, source.h}")
    source = replace_once(source, "\t\ttransient: assets.transient_shading\n",
                          "\t\ttransient: assets.transient_shading\n\t\tindexed: indexed\n")
    source = replace_once(source,
        "\t\tfor i := 0; i < image.pixels.len; i += 4 {\n"
        "\t\t\tpixels[i] = red[image.pixels[i]]\n"
        "\t\t\tpixels[i + 1] = green[image.pixels[i + 1]]\n"
        "\t\t\tpixels[i + 2] = blue[image.pixels[i + 2]]\n"
        "\t\t\tpixels[i + 3] = image.pixels[i + 3]\n\t\t}",
        """\t\t// Both buffers cover the input length, and the lookup keys are bytes.
\t\tunsafe {
\t\t\tsrc := &u8(image.pixels.data)
\t\t\tdst := &u8(pixels.data)
\t\t\tfor i := 0; i + 3 < image.pixels.len; i += 4 {
\t\t\t\tdst[i] = red[src[i]]
\t\t\t\tdst[i + 1] = green[src[i + 1]]
\t\t\t\tdst[i + 2] = blue[src[i + 2]]
\t\t\t\tdst[i + 3] = src[i + 3]
\t\t\t}
\t\t}""")
    source += """

fn C.psp_sdl_create_atlas(texture voidptr) int
fn C.psp_sdl_write_atlas(texture voidptr, y int, rows int, pixels voidptr) int
fn C.psp_sdl_read_atlas(texture voidptr, y int, rows int, pixels voidptr) int

fn (mut assets GameAssets) psp_load_atlas(path string, image XnbTexture, tone gamescript.GameTone, hue int, gamma int, previous voidptr) !voidptr {
	mut source := voidptr(0)
	if plain := assets.textures[path] {
		source = plain.texture
		assets.psp_touch_texture(path)
	}
	mut file := os.File{}
	if source == 0 { file = os.open(path)! }
	defer { if source == 0 { file.close() } }
	if source == 0 { file.seek(image.atlas_offset, .start)! }
	mut texture := previous
	if texture == 0 {
		texture = C.SDL_CreateTexture(assets.renderer, C.SDL_PIXELFORMAT_RGBA32, C.SDL_TEXTUREACCESS_STATIC,
			image.w, image.h)
		if texture == 0 || C.psp_sdl_create_atlas(texture) != 0 {
			C.SDL_DestroyTexture(texture)
			return error('could not allocate texture atlas ${path}')
		}
		C.SDL_SetTextureScaleMode(texture, C.SDL_ScaleModeNearest)
	}
	buffer_bytes := 64 * image.w * 4
	if assets.shade_scratch.len < buffer_bytes {
		assets.shade_scratch = []u8{len: buffer_bytes}
		assets.psp_report_shade_memory()
	}
	psp_fill_atlas(file, source, texture, image, tone, hue, gamma, mut assets.shade_scratch) or {
		if previous == 0 { C.SDL_DestroyTexture(texture) }
		return err
	}
	return texture
}

fn psp_fill_atlas(file &os.File, source voidptr, texture voidptr, image XnbTexture, tone gamescript.GameTone, hue int, gamma int, mut buffer []u8) ! {
	page_rows := 64
	stride := image.w * 4
	shaded := !tone.equals(gamescript.tone_zero) || hue != 0 || gamma != 100
	for y := 0; y < image.h; y += page_rows {
		rows := if image.h - y < page_rows { image.h - y } else { page_rows }
		mut chunk := unsafe { buffer[..rows * stride] }
		if source != 0 {
			if C.psp_sdl_read_atlas(source, y, rows, chunk.data) != 0 {
				return error('could not read resident texture atlas row ${y}')
			}
		} else if file.read(mut chunk)! != chunk.len {
			return error('truncated texture atlas')
		}
		if shaded {
			// The shader reads all channels of the source pixel before replacing them.
			shade_xnb_gamma_into(XnbTexture{pixels: chunk}, tone, hue, gamma, mut chunk)
		}
		if C.psp_sdl_write_atlas(texture, y, rows, chunk.data) != 0 {
			return error('could not write texture atlas row ${y}')
		}
	}
}

fn C.psp_sdl_upload_indexed(texture voidptr, indices voidptr, palette voidptr, w int, h int) int
fn C.psp_sdl_update_indexed_palette(texture voidptr, palette voidptr) int

fn psp_indexed_shade_source(image XnbTexture) XnbTexture {
\tw, h := image.pixel_width(), image.pixel_height()
\tif w > 512 || h > 512 || w * h < 4096 || image.pixels.len != 4 * w * h {
\t\treturn image
\t}
\tmut lookup := map[u32]u8{}
\tmut palette := []u8{cap: 1024}
\tfor i := 0; i < image.pixels.len; i += 4 {
\t\tcolor := psp_rgba_key(image.pixels, i)
\t\tif color in lookup { continue }
\t\tif lookup.len == 256 { return image }
\t\tlookup[color] = u8(lookup.len)
\t\tpalette << image.pixels[i..i + 4]
\t}
\tmut indices := []u8{len: w * h}
\tfor i in 0 .. indices.len {
\t\tindices[i] = lookup[psp_rgba_key(image.pixels, i * 4)]
\t}
\treturn XnbTexture{...image, psp_indices: indices, psp_palette: palette}
}

fn psp_rgba_key(pixels []u8, offset int) u32 {
\treturn u32(pixels[offset]) | (u32(pixels[offset + 1]) << 8)
\t\t| (u32(pixels[offset + 2]) << 16) | (u32(pixels[offset + 3]) << 24)
}

fn psp_shaded_palette(image XnbTexture, tone gamescript.GameTone, hue int, gamma int) []u8 {
\tmut palette := []u8{len: 1024}
\tshade_xnb_gamma_into(XnbTexture{pixels: image.psp_palette}, tone, hue, gamma, mut palette)
\treturn palette
}

fn psp_upload_shade_palette(renderer voidptr, image XnbTexture, tone gamescript.GameTone, hue int, gamma int) voidptr {
\tif image.psp_indices.len == 0 { return unsafe { nil } }
\tpalette := psp_shaded_palette(image, tone, hue, gamma)
\ttexture := C.SDL_CreateTexture(renderer, C.SDL_PIXELFORMAT_RGBA32, C.SDL_TEXTUREACCESS_STATIC,
\t\timage.w, image.h)
\tif texture == 0 { return unsafe { nil } }
\tC.SDL_SetTextureScaleMode(texture, C.SDL_ScaleModeNearest)
\tif C.psp_sdl_upload_indexed(texture, image.psp_indices.data, palette.data,
\t\timage.pixel_width(), image.pixel_height()) != 0 {
\t\tC.SDL_DestroyTexture(texture)
\t\treturn unsafe { nil }
\t}
\treturn texture
}
"""
    color.write_text(source)

    inventory = directory / "game_inventory.v"
    source = inventory.read_text()
    start = source.index("fn (e Exporter) draw_game_window_frame(")
    end = source.index("\nfn (e Exporter) draw_inventory(", start)
    source = source[:start] + """fn (e Exporter) draw_game_window_frame(bounds gamescript.Rect, alpha u8, mut assets GameAssets) ! {
	tex := assets.load('ui/window_frame')!
	if bounds.w <= 0 || bounds.h <= 0 { return }
	C.SDL_SetTextureBlendMode(tex.texture, C.SDL_BLENDMODE_BLEND)
	C.SDL_SetTextureAlphaMod(tex.texture, alpha)
	C.SDL_SetTextureColorMod(tex.texture, 255, 255, 255)
	last_column := (bounds.w - 1) / 8 * 8
	for y := 0; y < bounds.h; y += 8 {
		h := math.min(8, bounds.h - y)
		sy := if y == 0 { 0 } else if y + h == bounds.h { 24 - h } else { 8 }
		mut x := 0
		for x < bounds.w {
			w := math.min(8, bounds.w - x)
			sx := if x == 0 { 0 } else if x == last_column { 24 - w } else { 8 }
			src := SdlRect{sx, sy, w, h}
			dst := SdlRect{(bounds.x + x) * 2, (bounds.y + y) * 2, w * 2, h * 2}
			C.SDL_RenderCopy(e.renderer, tex.texture, voidptr(&src), voidptr(&dst))
			if sy == 8 && x == 0 && last_column > 0 {
				x = last_column
			} else {
				x += 8
			}
		}
	}
}
""" + source[end:]
    inventory.write_text(source)

    game_view = directory / "game_view.v"
    collectibles = directory / "game_collectible_document.v"
    pointer = collectibles.read_text()
    for args in (
        "point, gamescript.Rect{p.x, p.y, w.content_size.x, w.content_size.y}",
        "physical, area",
    ):
        pointer = replace_once(pointer, f"return gamescript.game_view_pointer({args})",
                               f"return s.psp_collectible_pointer(gamescript.game_view_pointer({args}))")
    collectibles.write_text(pointer)
    source = replace_once(
        game_view.read_text(), "fn (e Exporter) draw_game_map(",
        """fn C.psp_sdl_draw_tile(renderer voidptr, texture voidptr, sx int, sy int, w int, h int, x int, y int)

struct PspTileMaterial {
\tasset string
\ttexture voidptr
}

struct PspTileBatch {
mut:
	last PspTileMaterial
	materials [12]PspTileMaterial
	count int
}

fn (mut batch PspTileBatch) draw(e Exporter, sprite gamescript.SpriteDraw, offset gamescript.Vec2, tone gamescript.GameTone, mut assets GameAssets) ! {
\tr := sprite.source
\tx, y := sprite.position.x + offset.x, sprite.position.y + offset.y
\tif !game_sprite_visible(SdlRect{x, y, r.w * 2, r.h * 2}) { return }
	if batch.last.asset != sprite.asset {
		for i in 0 .. batch.count {
			if batch.materials[i].asset == sprite.asset {
				batch.last = batch.materials[i]
				break
			}
		}
		if batch.last.asset != sprite.asset {
			tex := assets.load_shaded(sprite.asset, tone, 0)!
			batch.last = PspTileMaterial{sprite.asset, tex.texture}
			if batch.count < batch.materials.len {
				batch.materials[batch.count] = batch.last
				batch.count++
			}
		}
	}
	C.psp_sdl_draw_tile(e.renderer, batch.last.texture, r.x, r.y, r.w, r.h, x, y)
}

fn (e Exporter) draw_game_map(""",
    )
    source = replace_once(source, "e.draw_game_sprite(sprite, sprite.position, tone, mut\n\t\t\t\t\tassets)!",
                          "batch.draw(e, sprite, sprite.position, tone, mut assets)!")
    source = replace_once(
        source,
        "\t\t\tfor sprite in layer.visible_tiles(s.loaded.sets, m.camera, m.tile_size, m.wrapping, 1)! {",
        "\t\t\tpsp_visible_tiles_into(layer, s.loaded.sets, m.camera, m.tile_size, m.wrapping,\n"
        "\t\t\t\t1, s.loaded.psp_clear_gids, mut assets.psp_visible_sprites)!\n"
        "\t\t\tfor i in 0 .. assets.psp_visible_sprites.len {\n"
        "\t\t\t\tsprite := assets.psp_visible_sprites[i]",
    )
    start = source.index("\tmut actors := []DepthActor{")
    end = source.index("\t// Moodbubble.cs:", start)
    actor_pass = source[start:end].split("\n", 1)[1]
    actor_pass = actor_pass.replace("actors", "assets.psp_depth_actors")
    actor_pass = replace_once(actor_pass, "actor:  actor", "ref:    id")
    actor_pass = replace_once(actor_pass, "\t\tactor:  s.world.player.entity\n", "\t\tref:    0\n")
    actor_pass = replace_once(actor_pass, "for follower in s.world.follower_manager.active {",
                              "for index, follower in s.world.follower_manager.active {")
    actor_pass = replace_once(actor_pass, "actor: actor", "ref: -(index + 1)")
    actor_pass = actor_pass.replace(
        "e.draw_game_actor(assets.psp_depth_actors[actor_index].actor, s, mut assets)!",
        "e.psp_draw_depth_actor(assets.psp_depth_actors[actor_index].ref, s, mut assets)!")
    source = source[:start] + (
        "\tassets.psp_depth_actors.clear()\n"
        + actor_pass + source[end:]
    )
    source = replace_once(source, "struct DepthActor {\n\tactor  gamescript.Entity",
        """// Positive refs are map events, zero is the player, negatives index followers.
fn (e Exporter) psp_draw_depth_actor(ref int, s &GameSession, mut assets GameAssets) ! {
\tactor := if ref > 0 {
\t\ts.world.entities[ref] or { return }
\t} else if ref < 0 {
\t\ts.world.follower_manager.active[-ref - 1].draw_entity() or { return }
\t} else {
\t\ts.world.player.entity
\t}
\te.draw_game_actor(actor, *s, mut assets)!
}

struct DepthActor {
\tref    int""")
    source = replace_once(source, "fn (e Exporter) draw_game_actor_at(",
        """fn C.psp_sdl_sprite_visible(renderer voidptr, x int, y int, w int, h int) int

struct PspActorSheet {
	asset string
	lightmap string
	width int
	height int
}

fn (mut assets GameAssets) psp_actor_sheet(sheet string) !PspActorSheet {
	if assets.psp_actor_sheet_language != assets.language {
		assets.psp_actor_sheets.clear()
		assets.psp_actor_sheet_language = assets.language
	}
	if cached := assets.psp_actor_sheets[sheet] { return cached }
	asset := 'npc/${sheet}'
	tex := assets.load_plain(asset)!
	lightmap := 'lightmaps/${sheet}'
	entry := PspActorSheet{asset, if assets.exists(lightmap) { lightmap } else { '' }, tex.w / 4, tex.h / 4}
	assets.psp_actor_sheets[sheet] = entry
	return entry
}

fn (e Exporter) draw_game_actor_at(""")
    source = replace_once(source,
        "\t\tasset := 'npc/${sheet}'\n\t\ttex := assets.load_plain(asset) or {",
        "\t\tmaterial := assets.psp_actor_sheet(sheet) or {")
    source = replace_once(source, "\t\tw, h := tex.w / 4, tex.h / 4\n",
        "\t\tw, h := material.width, material.height\n"
        "\t\tx, y := (pos.x - w / 2) * 2, (pos.y + 8 - h) * 2\n"
        "\t\tcollectible := actor.is_collectible()\n"
        "\t\taberration := sheet.starts_with('en') && s.saves.settings.chromatic_aberration\n"
        "\t\tif !collectible && !aberration && (!game_sprite_visible(SdlRect{x, y, w * 2, h * 2})\n"
        "\t\t\t|| C.psp_sdl_sprite_visible(e.renderer, x, y, w * 2, h * 2) == 0) { return }\n")
    source = replace_once(source,
        "\t\t\tasset:    asset\n\t\t\tsource:   gamescript.Rect{(actor.state.frame_index % 4) * w, dir * h, w, h}",
        "\t\t\tasset:    material.asset\n\t\t\tsource:   gamescript.Rect{(actor.state.frame_index % 4) * w, dir * h, w, h}")
    source = replace_once(source, "gamescript.Vec2{(pos.x - w / 2) * 2, (pos.y + 8 - h) * 2}",
                          "gamescript.Vec2{x, y}")
    source = replace_once(source, "\t\tif actor.is_collectible() {", "\t\tif collectible {")
    source = replace_once(source, "\t\tif sheet.starts_with('en') && s.saves.settings.chromatic_aberration {",
                          "\t\tif aberration {")
    source = replace_once(source, "\t\tlightmap := 'lightmaps/${sheet}'\n\t\tif assets.exists(lightmap) {",
                          "\t\tlightmap := material.lightmap\n\t\tif lightmap != '' {")
    source = replace_once(source, "draw_game_priority_row(s, row, first, last, mut assets)!",
                          "draw_game_priority_row(s, row, first, last, mut assets, mut batch)!")
    source = replace_once(source,
        "draw_game_priority_row(s GameSession, row int, first int, last int, mut assets GameAssets)",
        "draw_game_priority_row(s GameSession, row int, first int, last int, mut assets GameAssets, mut batch PspTileBatch)")
    start = source.index("\t\t\tfor x in x0 .. x1 + 1 {", source.index("fn (e Exporter) draw_game_priority_row("))
    end = source.index("\n\t\t}", start)
    source = source[:start] + (
        "\t\t\tpsp_priority_tiles_into(layer, s.loaded.sets, gamescript.Vec2{x0, x1}, y,\n"
        "\t\t\t\tm.camera, m.tile_size, s.loaded.psp_clear_gids, mut assets.psp_visible_sprites)!\n"
        "\t\t\tfor i in 0 .. assets.psp_visible_sprites.len {\n"
        "\t\t\t\tgraphic := assets.psp_visible_sprites[i]\n"
        "\t\t\t\tbatch.draw(e, graphic, graphic.position, tone, mut assets)!\n"
        "\t\t\t}"
        + source[end:]
    )
    source = replace_once(source, "u8(box.alpha * 210)", "u8(box.alpha * 255)")
    # Allegrex GCC copies a by-value GameSession (about 9 KiB) on entry to
    # each of these read-only draw calls, including every row and actor.
    for signature in (
        "draw_game_map(s",
        "draw_game_priority_row(s",
        "draw_game_actor(actor gamescript.Entity, s",
        "draw_game_actor_at(actor gamescript.Entity, s",
    ):
        source = replace_once(source, signature + " GameSession,", signature + " &GameSession,")
    source = replace_once(
        source, "fn (e Exporter) draw_game_map(s &GameSession, mut assets GameAssets) ! {\n",
        """fn C.psp_sdl_begin_map_camera(renderer voidptr, x int, y int, w int, view_width int)
fn C.psp_sdl_end_map_camera(renderer voidptr)

fn (s &GameSession) psp_scene_camera() ?gamescript.Rect {
\tm := s.world.tilemap
\treturn psp_map_camera(m.map_id, s.world.player.entity.pixel_pos() - m.camera)
}

fn (s &GameSession) psp_collectible_pointer(point ?gamescript.Vec2) ?gamescript.Vec2 {
\tp := point or { return none }
\tif camera := s.psp_scene_camera() {
\t\treturn psp_map_pointer(p, camera)
\t}
\treturn p
}

fn (e Exporter) draw_game_map(s &GameSession, mut assets GameAssets) ! {
	mut batch := PspTileBatch{}
\tzoomed := if camera := s.psp_scene_camera() {
\t\tC.psp_sdl_begin_map_camera(e.renderer, camera.x * 2, camera.y * 2,
\t\t\tcamera.w * 2, game_canvas.x)
\t\ttrue
\t} else { false }
\tdefer { if zoomed { C.psp_sdl_end_map_camera(e.renderer) } }
""",
    )
    source = replace_once(source, "\ttex := assets.load_shaded(sprite.asset, tone, sprite.hue)!\n",
        "\ttex := assets.load_shaded(sprite.asset, tone, sprite.hue)!\n"
        "\tif sprite.asset.starts_with('pictures/cg_wake')"
        " || sprite.asset.starts_with('pictures/cg_niko_in_bed_zoom') {\n"
        "\t\tC.SDL_SetTextureScaleMode(tex.texture, C.SDL_ScaleModeLinear)\n\t}\n")
    source = replace_once(source, "fonts.draw(e.renderer, glyph.character.str(),",
                          "fonts.psp_draw_glyph(e.renderer, glyph.character,")
    source = replace_once(source, "\t\t\tfor glyph in box.glyphs {",
                          "\t\t\tglyphs_started := C.psp_trace_begin()\n\t\t\tfor glyph in box.glyphs {")
    source = replace_once(source, "glyph.position.y, FontPaint{ color: color })",
        "glyph.position.y, 0, FontPaint{\n\t\t\t\t\t\tcolor: color\n\t\t\t\t\t\tpsp_dialogue: true\n\t\t\t\t\t}, false)")
    source = replace_once(source, "\t\t\tif !box.rolling() && box.choices.len == 0",
                          "\t\t\tC.psp_trace_end(glyphs_started, c'Dialog glyphs')\n"
                          "\t\t\tif !box.rolling() && box.choices.len == 0")
    source = replace_once(source, "e.draw_game_window_frame(bounds, u8(box.alpha * 255), mut assets)!",
        "frame_started := C.psp_trace_begin()\n"
        "\t\t\t\te.draw_game_window_frame(bounds, u8(box.alpha * 255), mut assets)!\n"
        "\t\t\t\tC.psp_trace_end(frame_started, c'Dialog border')")
    source = replace_once(source, "\t\t\t.pictures {\n\t\t\t\tfor picture in session.pictures.draw_states() {",
        "\t\t\t.pictures {\n"
        "\t\t\t\tassets.transient_shading = true\n"
        "\t\t\t\tdefer { assets.transient_shading = false }\n"
        "\t\t\t\tfor picture in session.pictures.draw_states() {")
    source = replace_once(source, "\t} else {\n\t\tfor layer in s.loaded.layers[0] {",
        "\t} else if zoomed && !m.wrapping && s.loaded.psp_ground.blocks.len > 0 {\n"
        "\t\te.psp_draw_ground(s, tone, mut assets, mut batch)!\n"
        "\t} else {\n\t\tfor layer in s.loaded.layers[0] {")
    game_view.write_text(source)
    boot.write_text(replace_once(boot.read_text(), 'fn (mut assets GameAssets) close() {',
        'fn (mut assets GameAssets) close() {\n\tassets.psp_ground_cache.trim(0, true)'))

    game_map = directory / "game_map.v"
    source = replace_once(game_map.read_text(), "import time\n", "import time\nimport x.json2\n")
    cache = directory / "game_map_cache.v"
    cache.write_text(replace_once(cache.read_text(), "struct PreparedGameMap {\n",
                                  "struct PreparedGameMap {\n\tpsp_clear_gids []bool\n"))
    source = replace_once(source, "struct LoadedGameMap {\nmut:\n",
                          "struct LoadedGameMap {\nmut:\n\tpsp_ground PspGroundIndex\n\tpsp_clear_gids []bool\n")
    source = replace_once(source,
        "return PreparedGameMap{tilemap: tilemap, sets: sets, layers: prepared_layers, events: events, music: music}",
        "return PreparedGameMap{tilemap: tilemap, sets: sets, layers: prepared_layers, events: events, music: music,\n"
        "\t\tpsp_clear_gids: host.assets.psp_map_clear_gids(sets)}")
    source = replace_once(source,
        "LoadedGameMap{sets: prepared.runtime_sets(), layers: prepared.layers}",
        "LoadedGameMap{sets: prepared.runtime_sets(), layers: prepared.layers, psp_clear_gids: prepared.psp_clear_gids}")
    source = replace_once(source, "\ts.loaded = loaded\n",
        "\thost.assets.psp_ground_cache.trim(0, true)\n"
        "\tif id >= 2 && tilemap.tile_size == gamescript.Vec2{16, 16} {\n"
        "\t\tloaded.psp_ground = psp_ground_index(os.join_path(host.wd, 'game/mapbg', map_file + '.pbg'),\n"
        "\t\t\ttilemap.size) or { PspGroundIndex{} }\n\t}\n\ts.loaded = loaded\n")
    source += """

fn (mut assets GameAssets) psp_map_clear_gids(sets []gamescript.TileSet) []bool {
	if sets.len == 0 { return []bool{} }
	last := sets.last()
	size := last.first_id + last.tiles.len
	if size <= 0 || size > 4096 { return []bool{} }
	mut clear_gids := []bool{len: size}
	for i, set in sets {
		path := assets.resolve_texture(set.image) or { continue }
		sidecar := path + '.pt16'
		bytes := os.file_size(sidecar)
		if bytes < 8 || bytes > 4104 { continue }
		data := os.read_bytes(sidecar) or { continue }
		next := if i + 1 < sets.len { sets[i + 1].first_id } else { size }
		end := if next < set.first_id + set.tiles.len { next } else { set.first_id + set.tiles.len }
		if set.first_id < 1 || end > size { continue }
		psp_mark_clear_tiles(set, end, data, mut clear_gids)
	}
	return clear_gids
}
"""
    source = replace_once(source,
        "\tevents := core.read_map_events(os.join_path(os.dir(path), 'events_${map_file}.json'))!",
        "\tmut events := psp_read_map_events(os.join_path(os.dir(path), 'events_${map_file}.json'))!\n"
        "\tpsp_tune_wake_intro(id, mut events)")
    source = replace_once(source,
        "fn (s GameSession) prepare_game_map(",
        "fn psp_read_map_events(path string) !gamescript.MapEvents {\n"
        "\tsize := os.file_size(path)\n"
        "\tif size > 128 * 1024 { return psp_stream_map_events(path) }\n"
        "\traw := os.read_file(path)!\n"
        "\t// The shipped event files already parse without a full-size normalization copy.\n"
        "\treturn json2.decode[gamescript.MapEvents](raw) or {\n"
        "\t\tjson2.decode[gamescript.MapEvents](core.jsonutil_strip_trailing_commas(raw))!\n"
        "\t}\n"
        "}\n\nfn (s GameSession) prepare_game_map(")
    source = replace_once(source, "fn (mut s GameSession) load_map(",
        "fn C.psp_gc_map_needs_collection(events_bytes usize) int\n"
        "fn C.psp_gc_collect_before_map()\n\n"
        "fn (mut s GameSession) load_map(")
    source = replace_once(source,
        "\t\tcache_hit = false\n\t\tentry := s.prepare_game_map(id, mut host)!",
        "\t\tcache_hit = false\n"
        "\t\t// Drop old immutable map data before allocating the large input and parser scratch.\n"
        "\t\t// The live map keeps its own references until the load succeeds.\n"
        "\t\tevents_bytes := os.file_size(os.join_path(host.wd, 'game/gamedata/maps', 'events_${map_file}.json'))\n"
        "\t\tif C.psp_gc_map_needs_collection(usize(events_bytes)) != 0 {\n"
        "\t\t\ts.map_cache = PreparedMapCache{}\n"
        "\t\t\tC.psp_gc_collect_before_map()\n"
        "\t\t}\n"
        "\t\tentry := s.prepare_game_map(id, mut host)!")
    game_map.write_text(source)

    oneshot = directory / "wme_oneshot.v"
    source = oneshot.read_text()
    source = replace_once(
        source,
        "\te.set_scene_gamma(mut host.assets, session.layout.gamma)\n",
        "\te.set_scene_gamma(mut host.assets, session.layout.gamma)\n"
        "\tif !session.glitch.enabled() && host.glitch_frame.texture != 0 {\n"
        "\t\tC.SDL_DestroyTexture(host.glitch_frame.texture)\n"
        "\t\thost.glitch_frame = GameTexture{}\n\t}\n"
        "\tif session.transition <= 0 {\n"
        "\t\tif host.transition_frame.texture != 0 {\n"
        "\t\t\tC.SDL_DestroyTexture(host.transition_frame.texture)\n"
        "\t\t\thost.transition_frame = GameTexture{}\n\t\t}\n"
        "\t\tif host.masked_transition_frame.texture != 0 {\n"
        "\t\t\tC.SDL_DestroyTexture(host.masked_transition_frame.texture)\n"
        "\t\t\thost.masked_transition_frame = GameTexture{}\n\t\t}\n"
        "\t\thost.transition_frame_valid = false\n\t}\n",
    )
    source = replace_once(
        source,
        "\te.clear(core.black)\n\tif session.oneshot.window.maximized {",
        "\tif session.oneshot.window.maximized {\n\t\te.clear(core.black)",
    )
    source = replace_once(
        source, "\t// Snapshot the last rendered frame once per map transfer",
        "\tprevious_window := host.psp_previous_window\n"
        "\thost.psp_previous_window = none\n"
        "\tmut resident_art := voidptr(unsafe { nil })\n"
        "\tif title == none && session.pictures.pictures.len > 0 {\n"
        "\t\te.set_canvas(session.windows.screen)!\n"
        "\t\tif e.psp_direct_window(&session) != none || e.psp_direct_fullscreen(&session) != none {\n"
        "\t\t\tresident_art = host.assets.psp_cg_resident_art(&session)!\n"
        "\t\t}\n"
        "\t}\n"
        "\t// Resume the game target before the map snapshot or any offscreen pass can read it.\n"
        "\tmut previous_area := SdlRect{}\n"
        "\tmut previous_area_ptr := voidptr(unsafe { nil })\n"
        "\tif area := previous_window {\n"
        "\t\tprevious_area = area\n\t\tprevious_area_ptr = voidptr(&previous_area)\n"
        "\t}\n"
        "\tif C.psp_sdl_set_cg_residency(resident_art, host.game_frame.texture, previous_area_ptr) != 0 {\n"
        "\t\treturn error('could not restore the OneShot frame after CG')\n"
        "\t}\n"
        "\t// Snapshot the last rendered frame once per map transfer",
    )
    source = replace_once(source, "\tif session.transition_serial != host.transition_serial {",
                          "\tif session.transition_serial != host.transition_serial"
                          " || (!host.transition_frame_valid && previous_window != none && session.transition > 0) {")
    source = replace_once(
        source,
        "\t\tif host.game_frame.texture != 0 {\n\t\t\te.capture_map_transition(mut host)",
        "\t\tif host.game_frame.texture != 0 || previous_window != none {\n"
        "\t\t\te.capture_map_transition(mut host, previous_window)",
    )
    source = replace_once(source, "\te.draw_oneshot_settings(host, session)\n", "")
    target_start = source.index("\tif host.game_frame.texture == 0 {")
    compose_start = source.index("\tif session.oneshot.window.maximized {", target_start)
    target_pass = source[target_start:compose_start]
    source = source[:target_start] + """\tif title == none {
\t\te.set_canvas(session.windows.screen)!
\t\tif area := e.psp_direct_window(&session) {
\t\t\thost.psp_direct_window = area
\t\t\tdefer { host.psp_direct_window = none }
\t\t\thost.psp_title_frame_key = none
\t\t\te.draw_desktop_frame(mut host, session, GameTexture{})!
\t\t\thost.psp_previous_window = area
\t\t\treturn
\t\t}
\t}
\tdirect_fullscreen := if title == none { e.psp_direct_fullscreen(&session) } else { none }
\tkey := if screen := title {
\t\tif !session.glitch.enabled() && session.transition <= 0 {
\t\t\tpsp_title_frame_key(screen, session.game_settings.state, host.locale.current.lang_code,
\t\t\t\tsession.layout.gamma, session.logical.glyph_mode, session.controls_mapping)
\t\t} else { none }
\t} else { none }
\tmut reuse_title := false
\tif next := key {
\t\tif previous := host.psp_title_frame_key {
\t\t\treuse_title = previous == next && host.game_frame.texture != 0
\t\t}
\t}
\tsettings_backdrop := if session.game_settings.state != .closed {
\t\t?PspSettingsBackdrop(PspSettingsBackdrop{
\t\t\ttitle: title != none
\t\t\ttransition: session.transition_serial
\t\t\tgamma: session.layout.gamma
\t\t\tlanguage: host.locale.current.lang_code
\t\t})
\t} else { none }
\treuse_settings := if next := settings_backdrop {
\t\tif old := host.psp_settings_backdrop {
\t\t\told == next && host.game_frame.texture != 0
\t\t} else { false }
\t} else { false }
\thost.psp_settings_backdrop = settings_backdrop
\tif direct_fullscreen != none {
\t\thost.psp_title_frame_key = none
\t} else if reuse_settings || reuse_title {
\t\tC.psp_perf_title_frame_reused()
\t} else {
\t\thost.psp_title_frame_key = none
\t\te.psp_draw_oneshot_target(mut host, session, title)!
\t\thost.psp_title_frame_key = key
\t}
""" + source[compose_start:]
    source = replace_once(source,
        "\t\te.draw_oneshot_maximized(mut host.assets, session, host.game_frame)!\n",
        "\t\tframe := if direct_fullscreen != none { GameTexture{} } else { host.game_frame }\n"
        "\t\te.draw_oneshot_maximized(mut host.assets, host.locale, session, frame)!\n"
        "\t\thost.psp_previous_window = direct_fullscreen\n")
    source = replace_once(source,
        "fn (e Exporter) draw_oneshot_maximized(mut assets GameAssets, s GameSession,",
        "fn (e Exporter) draw_oneshot_maximized(mut assets GameAssets, locale gamescript.LanguageManager, s GameSession,")
    source = replace_once(source,
        "e.draw_oneshot_fullscreen_image(mut assets, s, frame, screen)",
        "e.draw_oneshot_fullscreen_image(mut assets, locale, s, frame, screen)")
    source = replace_once(source,
        "fn (e Exporter) draw_oneshot_fullscreen_image(mut assets GameAssets, s GameSession,",
        "fn (e Exporter) draw_oneshot_fullscreen_image(mut assets GameAssets, locale gamescript.LanguageManager, s GameSession,")
    blit_start = source.index("\tC.SDL_SetTextureScaleMode(frame.texture, if mode == .smooth {")
    blit_end = source.index("\tif s.saves.settings.fullscreen_border", blit_start)
    blit = "".join("\t" + line for line in source[blit_start:blit_end].splitlines(keepends=True))
    source = source[:blit_start] + """\tif frame.texture == 0 {
\t\ttrace_started := C.psp_trace_begin()
\t\tdefer { C.psp_trace_end(trace_started, c'Direct fullscreen') }
\t\tC.psp_sdl_begin_game_window(e.renderer, &dst, game_canvas.x, game_canvas.y)
\t\te.draw_game(s, mut assets, GameTexture{}) or {
\t\t\tC.psp_sdl_end_game_window()
\t\t\treturn err
\t\t}
\t\tC.psp_sdl_end_game_window()
\t} else {
""" + blit + "\t}\n\te.psp_draw_settings_overlay(assets.fonts, locale, s, dst)\n" + source[blit_end:]
    source = replace_once(
        source, "fn (e Exporter) capture_map_transition(",
        "fn C.psp_perf_title_frame_reused()\n\n"
        "fn (mut e Exporter) psp_draw_oneshot_target(mut host WmeBootHost, session GameSession,"
        " title ?gamescript.TitleScreenManager) ! {\n"
        + target_pass + "}\n\nfn (e Exporter) capture_map_transition(",
    )
    source = replace_once(source, "capture_map_transition(mut host WmeBootHost)",
                          "capture_map_transition(mut host WmeBootHost, previous_window ?SdlRect)")
    source = replace_once(
        source, "\tif C.SDL_SetRenderTarget(e.renderer, host.transition_frame.texture) != 0 {",
        "\tif area := previous_window {\n"
        "\t\tif C.psp_sdl_capture_game_window(host.transition_frame.texture, &area) != 0 {\n"
        "\t\t\treturn error('could not capture the displayed map window')\n\t\t}\n"
        "\t\thost.transition_frame_valid = true\n\t\treturn\n\t}\n"
        "\tif C.psp_sdl_copy_game_target(host.transition_frame.texture, host.game_frame.texture) == 0 {\n"
        "\t\thost.transition_frame_valid = true\n\t\treturn\n\t}\n"
        "\tif C.SDL_SetRenderTarget(e.renderer, host.transition_frame.texture) != 0 {",
    )
    source = replace_once(source,
        "\t\tfor i, key in screen.options() {\n\t\t\ty := 380 + i * 25\n"
        "\t\t\tfonts.draw(e.renderer, host.locale.twm_text(key), 490, y, FontPaint{})",
        "\t\toptions := screen.options().map(host.locale.twm_text(it))\n"
        "\t\toption_paint := FontPaint{psp_menu: true}\n"
        "\t\tmut option_width := 0\n"
        "\t\tfor label in options { option_width = math.max(option_width, option_paint.psp_size(fonts.measure(label, .game, 1))) }\n"
        "\t\toption_x := math.max(32, 616 - option_width)\n"
        "\t\tfor i, label in options {\n"
        "\t\t\ty := 374 + i * 29\n"
        "\t\t\tfonts.draw(e.renderer, fonts.psp_fit_menu(label, 616 - option_x, option_paint), option_x, y, option_paint)")
    source = replace_once(source, "SdlRect{478, (\n\t\t\t\t\ty + 25) / 2 * 2 - 20,",
                          "SdlRect{option_x - 16, y + 6,")
    source = replace_once(source, "\t\te.prepare_masked_transition(mut host, session)!",
        "\t\te.prepare_masked_transition(mut host, session) or { eprintln('masked transition: ${err}') }")
    source = replace_once(source, "\t\thost.transition_frame_valid = false\n\t}\n",
        "\t\thost.masked_transition_name = ''\n\t\thost.transition_frame_valid = false\n\t}\n")
    oneshot.write_text(source)

    glitch = directory / "game_glitch.v"
    source = replace_once(glitch.read_text(), "\t\tif texture == 0 { return error('could not allocate glitch frame') }",
        "\t\t// A transition may already occupy the last EDRAM target; keep the drawn frame.\n"
        "\t\tif texture == 0 { return }")
    start = source.index("\tif C.SDL_SetRenderTarget(e.renderer, host.glitch_frame.texture)")
    end = source.index("\tif C.SDL_SetRenderTarget(e.renderer, host.game_frame.texture)", start)
    fallback = "".join("\t" + line for line in source[start:end].splitlines(keepends=True))
    glitch.write_text(source[:start]
        + "\tif C.psp_sdl_copy_game_target(host.glitch_frame.texture, host.game_frame.texture) != 0 {\n"
        + fallback + "\t}\n" + source[end:])

    boot = directory / "wme_boot.v"
    source = replace_once(boot.read_text(), "\tmasked_transition_pixels []u8\n", "")
    boot.write_text(replace_once(source, "\tmasked_transition_name string\n",
        "\tmasked_transition_name string\n\tpsp_cached_mask_name string\n"))
    effects = directory / "game_effects.v"
    source = effects.read_text()
    start = source.index("\t\t\t// Resolve and validate real resource, even in headless mode.")
    end = source.index("\t\t\ts.transition_mask = mask", start)
    effects.write_text(source[:start] + "\t\t\tif host.headless { host.psp_load_transition_mask(mask)! }\n" + source[end:])

    transition = directory / "game_special_transition.v"
    transition.write_text("""module main

import core.gamescript

fn C.psp_sdl_masked_overlay(overlay voidptr, source voidptr, red voidptr, alpha voidptr) int
fn C.GC_malloc_atomic(size usize) voidptr

fn (e Exporter) prepare_masked_transition(mut host WmeBootHost, s GameSession) ! {
\tnew_overlay := host.masked_transition_name != s.transition_mask
\t\t|| host.masked_transition_serial != s.transition_serial
\tif new_overlay {
\t\tif host.masked_transition_frame.texture != 0 {
\t\t\tC.SDL_DestroyTexture(host.masked_transition_frame.texture)
\t\t\thost.masked_transition_frame = GameTexture{}
\t\t}
\t\thost.masked_transition_name = s.transition_mask
\t\thost.masked_transition_serial = s.transition_serial
\t\thost.masked_transition_opacity = -1
\t\thost.psp_load_transition_mask(s.transition_mask)!
\t\tw, h := game_canvas.x, game_canvas.y
\t\ttexture := C.SDL_CreateTexture(e.renderer, C.SDL_PIXELFORMAT_RGBA32,
\t\t\tC.SDL_TEXTUREACCESS_STREAMING, w, h)
\t\tif texture == 0 { return error('cannot allocate transition overlay') }
\t\thost.masked_transition_frame = GameTexture{texture, w, h}
\t}
\tif host.masked_transition_frame.texture == 0 { return }
\topacity := s.transition * 255 / s.transition_total
\tif host.masked_transition_opacity == opacity { return }
\tmut alpha := [256]u8{}
\tfor i in 0 .. alpha.len {
\t\talpha[i] = gamescript.transition_mask_alpha(u8(i), u8(opacity))
\t}
\tmut previous := voidptr(0)
\tif host.transition_frame_valid && host.transition_serial == s.transition_serial {
\t\tprevious = host.transition_frame.texture
\t}
\tif C.psp_sdl_masked_overlay(host.masked_transition_frame.texture, previous,
\t\thost.masked_transition_red.data, voidptr(&alpha[0])) != 0 {
\t\tC.SDL_DestroyTexture(host.masked_transition_frame.texture)
\t\thost.masked_transition_frame = GameTexture{}
\t\treturn error('cannot allocate transition pixels')
\t}
\thost.masked_transition_opacity = opacity
}

fn (mut host WmeBootHost) psp_load_transition_mask(name string) ! {
\tw, h := game_canvas.x, game_canvas.y
\tif host.psp_cached_mask_name == name && host.masked_transition_red.len == w * h {
\t\treturn
\t}
\tpath := host.assets.resolve_texture('transitions/' + name)!
\tif host.masked_transition_red.len != w * h {
\t\tstorage := C.GC_malloc_atomic(usize(w * h))
\t\tif storage == 0 { return error('cannot allocate transition mask') }
\t\thost.masked_transition_red = unsafe { storage.vbytes(w * h) }
\t}
\thost.psp_cached_mask_name = ''
\tload_psp_transition_red(path, w, h, mut host.masked_transition_red)!
\thost.psp_cached_mask_name = name
}
""")

    storage = directory / "profile_storage.v"
    source = replace_once(
        storage.read_text(),
        "// Sync contents before publishing the new name, then sync the directory entry.",
        """// PSP FAT rename rejects an existing destination. Keep the old contents
// under a recoverable name until the new primary has been synced.
fn psp_recover_profile_swap(path string) ! {
\told := path + '.psp-old'
\tif !os.exists(old) { return }
\tif !os.is_file(old) { return error('invalid profile rollback file: ${old}') }
\tif os.exists(path) {
\t\tif !os.is_file(path) { return error('invalid profile path: ${path}') }
\t\tsync_profile_path(os.dir(path))!
\t\tos.rm(old)!
\t} else {
\t\tos.rename(old, path)!
\t\tsync_profile_path(os.dir(path))!
\t}
}

fn psp_publish_profile(temp string, path string) ! {
\tpsp_recover_profile_swap(path)!
\tif !os.exists(path) {
\t\tos.rename(temp, path)!
\t\treturn
\t}
\tif !os.is_file(path) { return error('invalid profile path: ${path}') }
\told := path + '.psp-old'
\tos.rename(path, old)!
\tsync_profile_path(os.dir(path)) or {
\t\tpsp_recover_profile_swap(path)!
\t\treturn err
\t}
\tos.rename(temp, path) or {
\t\tpsp_recover_profile_swap(path)!
\t\treturn err
\t}
\tsync_profile_path(os.dir(path))!
\tos.rm(old)!
}

// The Memory Stick device root is already mounted; mkdir_all tries to create it.
fn psp_ensure_ms_directory(dir string) ! {
\tif dir in ['ms0:', 'ms0:/'] || os.is_dir(dir) { return }
\tparent := os.dir(dir)
\tpsp_ensure_ms_directory(parent)!
\tos.mkdir(dir) or { if !os.is_dir(dir) { return err } }
\tsync_profile_path(parent)!
}

// Sync contents before publishing the new name, then sync the directory entry.""",
    )
    source = replace_once(source, "\tos.rename(temp, path)!\n\tsync_profile_path(dir)!",
                          "\tpsp_publish_profile(temp, path)!\n\tsync_profile_path(dir)!")
    source = replace_once(
        source, "\tif !os.is_dir(dir) {",
        "\tif dir.starts_with('ms0:/') {\n"
        "\t\tpsp_ensure_ms_directory(dir)!\n"
        "\t} else if !os.is_dir(dir) {",
    )
    source = replace_once(source, "\texists := os.exists(path)\n",
                          "\tif repair { psp_recover_profile_swap(path)! }\n"
                          "\texists := os.exists(path)\n")
    source = replace_once(source, "\t\tif !os.exists(backup) { continue }\n",
                          "\t\tif repair { psp_recover_profile_swap(backup)! }\n"
                          "\t\tif !os.exists(backup) { continue }\n")
    source = replace_once(
        source,
        "\t// Avoid syncing unchanged desktop snapshots on every story-file event.",
        "\tpsp_recover_profile_swap(path)!\n"
        "\tpsp_recover_profile_swap(first)!\n"
        "\tpsp_recover_profile_swap(second)!\n"
        "\t// Avoid syncing unchanged desktop snapshots on every story-file event.",
    )
    storage.write_text(source)

    settings = directory / "wme_game_settings.v"
    source = replace_once(
        settings.read_text(),
        "\t\t\t\t\t\tjson.encode(s.saves.settings), true))!",
        "\t\t\t\t\t\tjson.encode(s.saves.settings), true)) or {\n"
        "\t\t\t\t\t\teprintln('OneShot settings save: ${err}')\n"
        "\t\t\t\t\t}",
    )
    source = replace_once(source, "26, 48, FontPaint{\n", "26, 48, FontPaint{\n\t\tpsp_menu: true\n")
    source = replace_once(source, "\t\tpaint := FontPaint{\n", "\t\tpaint := FontPaint{\n\t\t\tpsp_menu: true\n")
    source = replace_once(source,
        "\t\tclipped := fonts.fit_twm(name, .game, 1, 360)\n"
        "\t\tfonts.draw(e.renderer, clipped, 30 + menu.offsets[i], y, paint)\n"
        "\t\tfonts.draw(e.renderer, host.locale.twm_text('settings_' + value), 400 + menu.offsets[i], y,\n"
        "\t\t\tpaint)",
        "\t\tlabel_x := 24 + menu.offsets[i] / 3\n"
        "\t\tvalue_text := fonts.psp_fit_menu(host.locale.twm_text('settings_' + value), 176, paint)\n"
        "\t\tvalue_x := 616 - paint.psp_size(fonts.measure(value_text, .game, 1))\n"
        "\t\tfonts.draw(e.renderer, fonts.psp_fit_menu(name, value_x - label_x - 20, paint), label_x, y, paint)\n"
        "\t\tfonts.draw(e.renderer, value_text, value_x, y, paint)")
    source = replace_once(source, "fn (e Exporter) draw_oneshot_settings(host WmeBootHost, s GameSession)",
        """struct PspSettingsBackdrop {
	title bool
	transition u64
	gamma int
	language string
}

fn (e Exporter) draw_oneshot_settings(fonts GameFonts, locale gamescript.LanguageManager, s GameSession)""")
    body = source.index("fn (e Exporter) draw_oneshot_settings(")
    source = source[:body] + source[body:].replace("\tfonts := host.assets.fonts\n", "").replace("host.locale.twm_text(", "locale.twm_text(")
    settings.write_text(source)

    # Task 1 profiler: route the existing GamePerf call sites to the PSP
    # timer/counter shim instead of the Linux stopwatch and eprintln path.
    game_loop = directory / "game_loop.v"
    source = replace_once(
        replace_once(
            game_loop.read_text(),
            "mut last_drawn_map := 0\n",
            "mut last_drawn_map := 0\n\thost.psp_previous_window = none\n\tC.psp_perf_region(0)\n",
        ),
        "mut perf := GamePerf{enabled: !host.headless && os.getenv('ONESHOT_PERF_TRACE') == '1'}",
        "mut perf := GamePerf{enabled: C.psp_perf_enabled() != 0}",
    )
    source = replace_once(source, "\tids := s.loaded.event_ids.clone()",
        "\t// The event list is immutable after load; a map transfer replaces it.\n"
        "\tids := s.loaded.event_ids\n"
        "\tC.psp_actor_scan_begin(&s.world, ids.data, ids.len)\n"
        "\tdefer { C.psp_actor_scan_end() }")
    source = replace_once(source, "\tfor id in ids {\n\t\tmut actor :=",
                          "\tfor index, id in ids {\n\t\tmut actor :=")
    source = replace_once(source, "\t\t\t\ts.world.entities[id] = actor\n\t\t\t\ts.run_main(",
                          "\t\t\t\ts.world.entities[id] = actor\n"
                          "\t\t\t\tC.psp_actor_scan_end()\n\t\t\t\ts.run_main(")
    source = replace_once(source,
        "\t\ts.world.entities[id] = actor\n\t}\n\ts.world.player.entity.tick_character_aberration",
        "\t\ts.world.entities[id] = actor\n"
        "\t\tC.psp_actor_scan_refresh(index, &actor)\n\t}\n"
        "\tC.psp_actor_scan_end()\n\ts.world.player.entity.tick_character_aberration")
    source = replace_once(source, "fn (mut e Exporter) play_game(",
        "fn C.psp_log_game_memory(map_id int)\n"
        "fn C.psp_actor_scan_begin(world voidptr, ids voidptr, count int)\n"
        "fn C.psp_actor_scan_refresh(index int, actor voidptr)\n"
        "fn C.psp_actor_scan_end()\n\nfn (mut e Exporter) play_game(")
    source = replace_once(source, "\t\t\tif last_drawn_map != map_id {\n",
        "\t\t\tif last_drawn_map != map_id {\n"
        "\t\t\t\tif map_id in [1, 2, 188] { C.psp_log_game_memory(map_id) }\n")
    game_loop.write_text(replace_once(
        source,
        "perf.after_present(session.world.tilemap.map_id, host.assets)",
        "perf.after_present(session.world.tilemap.map_id, session.oneshot.window.maximized)",
    ))

    # Record the real GameClock sleep. The limiter stays a visible phase, not
    # part of update/draw work.
    boot = directory / "wme_boot.v"
    boot.write_text(replace_once(
        boot.read_text(),
        "\tif remaining > 0 {\n\t\ttime.sleep(remaining)\n\t} else if remaining < -time.second / 30 {",
        "\tif remaining > 0 {\n"
        "\t\tlimiter_start := time.new_stopwatch()\n"
        "\t\ttrace_started := C.psp_trace_begin()\n"
        "\t\ttime.sleep(remaining)\n"
        "\t\tC.psp_trace_end(trace_started, c'Game clock sleep')\n"
        "\t\tC.psp_perf_limiter(u64(limiter_start.elapsed().microseconds()))\n"
        "\t} else if remaining < -time.second / 30 {",
    ))

    # Boot loop frame boundaries.
    boot = directory / "wme_boot.v"
    source = boot.read_text()
    source = replace_once(source,
        "\t\tif before != boot.step {\n",
        "\t\tif before != boot.step {\n\t\t\thost.assets.psp_release_boot_logo(before)\n")
    source = replace_once(
        source,
        "\tfor !boot.complete() && !e.quit {\n\t\tsession.master_save.tick()\n",
        "\tfor !boot.complete() && !e.quit {\n"
        "\t\tif C.psp_perf_enabled() != 0 { C.psp_perf_begin_frame() }\n"
        "\t\tsession.master_save.tick()\n",
    )
    source = replace_once(
        source,
        "\t\thost.tick_song_fade()\n\t\tif !headless {\n\t\t\tif boot.show_os() {\n",
        "\t\thost.tick_song_fade()\n"
        "\t\tif C.psp_perf_enabled() != 0 { C.psp_perf_after_update() }\n"
        "\t\tif !headless {\n\t\t\tif boot.show_os() {\n",
    )
    source = replace_once(
        source,
        "\t\t\te.present()\n\t\t\thost.assets.trim_shaded()\n",
        "\t\t\tif C.psp_perf_enabled() != 0 { C.psp_perf_after_draw() }\n"
        "\t\t\te.present()\n"
        "\t\t\tif C.psp_perf_enabled() != 0 { C.psp_perf_after_present(0, 0) }\n"
        "\t\t\thost.assets.trim_shaded()\n",
    )
    boot.write_text(source)

    # Language-restart loop frame boundaries.
    restart = directory / "twm_restart.v"
    source = restart.read_text()
    source = replace_once(
        source,
        "fn (mut e Exporter) restart_wme_language(mut host WmeBootHost, mut s GameSession) ! {\n",
        "fn (mut e Exporter) restart_wme_language(mut host WmeBootHost, mut s GameSession) ! {\n"
        "\tC.psp_perf_region(4)\n",
    )
    source = replace_once(
        source,
        "\tfor !e.quit && !boot.complete() {\n\t\ts.master_save.tick()\n",
        "\tfor !e.quit && !boot.complete() {\n"
        "\t\tif C.psp_perf_enabled() != 0 { C.psp_perf_begin_frame() }\n"
        "\t\ts.master_save.tick()\n",
    )
    source = replace_once(
        source,
        "\t\thost.tick_song_fade()\n\t\te.draw_wme_boot(boot, mut host, s)!\n",
        "\t\thost.tick_song_fade()\n"
        "\t\tif C.psp_perf_enabled() != 0 { C.psp_perf_after_update() }\n"
        "\t\te.draw_wme_boot(boot, mut host, s)!\n",
    )
    source = replace_once(
        source,
        "\t\te.present()\n\t\thost.assets.trim_shaded()\n",
        "\t\tif C.psp_perf_enabled() != 0 { C.psp_perf_after_draw() }\n"
        "\t\te.present()\n"
        "\t\tif C.psp_perf_enabled() != 0 { C.psp_perf_after_present(0, 0) }\n"
        "\t\thost.assets.trim_shaded()\n",
    )
    source = replace_once(
        source,
        "\ts.logical = gamescript.LogicalInput{}\n\ts.sync_control_runtime()\n",
        "\ts.logical = gamescript.LogicalInput{}\n"
        "\ts.sync_control_runtime()\n"
        "\tC.psp_perf_region(1)\n",
    )
    restart.write_text(source)

    # Run the cache sweep after the frame is presented, when no pending GE
    # command can still reference an evicted texture.
    for path in directory.glob("*.v"):
        if path.name == "wme_boot.v":
            continue
        text = path.read_text()
        if "host.assets.trim_shaded()" in text:
            text = text.replace(
                "host.assets.trim_shaded()",
                "host.assets.trim_shaded()\n\t\t\thost.assets.psp_trim_textures()"
                "\n\t\t\tC.psp_gc_collect_under_pressure()",
            )
            path.write_text(text)

    # The original tutorial is drawn for a 640x480 desktop target at scale 2.
    # On PSP that makes the game font much heavier than the TWM text and lets
    # instruction lines run outside the visible panel.  Keep the PSP font
    # metric, but use the native tutorial layout scale.
    tutorial_view = directory / "game_tutorial.v"
    source = tutorial_view.read_text()
    source = source.replace("scale: 2", "scale: 1")
    source = replace_once(source,
        "\ts.dialog.special.feed(s.dialog.tutorial.text, s.saves.player_name, s.world.variables, metrics)",
        "\ttext := s.dialog.tutorial.text.replace('\\\\n', '\\n').replace('\\\\p', s.saves.player_name)\n"
        "\ts.dialog.special.lines = gamescript.wrap_special_text(text, 592, true, metrics).filter(it != '')\n"
        "\ts.dialog.special.start_line = 0")
    source = replace_once(
        source,
        "\t\tpos :=\n\t\t\tbox.tutorial_line_position(i, s.locale.current.lang_code, s.dialog.tutorial.keyboard)!.scale(2)",
        "\t\twidth := s.dialog.tutorial.metrics.line_width(line, i != 0, i != 0)\n"
        "\t\tpos := gamescript.Vec2{psp_instruction_x(width, i != 0 && box.right_aligned),\n"
        "\t\t\tpsp_instruction_y(i, box.lines.len, 44)}",
    )
    source = source.replace("glyph.w * 2, glyph.w * 2", "glyph.w, glyph.w")
    source = source.replace("glyph.w * 2", "glyph.w")
    source = source.replace("measure(run.text, .small, 2)", "measure(run.text, .small, 1)")
    source = replace_once(source,
        "\tdraw_game_texture(e.renderer, bg, SdlRect{0, 0, bg.w, bg.h}, SdlRect{0, 0, 640, 480},",
        "\t// The artwork includes the frame and emblem. Fade the game beneath it\n"
        "\t// in the same viewport without resizing the artwork for short pages.\n"
        "\tarea := gamescript.Rect{0, 0, game_canvas.x, game_canvas.y}\n"
        "\te.fill_twm_rect(area, core.Color{0, 0, 0, u8(128 * box.alpha)})\n"
        "\tdraw_game_texture(e.renderer, bg, SdlRect{0, 0, bg.w, bg.h}, SdlRect{area.x, area.y, area.w, area.h},")
    heading_start = source.index("\t\tif i == 0 {", source.index("fn (e Exporter) draw_game_tutorial"))
    heading_end = source.index("\t\tmut x := pos.x", heading_start)
    source = source[:heading_start] + (
        "\t\tif i == 0 {\n"
        "\t\t\tassets.fonts.draw(e.renderer, line, pos.x + 2, pos.y + 2, FontPaint{color: dark})\n"
        "\t\t\tassets.fonts.draw(e.renderer, line, pos.x, pos.y, FontPaint{color: white})\n"
        "\t\t\tcontinue\n"
        "\t\t}\n"
    ) + source[heading_end:]
    source = replace_once(source, "\torange := core.Color{251, 130, 0, alpha}\n", "")
    source = replace_once(
        source,
        "\t\t\t\ttextures := s.dialog.tutorial.metrics.glyphs[run.text] or { continue }\n"
        "\t\t\t\tfor glyph in textures {",
        "\t\t\t\tindex := input_glyph_tokens.index(run.text)\n"
        "\t\t\t\tif index < 0 { continue }\n"
        "\t\t\t\tfor path in s.dialog.tutorial.bindings[index].split('|') {\n"
        "\t\t\t\t\tglyph := assets.load(path)!",
    )
    source = replace_once(source, "\talpha := u8(255 * box.alpha * box.alpha)\n",
        "\talpha := u8(255 * box.alpha * box.alpha)\n"
        "\t// The artwork and dimming stay live. The text only changes on a layout,\n"
        "\t// theme, fade or animated-button frame change.\n"
        "\tkey := '${assets.language}/${assets.gamma}/${alpha}/${box.right_aligned}/${s.dialog.tutorial.keyboard}/${s.world.frame_count / 20}:"
        "${box.lines.join('\\n')}:${s.dialog.tutorial.bindings.join('|')}'\n"
        "\trecording := C.psp_sdl_ui_layer(e.renderer, 3, &char(key.str))\n"
        "\tif recording == 1 { return }\n"
        "\tmut complete := false\n"
        "\tdefer { if recording == 0 { C.psp_sdl_ui_layer_end(if complete { 1 } else { 0 }) } }\n")
    tutorial_end = source.rindex("\n}")
    source = source[:tutorial_end] + "\n\tcomplete = true" + source[tutorial_end:]
    tutorial_view.write_text(source)
    # Document wrapping is computed before drawing; use the same PSP metric so
    # enlarged lines still fit the fixed 450x232 window.
    document = directory / "twm_document.v"
    document.write_text(replace_once(
        document.read_text(),
        "return font.advance(glyph, character)",
        "return psp_font_metric(.small, font.advance(glyph, character))",
    ))

    desktop = directory / "wme_desktop.v"
    source = desktop.read_text()
    session = directory / "game_session.v"
    session.write_text(replace_once(
        session.read_text(), "\tdesktop_changed          bool\n",
        "\tdesktop_changed          bool\n\tpsp_desktop_retry_at u64\n",
    ))
    source = replace_once(
        source,
        "\t\ts.save_desktop(host.headless) or {\n\t\t\teprintln('TWM settings save: ${err}')",
        "\t\tnow := time.sys_mono_now()\n"
        "\t\tif now < s.psp_desktop_retry_at { return false }\n"
        "\t\ts.save_desktop(host.headless) or {\n"
        "\t\t\ts.psp_desktop_retry_at = now + u64(2 * time.second)\n"
        "\t\t\teprintln('TWM settings save: ${err}')",
    )
    start = source.index("fn (mut e Exporter) draw_desktop_frame(")
    end = source.index("fn (mut e Exporter) render_desktop_target(", start)
    # Compose directly to the PSP back buffer in the normal painter order.
    source = source[:start] + """fn (mut e Exporter) draw_desktop_frame(mut host WmeBootHost, s GameSession, game_frame GameTexture) ! {
\te.set_scene_gamma(mut host.assets, s.layout.gamma)
\te.render_desktop_target(mut host, s, game_frame)!
}

""" + source[end:]
    source = replace_once(
        source,
        "\te.draw_wme_desktop(mut host.assets, s, host.locale, s.windows.screen, game_frame)!",
        "\te.psp_draw_wallpaper(mut host, s)!\n"
        "\te.draw_wme_desktop(mut host.assets, s, host.locale, s.windows.screen, game_frame,"
        " host.psp_direct_window)!",
    )
    signature = (
        "fn (e Exporter) draw_wme_desktop(mut assets GameAssets, s GameSession,"
        " locale gamescript.LanguageManager, canvas gamescript.Vec2, game_frame GameTexture) ! {"
    )
    source = replace_once(source, signature, "fn psp_wallpaper_metadata(s GameSession) gamescript.WallpaperInfoSaveData {")
    source = replace_once(
        source,
        "\tmeta := s.world.wallpaper_override or { s.desktop.wallpapers[wallpaper] or { s.desktop.wallpapers['default'] } }\n",
        "\treturn s.world.wallpaper_override or { s.desktop.wallpapers[wallpaper] or { s.desktop.wallpapers['default'] } }\n"
        "}\n",
    )
    start = source.index("\tasset := 'the_world_machine/wallpaper/' + meta.image_file")
    end = source.index("\tif bg := state.background", start)
    source = source[:start] + (
        "\nfn (e Exporter) psp_draw_wallpaper_state(tex GameTexture, mode gamescript.WallpaperDisplayMode,"
        " canvas gamescript.Vec2, state gamescript.WallpaperDrawState) {\n"
    ) + source[end:]
    source = replace_once(source, "dst := if meta.mode == .stretch", "dst := if mode == .stretch")
    source = replace_once(source, "tex.texture, if meta.mode == .stretch",
                          "tex.texture, if mode == .stretch")
    direct_signature = signature.replace("game_frame GameTexture)", "game_frame GameTexture, direct ?SdlRect)")
    source = replace_once(source, "\tif s.twm_hide_ui { return }\n\ttheme := s.twm_theme()",
                          "}\n\n" + direct_signature + "\n\tif s.twm_hide_ui { return }\n\ttheme := s.twm_theme()")
    source = replace_once(source, "\t\t\tif game_frame.texture != 0 {",
        "\t\t\tif area := direct {\n"
        "\t\t\t\te.draw_twm_window_frame(mut assets, w, locale, theme, s.windows.tutorial)!\n"
        "\t\t\t\tC.psp_sdl_begin_game_window(e.renderer, &area, game_canvas.x, game_canvas.y)\n"
        "\t\t\t\te.draw_game(s, mut assets, GameTexture{}) or {\n"
        "\t\t\t\t\tC.psp_sdl_end_game_window()\n\t\t\t\t\treturn err\n\t\t\t\t}\n"
        "\t\t\t\tC.psp_sdl_end_game_window()\n"
        "\t\t\t} else if game_frame.texture != 0 {")
    source = replace_once(source,
        "\t\t\t\t\t255, C.SDL_BLENDMODE_NONE, 255)\n\t\t\t}\n\t\t\tif s.dialog.kind == 'modal'",
        "\t\t\t\t\t255, C.SDL_BLENDMODE_NONE, 255)\n"
        "\t\t\t\te.psp_draw_settings_overlay(assets.fonts, locale, s,\n"
        "\t\t\t\t\tSdlRect{p.x, p.y, w.content_size.x, w.content_size.y})\n"
        "\t\t\t}\n\t\t\tif s.dialog.kind == 'modal'")
    source = replace_once(
        source,
        "fn twm_window_button(window gamescript.TWMWindow, index int) gamescript.Rect {",
        "fn twm_window_button_hit(window gamescript.TWMWindow, index int) gamescript.Rect {\n"
        "\tp := window.position + window.button_position(index)\n"
        "\t// The analog pointer cannot reliably hit a 16 px target.\n"
        "\treturn gamescript.Rect{p.x - 4, p.y - 4, 24, 24}\n"
        "}\n\n"
        "fn twm_window_button(window gamescript.TWMWindow, index int) gamescript.Rect {",
    )
    source = replace_once(
        source,
        "if twm_window_button(w, i).is_vec2_in_rect(point) { return .clickable }",
        "if twm_window_button_hit(w, i).is_vec2_in_rect(point) { return .clickable }",
    )
    source = replace_once(
        source,
        "\t\t\tfor i, kind in w.buttons {\n"
        "\t\t\t\tif twm_window_button(w, i).is_vec2_in_rect(pointer.position)\n"
        "\t\t\t\t\t&& (kind != .close || s.windows.tutorial in [.close_window, .complete]) {\n"
        "\t\t\t\t\tbutton = kind\n"
        "\t\t\t\t\tbreak\n"
        "\t\t\t\t}\n"
        "\t\t\t}",
        "\t\t\tmut best := -1\n"
        "\t\t\tmut best_distance := 0\n"
        "\t\t\tfor i, kind in w.buttons {\n"
        "\t\t\t\tif kind == .close && s.windows.tutorial !in [.close_window, .complete] { continue }\n"
        "\t\t\t\tarea := twm_window_button_hit(w, i)\n"
        "\t\t\t\tif !area.is_vec2_in_rect(pointer.position) { continue }\n"
        "\t\t\t\t// Pick the nearest centre so padded boxes never steal a neighbour.\n"
        "\t\t\t\tcx, cy := area.x + area.w / 2, area.y + area.h / 2\n"
        "\t\t\t\tdistance := math.abs(pointer.position.x - cx) + math.abs(pointer.position.y - cy)\n"
        "\t\t\t\tif best < 0 || distance < best_distance {\n"
        "\t\t\t\t\tbest = i\n"
        "\t\t\t\t\tbest_distance = distance\n"
        "\t\t\t\t}\n"
        "\t\t\t}\n"
        "\t\t\tif best >= 0 { button = w.buttons[best] }",
    )
    desktop.write_text(source)

    tutorial = directory / "wme_tutorial.v"
    source = tutorial.read_text()
    source = replace_once(source, "\tmut area := hint.bounds()\n",
        "\tmut area := hint.bounds()\n"
        "\tarea.x = math.max(8, math.min(area.x, screen.x - area.w - 8))\n")
    source = replace_once(
        source,
        "fn (s GameSession) tutorial_target() gamescript.Vec2 {",
        "fn tutorial_button_index(window gamescript.TWMWindow, kind gamescript.TWMWindowButtonType) int {\n"
        "\tfor i, actual in window.buttons {\n"
        "\t\tif actual == kind { return i }\n"
        "\t}\n"
        "\treturn 0\n"
        "}\n\n"
        "fn (s GameSession) tutorial_target() gamescript.Vec2 {",
    )
    source = replace_once(
        source,
        ".minimize_window {\n\t\t\ttwm_window_button(front.window, 1).xy()\n\t\t}",
        ".minimize_window {\n\t\t\ttwm_window_button(front.window, tutorial_button_index(front.window, .minimize)).xy() + gamescript.Vec2{8, 8}\n\t\t}",
    )
    source = replace_once(
        source,
        ".close_window {\n\t\t\ttwm_window_button(front.window, 0).xy()\n\t\t}",
        ".close_window {\n\t\t\ttwm_window_button(front.window, tutorial_button_index(front.window, .close)).xy() + gamescript.Vec2{8, 8}\n\t\t}",
    )
    tutorial.write_text(source)

    # The TWM splash is authored in 60 Hz frames.  On real hardware the boot
    # loop can run well below 60 fps while textures are being loaded, which
    # stretched the logo reveal/fade to several times its intended length.
    # Advance boot time from the clock instead, and play the big logo twice as
    # fast so the splash does not overstay its welcome on the small panel.
    boot = directory / "wme_boot.v"
    source = boot.read_text()
    source = replace_once(
        source,
        "\tsession.load_controls(save_dir)\n",
        "\tsession.load_controls(save_dir)\n"
        "\tC.psp_perf_region(2)\n",
    )
    source = replace_once(
        source,
        "\tmut clock := GameClock{}\n"
        "\tmut ticks := 0\n",
        "\tmut clock := GameClock{}\n"
        "\tmut ticks := 0\n"
        "\tmut boot_watch := time.new_stopwatch()\n"
        "\tmut boot_last := i64(0)\n"
        "\tmut boot_frames := f64(0)\n",
    )
    source = replace_once(
        source,
        "\t\tsession.logical.tick(keys.logical_frame(false))\n"
        "\t\tcommands := boot.tick(gamescript.BootInput{\n",
        "\t\tsession.logical.tick(keys.logical_frame(false))\n"
        "\t\tnow := boot_watch.elapsed()\n"
        "\t\tdelta := now - boot_last\n"
        "\t\tboot_last = now\n"
        "\t\tspeed := if boot.step in [.big_logo_before_sound, .big_logo_after_sound,\n"
        "\t\t\t.twm_logo_fadeout] {\n"
        "\t\t\tf64(4)\n"
        "\t\t} else {\n"
        "\t\t\tf64(1)\n"
        "\t\t}\n"
        "\t\tboot_frames += f64(delta) * 60.0 * speed / f64(time.second)\n"
        "\t\tif boot_frames > 4.0 { boot_frames = 4.0 }\n"
        "\t\tmut boot_steps := int(boot_frames)\n"
        "\t\tboot_frames -= f64(boot_steps)\n"
        "\t\tif boot_steps < 1 { boot_steps = 1 }\n"
        "\t\tmut commands := []gamescript.BootCommand{}\n"
        "\t\tfor _ in 0 .. boot_steps {\n"
        "\t\t\tcommands << boot.tick(gamescript.BootInput{\n",
    )
    source = replace_once(
        source,
        "\t\t\tall_assets_ready: host.sound_index == host.sounds.len\n"
        "\t\t\t\t&& host.texture_index == host.texture_queue.len\n"
        "\t\t})!\n"
        "\t\tfor command in commands {\n",
        "\t\t\tall_assets_ready: host.sound_index == host.sounds.len\n"
        "\t\t\t\t&& host.texture_index == host.texture_queue.len\n"
        "\t\t\t})!\n"
        "\t\t}\n"
        "\t\tfor command in commands {\n",
    )
    boot.write_text(source)


    # These scopes build only from the PSP source copies. The C hooks compile
    # to empty inline functions in release, including the clock reads.
    for filename, scopes in {
        "game_view.v": (
            ("draw_game(", "OneShot content"),
            ("draw_game_map(", "Map"),
            ("draw_game_priority_row(", "Priority tiles"),
            ("draw_game_actor(", "Actor"),
            ("draw_game_dialog(", "OneShot dialog"),
        ),
        "game_effects.v": (("apply_game_picture(", "Picture event"),),
        "game_glitch.v": (("apply_game_glitch(", "Glitch submission"),),
        "game_special_transition.v": (("prepare_masked_transition(", "Prepare mosaic"),),
        "game_loop.v": (
            ("tick_game_map(", "Map update"),
            ("tick_runners(", "Event runners"),
        ),
        "wme_oneshot.v": (("psp_draw_oneshot_target(", "OneShot offscreen target"),),
        "wme_desktop.v": (
            ("render_desktop_target(", "TWM composition"),
            ("draw_wme_desktop(", "TWM desktop layers"),
            ("draw_twm_icons(", "TWM icons"),
            ("draw_twm_window_frame(", "TWM window frame"),
            ("draw_twm_taskbar(", "TWM taskbar"),
            ("draw_twm_cursor(", "TWM cursor"),
        ),
        "wme_tutorial.v": (("draw_twm_hint(", "TWM hint"),),
        "twm_toasts.v": (("draw_twm_toasts(", "TWM toasts"),),
        "wme_view.v": (("psp_draw_wallpaper(", "Wallpaper"),),
        "game_map.v": (("prepare_game_map(", "Prepare map"),),
        "main.v": (("make_texture(", "Texture upload"),),
    }.items():
        target = directory / filename
        text = target.read_text()
        for signature, label in scopes:
            at = next(line for line in text.splitlines()
                      if line.startswith(("fn ", "pub fn ")) and " " + signature in line)
            text = replace_once(text, at + "\n", at + "\n"
                "\ttrace_started := C.psp_trace_begin()\n"
                f"\tdefer {{ C.psp_trace_end(trace_started, c'{label}') }}\n")
        target.write_text(text)

    color = directory / "game_color.v"
    color.write_text(replace_once(color.read_text(), "\tassets.shade_misses++\n",
        "\tassets.shade_misses++\n"
        "\tshade_started := C.psp_trace_begin()\n"
        "\tdefer { C.psp_trace_end(shade_started, c'Shaded texture miss') }\n"))

    xnb = directory / "xnb.v"
    if xnb.exists():
        source = replace_once(xnb.read_text(),
            "\tb := os.read_bytes(path) or { return error('xnb read ${path}: ${err}') }\n",
            "\tread_started := C.psp_trace_begin()\n"
            "\tb := os.read_bytes(path) or {\n"
            "\t\tC.psp_trace_end(read_started, c'XNB read')\n"
            "\t\treturn error('xnb read ${path}: ${err}')\n\t}\n"
            "\tC.psp_trace_end(read_started, c'XNB read')\n"
            "\tdecode_started := C.psp_trace_begin()\n"
            "\tdefer { C.psp_trace_end(decode_started, c'XNB decode') }\n")
        xnb.write_text(source)

    source = game_loop.read_text()
    source = replace_once(source, "\tC.psp_actor_scan_begin(&s.world, ids.data, ids.len)\n",
                          "\tactors_started := C.psp_trace_begin()\n"
                          "\tC.psp_actor_scan_begin(&s.world, ids.data, ids.len)\n")
    source = replace_once(source, "\t\t\t\tif s.world.tilemap.map_id != map_id {\n\t\t\t\t\treturn",
                          "\t\t\t\tif s.world.tilemap.map_id != map_id {\n"
                          "\t\t\t\t\tC.psp_trace_end(actors_started, c'Actor updates and collisions')\n"
                          "\t\t\t\t\treturn")
    source = replace_once(source, "\ts.world.player.entity.tick_character_aberration",
                          "\tC.psp_trace_end(actors_started, c'Actor updates and collisions')\n"
                          "\ts.world.player.entity.tick_character_aberration")
    game_loop.write_text(source)

    source = game_view.read_text()
    source = replace_once(source, "\tif m.background != '' {",
                          "\tbackground_started := C.psp_trace_begin()\n\tif m.background != '' {")
    source = replace_once(source, "\tif m.map_id == 243 {",
                          "\tC.psp_trace_end(background_started, c'Ground tiles and background')\n"
                          "\tif m.map_id == 243 {")
    game_view.write_text(source)

    desktop = directory / "wme_desktop.v"
    source = desktop.read_text()
    source = replace_once(source, "import os\n", "import os\nimport strings\n")
    start = source.index("\tif full_gallery < 0 {\n\t\te.draw_twm_icons(")
    end = source.index("\tfor managed", start)
    source = source[:start] + """\tif full_gallery < 0 {
\t\te.psp_draw_desktop_icons(mut assets, s, locale, theme, if desktop_hover {
\t\t\tpointer
\t\t} else { gamescript.Vec2{-1, -1} })!
\t}
""" + source[end:]
    desktop_frame = "\t\t\t\te.draw_twm_window_frame(mut assets, w, locale, theme, s.windows.tutorial)!"
    source = source.replace(desktop_frame,
        "\t\t\t\te.psp_draw_oneshot_chrome(mut assets, w, locale, theme, s.windows.tutorial)!")
    source = replace_once(source,
        "\tbar := s.taskbar\n\te.fill_twm_rect(bar.area,",
        """\tbar := s.taskbar
\tbuttons := bar.buttons(s.windows)
\tnow := time.now().hhmm()
\tmut key := strings.new_builder(256)
\tkey.write_string(psp_ui_theme_key(assets, locale, theme))
\tkey.write_string('|${bar.area.x}:${bar.area.y}:${bar.area.w}:${bar.area.h}:${bar.minimize_all_position.x}:${bar.minimize_all_position.y}:${s.windows.unminimize_enabled()}:${now}')
\tminimize_pos := bar.minimize_all_position
\tminimize_hover := gamescript.Rect{minimize_pos.x, minimize_pos.y, 16, 16}.is_vec2_in_rect(assets.ui_pointer)
\tkey.write_string('|${minimize_hover}')
\tfor b in buttons {
\t\tkey.write_string('|${b.area.x}:${b.area.y}:${b.area.w}:${b.area.h}:${b.active}:${b.minimized}:${b.closed}:${b.title.len}:${b.title}:${b.icon.len}:${b.icon}')
\t}
\tcache_key := key.str()
\tcache := C.psp_sdl_ui_layer(e.renderer, 2, &char(cache_key.str))
\tif cache == 1 { return }
\tmut success := 0
\tdefer { if cache == 0 { C.psp_sdl_ui_layer_end(success) } }
\te.fill_twm_rect(bar.area,""")
    source = replace_once(source, "\tfor button in bar.buttons(s.windows) {",
                          "\tfor button in buttons {")
    source = replace_once(source, "\tp := bar.minimize_all_position\n\tnow := time.now().hhmm()\n",
                          "\tp := minimize_pos\n")
    source = replace_once(source,
        "\te.draw_twm_button(mut assets, kind, gamescript.Rect{p.x, p.y, 16, 16}, theme)!\n}",
        "\te.draw_twm_button(mut assets, kind, gamescript.Rect{p.x, p.y, 16, 16}, theme)!\n\tsuccess = 1\n}")
    source += """

fn psp_ui_theme_key(assets &GameAssets, locale gamescript.LanguageManager, theme gamescript.TwmTheme) string {
\tp, v, b := theme.primary, theme.primary_variant, theme.background
\treturn '${locale.current.lang_code}:${assets.gamma}:${assets.fonts.os_name}:${assets.fonts.os_scale}:${p.r}:${p.g}:${p.b}:${p.a}:${v.r}:${v.g}:${v.b}:${v.a}:${b.r}:${b.g}:${b.b}:${b.a}'
}

fn (e Exporter) psp_draw_desktop_icons(mut assets GameAssets, s &GameSession, locale gamescript.LanguageManager, theme gamescript.TwmTheme, pointer gamescript.Vec2) ! {
\tg := s.icons
\tstep := s.windows.tutorial
\tmut cache := -1
\tif step == .complete && !s.desktop.in_solstice && g.selected == ''
\t\t&& !g.entries.any(it.icon.is_theme() || it.icon.is_wallpaper()
\t\t\t|| it.icon.click_area(g.cell_position(it.cell)).is_vec2_in_rect(pointer)) {
\t\tmut key := strings.new_builder(256)
\t\tkey.write_string(psp_ui_theme_key(assets, locale, theme))
\t\tkey.write_string('|${g.row_start}:${g.visible_rows}')
\t\tfor entry in g.entries {
\t\t\tasset := entry.icon.asset
\t\t\tkey.write_string('|${entry.cell.x}:${entry.cell.y}:${asset.len}:${asset}')
\t\t\tfor i, line in entry.icon.lines {
\t\t\t\tif i >= entry.icon.text_areas.len { break }
\t\t\t\tr := entry.icon.text_areas[i]
\t\t\t\tkey.write_string(':${r.x}:${r.y}:${r.w}:${r.h}:${line.len}:${line}')
\t\t\t}
\t\t}
\t\tcache_key := key.str()
\t\tcache = C.psp_sdl_ui_layer(e.renderer, 0, &char(cache_key.str))
\t}
\tif cache == 1 { return }
\tmut success := 0
\tdefer { if cache == 0 { C.psp_sdl_ui_layer_end(success) } }
\te.draw_twm_icons(mut assets, g, gamescript.Vec2{}, locale, theme, step, pointer,
\t\ts.themes, s.desktop.in_solstice)!
\tsuccess = 1
}

fn (e Exporter) psp_draw_oneshot_chrome(mut assets GameAssets, w gamescript.TWMWindow, locale gamescript.LanguageManager, theme gamescript.TwmTheme, step gamescript.TutorialStep) ! {
\tif step != .complete {
\t\te.draw_twm_window_frame(mut assets, w, locale, theme, step)!
\t\treturn
\t}
\tr := w.bounds()
\tmut key := strings.new_builder(256)
\tkey.write_string(psp_ui_theme_key(assets, locale, theme))
\tkey.write_string('|${r.x}:${r.y}:${r.w}:${r.h}:${w.content_size.x}:${w.content_size.y}:${w.show_background}:${w.title_width()}:${w.title.len}:${w.title}:${w.icon.len}:${w.icon}')
\tfor i, button in w.buttons {
\t\tarea := twm_window_button(w, i)
\t\tkey.write_string('|${int(button)}:${area.x}:${area.y}:${area.w}:${area.h}:${area.is_vec2_in_rect(assets.ui_pointer)}')
\t}
\tcache_key := key.str()
\tcache := C.psp_sdl_ui_layer(e.renderer, 1, &char(cache_key.str))
\tif cache == 1 { return }
\tmut success := 0
\tdefer { if cache == 0 { C.psp_sdl_ui_layer_end(success) } }
\te.draw_twm_window_frame(mut assets, w, locale, theme, step)!
\tsuccess = 1
}
"""
    desktop.write_text(source)
    boot = directory / "wme_boot.v"
    boot.write_text(replace_once(boot.read_text(),
        "\t\tif assets.psp_texture_clock > used + 120 { victims << path }",
        "\t\tif assets.psp_texture_clock > used + 120 {\n"
        "\t\t\tif texture := assets.textures[path] {\n"
        "\t\t\t\tif C.psp_sdl_ui_uses_texture(texture.texture) != 0 { continue }\n"
        "\t\t\t}\n"
            "\t\t\tvictims << path\n\t\t}"))

    adapt_profile(directory)


if __name__ == "__main__":
    adapt(Path(sys.argv[1]))
