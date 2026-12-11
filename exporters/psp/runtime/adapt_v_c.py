"""Adapt bundled V 0.5.2 generated C and BDWGC for PSPDEV's newlib."""

import re
import sys
from pathlib import Path


def replace_once(source, old, new):
    if source.count(old) != 1:
        raise ValueError(f"unexpected bundled V output: {old}")
    return source.replace(old, new, 1)


def replace_pattern_once(source, pattern, new, name):
    source, count = re.subn(pattern, new, source, flags=re.MULTILINE | re.DOTALL)
    if count != 1:
        raise ValueError(f"unexpected bundled V output: {name}")
    return source


def adapt_actor_collision_scan(source):
    # The candidate loop only reads the entity map; append operations use a
    # separate obstacle array. Keep the map lookup's pointer until the end of
    # this iteration instead of materializing V's optional Entity copy.
    def borrow_entity(match):
        body = match[0]
        loop = re.search(r"^\tfor \(int (\w+) = 0; \1 < ids\.len; \+\+\1\) \{$", body, re.M)
        if not loop:
            raise ValueError("unexpected bundled V output: actor collision candidate loop")
        index = loop[1]
        body = body[:loop.start()] + (
            "\tconst bool scan_cached = bounds.h == 4096 && psp_actor_scan_matches(w, ids.data, ids.len);\n"
            "\tPspActorCandidates candidates;\n"
            "\tif (scan_cached) candidates = psp_actor_scan_rows(bounds);\n"
            f"\tfor (int {index} = scan_cached ? psp_actor_scan_next(&candidates) : 0; {index} < ids.len;\n"
            f"\t     {index} = scan_cached ? psp_actor_scan_next(&candidates) : {index} + 1) {{"
            + body[loop.end():]
        )
        pattern = (
            r"^(\t\tcore__gamescript__Entity\* (\w+) = [^\n]+builtin__map_get_check[^\n]+;\n)"
            r"\t\t_option_core__gamescript__Entity (\w+) = \{0\};\n"
            r".*?^\t\tcore__gamescript__Entity other = \(\*\(core__gamescript__Entity\*\)\3\.data\);\n"
            r"(?P<filter>\t\tif \(!other\.never_hash[^\n]+\n.*?^\t\t\}\n)"
        )

        def direct_lookup(scan):
            pointer = scan[2]
            conditions = replace_once(
                scan["filter"],
                "core__gamescript__Rect_touches(bounds, core__gamescript__Entity_collision_rect(other))",
                f"psp_actor_candidate_touches(bounds, {pointer})",
            ).replace("other.", f"{pointer}->")
            return (
                f"\t\tif (scan_cached && !psp_actor_scan_touches({index}, bounds)) {{ continue; }}\n"
                f"{scan[1]}\t\tif (!{pointer}) {{ continue; }}\n{conditions}"
            )

        return replace_pattern_once(body, pattern, direct_lookup, "actor collision candidate lookup")

    return replace_pattern_once(
        source, r"^_result_void core__gamescript__GameWorld_resolve_actor_collisions\([^\n]+\) \{\n.*?^\}\n",
        borrow_entity, "actor collision resolver",
    )


def adapt_actor_collision_cache(source):
    resolver = "_result_void core__gamescript__GameWorld_resolve_actor_collisions("
    definition = re.search(rf"^{re.escape(resolver)}[^\n]+ \{{$", source, re.M)
    if not definition:
        raise ValueError("unexpected bundled V output: actor collision cache location")
    cache = r"""
enum { PSP_ACTOR_SCAN_LIMIT = 768, PSP_ACTOR_ROWS = 64, PSP_ACTOR_WORDS = PSP_ACTOR_SCAN_LIMIT / 32 };
typedef struct {
    int left, top, right, bottom;
    bool eligible;
} PspActorObstacle;

/* The exporter scopes this snapshot to its actor pass and discards it
   before executing a script that could change other actors or the map. */
static struct {
    const void *world, *ids;
    int count;
    PspActorObstacle obstacles[PSP_ACTOR_SCAN_LIMIT];
    uint32_t rows[PSP_ACTOR_ROWS][PSP_ACTOR_WORDS];
} psp_actor_scan;

static inline unsigned psp_actor_row(uint32_t y)
{
    /* Hash world tile rows. Aliases only add candidates; the exact test
       still rejects their nonintersecting bounds. */
    return (y >> 12) & (PSP_ACTOR_ROWS - 1);
}

static void psp_actor_scan_store(int index, const core__gamescript__Entity *actor)
{
    PspActorObstacle *entry = &psp_actor_scan.obstacles[index];
    uint32_t bit = 1u << (index % 32);
    if (entry->eligible)
        psp_actor_scan.rows[psp_actor_row(entry->top)][index / 32] &= ~bit;
    entry->eligible = actor && actor->state.active && !actor->never_hash &&
                      !actor->state.ignore_npc_collision;
    if (!entry->eligible)
        return;
    core__gamescript__Rect rect = psp_actor_collision_rect(actor);
    entry->left = rect.x;
    entry->top = rect.y;
    entry->right = rect.x + rect.w;
    entry->bottom = rect.y + rect.h;
    psp_actor_scan.rows[psp_actor_row(entry->top)][index / 32] |= bit;
}

void psp_actor_scan_end(void)
{
    psp_actor_scan.world = NULL;
    psp_actor_scan.ids = NULL;
}

void psp_actor_scan_begin(void *world, void *ids, int count)
{
    psp_actor_scan_end();
    core__gamescript__GameWorld *w = world;
    map *entities = &w->entities;
    if (count < 32 || count > PSP_ACTOR_SCAN_LIMIT ||
        entities->key_values.len > PSP_ACTOR_SCAN_LIMIT)
        return;
    memset(psp_actor_scan.rows, 0, sizeof(psp_actor_scan.rows));
    bool seen[PSP_ACTOR_SCAN_LIMIT] = {false};
    for (int i = 0; i < count; ++i) {
        int id = ((const int *)ids)[i];
        const core__gamescript__Entity *actor = builtin__map_get_check(entities, &id);
        if (actor) {
            size_t slot = ((const unsigned char *)actor - entities->key_values.values) /
                          sizeof(*actor);
            if (slot >= PSP_ACTOR_SCAN_LIMIT || seen[slot])
                return; /* Multiple entries for one entity need the original scan. */
            seen[slot] = true;
        }
        psp_actor_scan_store(i, actor);
    }
    psp_actor_scan.world = world;
    psp_actor_scan.ids = ids;
    psp_actor_scan.count = count;
}

void psp_actor_scan_refresh(int index, void *actor)
{
    if (psp_actor_scan.world)
        psp_actor_scan_store(index, actor);
}

static inline bool psp_actor_scan_matches(const void *world, const void *ids, int count)
{
    return psp_actor_scan.world == world && psp_actor_scan.ids == ids &&
           psp_actor_scan.count == count;
}

static inline bool psp_actor_scan_touches(int index, core__gamescript__Rect bounds)
{
    const PspActorObstacle *entry = &psp_actor_scan.obstacles[index];
    return entry->eligible && entry->top <= bounds.y + bounds.h && entry->bottom >= bounds.y &&
           entry->left <= bounds.x + bounds.w && entry->right >= bounds.x;
}

typedef struct {
    const uint32_t *row[3];
    int word, words;
    uint32_t bits;
} PspActorCandidates;

static inline PspActorCandidates psp_actor_scan_rows(core__gamescript__Rect bounds)
{
    /* NPC height is 4096 fixed-point units. Inclusive vertical overlap
       places the obstacle's top in exactly three consecutive tile rows. */
    unsigned row = psp_actor_row((uint32_t)bounds.y - 4096u);
    PspActorCandidates result = {
        .row = {psp_actor_scan.rows[row],
                psp_actor_scan.rows[(row + 1) & (PSP_ACTOR_ROWS - 1)],
                psp_actor_scan.rows[(row + 2) & (PSP_ACTOR_ROWS - 1)]},
        .words = (psp_actor_scan.count + 31) / 32
    };
    return result;
}

static inline int psp_actor_scan_next(PspActorCandidates *candidates)
{
    while (!candidates->bits) {
        int word = candidates->word;
        if (word == candidates->words)
            return psp_actor_scan.count;
        candidates->bits = candidates->row[0][word] | candidates->row[1][word] |
                           candidates->row[2][word];
        candidates->word++;
    }
    int index = (candidates->word - 1) * 32 + __builtin_ctz(candidates->bits);
    candidates->bits &= candidates->bits - 1;
    return index;
}

"""
    return source[:definition.start()] + cache + source[definition.start():]


def adapt_actor_collision_rect(source):
    name = "core__gamescript__Entity"
    local = f"{name}_local_collision"
    rect = f"{name}_collision_rect"
    # Preserve V's Unicode fallback. Ordinary ASCII NPC names need neither
    # a managed lowercase string nor a by-value Entity copy in this scan.
    fast_match = """static bool psp_is_minecart(string name)
{
    const char key[] = "!minecart";
    if (name.len == sizeof(key) - 1) {
        size_t i = 0;
        for (; i < sizeof(key) - 1; ++i) {
            unsigned ch = name.str[i];
            if (ch >= 'A' && ch <= 'Z')
                ch += 'a' - 'A';
            if (ch != (unsigned char)key[i])
                break;
        }
        if (i == sizeof(key) - 1)
            return true;
    }
    if (builtin__string_is_pure_ascii(name))
        return false;
    return builtin__string__eq(builtin__string_to_lower(name), _S("!minecart"));
}
"""
    source = replace_once(
        source,
        f"VV_LOC core__gamescript__Rect {local}({name} e) {{\n"
        '\treturn (builtin__string__eq(builtin__string_to_lower(e.event.name), _S("!minecart"))',
        fast_match + f"static inline core__gamescript__Rect psp_actor_local_collision(const {name}* e) {{\n"
        "\treturn (psp_is_minecart(e->event.name)",
    )

    def pointer_rect(match):
        body = match[1].replace(f"{local}(e)", "psp_actor_local_collision(e)").replace("e.state.", "e->state.")
        return (
            f"VV_LOC core__gamescript__Rect {local}({name} e) {{\n"
            "\treturn psp_actor_local_collision(&e);\n}\n"
            f"static inline core__gamescript__Rect psp_actor_collision_rect(const {name}* e) {{\n"
            f"{body}}}\n"
            f"static inline bool psp_actor_candidate_touches(core__gamescript__Rect bounds, const {name}* e) {{\n"
            "    /* The minecart has the same height and extends eight pixels on each side.\n"
            "       Only the band where the two widths disagree needs a name check. */\n"
            "    int64_t x = e->state.pos.x, y = e->state.pos.y;\n"
            "    int64_t left = (int64_t)bounds.x - 2048;\n"
            "    int64_t right = (int64_t)bounds.x + bounds.w + 2048;\n"
            "    if (y < (int64_t)bounds.y - 2048 || y > (int64_t)bounds.y + bounds.h + 2048)\n"
            "        return false;\n"
            "    if (x >= left && x <= right)\n"
            "        return true;\n"
            "    return x >= left - 2048 && x <= right + 2048 && psp_is_minecart(e->event.name);\n"
            "}\n"
            f"VV_LOC core__gamescript__Rect {rect}({name} e) {{\n"
            "\treturn psp_actor_collision_rect(&e);\n}\n"
        )

    return replace_pattern_once(
        source, rf"^VV_LOC core__gamescript__Rect {rect}\({name} e\) \{{\n(.*?)^\}}\n",
        pointer_rect, "actor collision bounds",
    )


def adapt_runtime(source, boot=False):
    # These headers are emitted for desktop-only routines. A call to an
    # unsupported routine that survives linker dead stripping is still an error.
    absent = ("sys/ioctl.h", "sys/mman.h", "sys/ptrace.h",
              "sys/timerfd.h", "sys/utsname.h", "termios.h")
    headers = "|".join(map(re.escape, absent))
    source = re.sub(
        rf"^#(?:include <(?:{headers})>|error VERROR_MESSAGE Header file <(?:{headers})>.*)\n",
        "", source, flags=re.MULTILINE,
    )
    source = replace_once(source, "#define _S(s)", "#include <ctype.h>\n#undef _S\n#define _S(s)")
    source = replace_once(
        source, "#elif defined(__vinix__)\ntypedef struct __file FILE;",
        "#elif defined(__PSP__)\n#include <stdio.h>\n"
        "#undef feof\n#undef ferror\n#undef clearerr\n"
        "#elif defined(__vinix__)\ntypedef struct __file FILE;",
    )
    # This preview only uses monotonic timing. Newlib has no tm_gmtoff.
    source = replace_pattern_once(
        source,
        r"^time__Time time__Time_local\(time__Time t\) \{\n.*?^\}\n",
        "time__Time time__Time_local(time__Time t) {\n\treturn t;\n}\n",
        "Time.local",
    )
    # newlib on the PSP does not provide nanosleep. V's sleep uses it for
    # the 60 Hz game clock, so route the same duration through the kernel.
    # newlib's getcwd reports "/" even for a Memory Stick EBOOT. The
    # disc boot instead needs an explicit root on the read-only UMD.
    workdir = "\treturn _S(\".\");\n"
    if boot:
        source = adapt_actor_collision_scan(adapt_actor_collision_cache(adapt_actor_collision_rect(source)))
        workdir = ("\tif (oneshot_psp_disc_boot()) return _S(\"disc0:/PSP_GAME/USRDIR\");\n"
                   + workdir)
        source = replace_once(source, ".read_only_profile = save_arg >= 0,",
                              ".read_only_profile = PSP_BENCHMARK || (save_arg >= 0 && !oneshot_psp_disc_boot()),")
        # language.dat is a plain language code, not a JSON profile file.
        source = replace_once(
            source, '.file_name = _S("language.dat"),.data = l.current.lang_code,.backups_enabled = true,',
            '.file_name = _S("language.dat"),.data = l.current.lang_code,.backups_enabled = false,',
        )
        # The PSP flushes the entire Memory Stick. Its newlib cannot open
        # a directory as a regular file for the Linux-style fsync step.
        source = replace_once(
            source, "VV_LOC _result_void main__sync_profile_path(string path) {\n",
            "VV_LOC _result_void main__sync_profile_path(string path) {\n"
            "\tif (oneshot_psp_disc_boot()) {\n"
            "\t\tif (oneshot_psp_sync_saves() < 0) {\n"
            '\t\t\treturn (_result_void){.is_error = true, .err = builtin___v_error(_S("Memory Stick sync failed"))};\n'
            "\t\t}\n"
            "\t\treturn (_result_void){0};\n"
            "\t}\n",
        )
        source = ('#include "game_audio_psp.h"\n'
                  '#include "psp_perf.h"\n'
                  "extern int oneshot_psp_disc_boot(void);\n"
                  "extern int oneshot_psp_sync_saves(void);\n" + source)
    source = replace_pattern_once(
        source,
        r"^string os__getwd\(void\) \{\n.*?^\}\n",
        "string os__getwd(void) {\n" + workdir + "}\n",
        "os.getwd",
    )
    # V writes eprintln output straight to fd 2, which the PSP host does
    # not redirect when reopening the log. Keep all diagnostics in the
    # same log by sending them to stdout instead.
    source = source.replace("builtin___writeln_to_fd(2, s);", "builtin___writeln_to_fd(1, s);")
    source = source.replace("builtin___write_buf_to_fd(2, s.str, s.len);", "builtin___write_buf_to_fd(1, s.str, s.len);")
    source = replace_pattern_once(
        source,
        r"^void time__sleep\(time__Duration duration\) \{\n.*?^\}\n",
        "void time__sleep(time__Duration duration) {\n"
        "\tif (duration > 0) {\n"
        "\t\ti64 microseconds = duration / 1000;\n"
        "\t\tif (microseconds > 1000000) microseconds = 1000000;\n"
        "\t\tsceKernelDelayThread((unsigned int)microseconds);\n"
        "\t}\n"
        "}\n",
        "Time.sleep",
    )
    # The PSP font metric is 1.6x, so the default 12 px icon label pitch
    # would make the two wrapped lines overlap. 15 px still fits the
    # 84x72 desktop cell (labels start at y=36).
    source = replace_once(
        source,
        ".y = 36 + i * 12,.w = w + 2,.h = 12,",
        ".y = 36 + i * 15,.w = w + 2,.h = 15,",
    )
    source = replace_once(
        source,
        "f->text_height = (lines.len > 1 ? (24) : (12));",
        "f->text_height = (lines.len > 1 ? (30) : (15));",
    )
    # The boot canvas keeps the GNU/Linux 720-line base. The PSP splash is
    # composited at screen resolution in runtime/wme_splash_psp.v, so the boot
    # canvas no longer needs to shrink to save staging memory. Keeping 720
    # makes every logo and the BIOS console scale exactly like the desktop
    # build (FutureCat is a full-height 766x720 logo and was clipped at 360).
    # The boot console preloads every TWM system texture, which costs far more
    # main memory than the PSP has left after the boot assets. The desktop
    # already loads textures lazily, so only advance the preload cursor.
    source = replace_pattern_once(
        source,
        r"case core__gamescript__BootCommandKind__load_next_texture: \{\n.*?\n\t\t\}\n",
        "case core__gamescript__BootCommandKind__load_next_texture: {\n"
        "\t\t\t// PSP: load TWM system textures lazily on the desktop.\n"
        "\t\t\thost->texture_index++;\n"
        "\t\t\tbreak;\n"
        "\t\t}\n",
        "boot texture preload",
    )
    # The desktop normally renders into a 2x target and then scales it to the
    # window. A 1280x720 target costs a quarter of the PSP's 2 MB EDRAM, and
    # sampling it after rendering produced a black screen in PPSSPP. Draw the
    # desktop directly to the display instead; the 640x360 logical desktop is
    # letterboxed onto the 480x272 screen by the SDL shim.
    source = replace_pattern_once(
        source,
        r"VV_LOC _result_void main__Exporter_draw_desktop_frame\(main__Exporter\* e, main__WmeBootHost\* host, main__GameSession s, main__GameTexture game_frame\) \{\n.*?\nVV_LOC _result_void main__Exporter_render_desktop_target",
        "VV_LOC _result_void main__Exporter_draw_desktop_frame(main__Exporter* e, main__WmeBootHost* host, main__GameSession s, main__GameTexture game_frame) {\n"
        "\tmain__Exporter_set_scene_gamma(e, (voidptr)&host->assets, s.layout.gamma);\n"
        "\treturn main__Exporter_render_desktop_target(e, host, s, game_frame);\n"
        "}\n"
        "VV_LOC _result_void main__Exporter_render_desktop_target",
        "desktop target bypass",
    )
    # Newlib's struct tm has no tm_gmtoff. The PSP build treats local time
    # as UTC; this is enough for the game clock and save timestamps.
    source = source.replace(",.tm_gmtoff = 0,", ",")
    source = source.replace("loc_tm.tm_gmtoff", "0")
    if ".tm_gmtoff" in source:
        raise ValueError("unsupported newlib struct tm initializer")

    # The PSP collector supplies its own static roots, independent of Linux
    # debugger support that V may select during generation on the build host.
    for name, fallback in (("prepare_for_debugger_init", "\treturn false;\n"),
                           ("restore_roots_after_debugger_init", "\t(void)use_manual_roots;\n")):
        source = replace_pattern_once(
            source,
            rf"^(VV_LOC \w+ builtin__gc_{name}\([^\n]*\) \{{\n)(.*?)(^\}}\n)",
            rf"\1#if defined(__linux__)\n\2#else\n{fallback}#endif\n\3",
            f"GC {name}",
        )

    # Allow parsing V's unused Unix closure allocator. No PSP mmap fallback
    # is provided: the no-closures build must dead-strip the allocator.
    return """#include <stddef.h>
#include <time.h>
#include <pspthreadman.h>
#define PROT_READ 1
#define PROT_WRITE 2
#define PROT_EXEC 4
#define MAP_ANONYMOUS 1
#define MAP_PRIVATE 2
#define MAP_FAILED ((void *)-1)
extern void *mmap(void *, size_t, int, int, int, long);
extern int mprotect(void *, size_t, int);
""" + source


def adapt_gc(source):
    # BDWGC otherwise assumes that unknown non-Linux MIPS targets are IRIX.
    return replace_once(
        source,
        "&& !defined(__TANDEM) && !defined(ANY_BSD) && !defined(LINUX)",
        "&& !defined(__TANDEM) && !defined(ANY_BSD) && !defined(LINUX) && !defined(__PSP__)",
    )


if __name__ == "__main__":
    mode, input_path, output_path = sys.argv[1:]
    adapter = {"runtime": adapt_runtime, "boot": lambda source: adapt_runtime(source, boot=True),
               "gc": adapt_gc}[mode]
    Path(output_path).write_text(adapter(Path(input_path).read_text()))
