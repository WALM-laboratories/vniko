#include <pspkernel.h>
#include <pspdebug.h>
#include <pspiofilemgr.h>
#include <psppower.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "SDL2/SDL.h"
#include "psp_perf.h"
#include "psp_savedata.h"

PSP_MODULE_INFO("OneShotPSPBoot", 0, 1, 0);
PSP_MAIN_THREAD_ATTR(PSP_THREAD_ATTR_USER);
// Without this, newlib's crt0 falls back to a 16 KB main thread stack. The V
// runtime needs more than that for its very first frame (main() alone uses
// ~22 KB), so on a real PSP the thread died with a data abort before printing
// anything and the console went straight back to the XMB.
PSP_MAIN_THREAD_STACK_SIZE_KB(1024);
// ARK-5 may leave less contiguous user RAM in UMD mode than for a PBP.
PSP_HEAP_SIZE_KB(-1);
PSP_HEAP_THRESHOLD_SIZE_KB(512);

extern int oneshot_psp_main(int argc, char **argv);

#if PSP_BENCHMARK
#define DISC_SAVE_DIR "ms0:/PSP/SAVEDATA/OSHTBENCH"
#else
#define DISC_SAVE_DIR PSP_PROFILE_DIR
#endif
static int disc_boot;

int oneshot_psp_disc_boot(void)
{
    return disc_boot;
}

int oneshot_psp_sync_saves(void)
{
    return sceIoSync("ms0:", 0);
}

#if PSP_BENCHMARK
static int seed_savedata_file(const char *source, const char *path, const char *temp)
{
    SceIoStat stat;
    if (sceIoGetstat(path, &stat) >= 0)
        return 0;
    SceUID input = sceIoOpen(source, PSP_O_RDONLY, 0);
    if (input < 0)
        return input;
    SceUID output = sceIoOpen(temp, PSP_O_WRONLY | PSP_O_CREAT | PSP_O_TRUNC, 0777);
    int result = output;
    if (output >= 0) {
        char buffer[4096];
        int size;
        while ((size = sceIoRead(input, buffer, sizeof(buffer))) > 0) {
            if (sceIoWrite(output, buffer, size) != size) {
                size = -1;
                break;
            }
        }
        int closed = sceIoClose(output);
        result = size < 0 ? size : closed;
        if (result >= 0)
            result = oneshot_psp_sync_saves();
        if (result >= 0)
            result = sceIoRename(temp, path);
        if (result < 0)
            sceIoRemove(temp);
    }
    sceIoClose(input);
    return result;
}

static void seed_savedata_metadata(void)
{
    int icon = seed_savedata_file("disc0:/PSP_GAME/ICON0.PNG",
            DISC_SAVE_DIR "/ICON0.PNG", DISC_SAVE_DIR "/ICON0.seed.tmp");
    int sfo = seed_savedata_file("disc0:/PSP_GAME/USRDIR/SAVEDATA.SFO",
            DISC_SAVE_DIR "/PARAM.SFO", DISC_SAVE_DIR "/PARAM.seed.tmp");
    if (icon < 0 || sfo < 0)
        printf("boot: XMB savedata metadata failed: icon=%08x sfo=%08x\n", icon, sfo);
}
#endif

static int exit_callback(int count, int arg, void *common)
{
    (void)count;
    (void)arg;
    (void)common;
    psp_sdl_request_quit();
    return 0;
}

// PSP control layout: the analog nub moves the mouse cursor, the D-pad moves
// Niko, Cross is confirm/click, Circle cancels, Square runs, Triangle opens
// the inventory, Start opens the main menu and L mashes text. The game only
// reads a saved mapping, so seed one on the first launch of this build.
static const char psp_controls[] =
    "{\"gamepad\":{\"ok\":\"a\",\"cancel\":\"b\",\"mash_text\":\"left_trigger\","
    "\"main_menu\":\"start\",\"inventory\":\"y\",\"left\":\"dpad_left\","
    "\"up\":\"dpad_up\",\"right\":\"dpad_right\",\"down\":\"dpad_down\","
    "\"run\":\"x\",\"mouse_button\":\"a\",\"move_mouse\":\"left_stick\","
    "\"move\":\"right_stick\"},"
    "\"keyboard\":{\"ok\":\"z\",\"cancel\":\"x\",\"mash_text\":\"c\","
    "\"main_menu\":\"a\",\"inventory\":\"s\",\"left\":\"left\",\"up\":\"up\","
    "\"right\":\"right\",\"down\":\"down\",\"run\":\"left_shift\","
    "\"fullscreen\":\"f\"},"
    "\"move_deadzone\":10,\"mouse_deadzone\":10,\"mouse_speed\":5}";

static void seed_psp_controls(const char *save_dir)
{
    char marker_path[128];
    char mapping_path[128];
    char legacy_path[128];
    snprintf(marker_path, sizeof(marker_path), "%s/psp_controls_v1", save_dir);
    snprintf(mapping_path, sizeof(mapping_path), "%s/input_mapping_v.json", save_dir);
    snprintf(legacy_path, sizeof(legacy_path), "%s/input_mapping.dat", save_dir);
    SceIoStat st;
    if (sceIoGetstat(mapping_path, &st) >= 0 || sceIoGetstat(legacy_path, &st) >= 0) return;
    SceUID marker = sceIoOpen(marker_path, PSP_O_RDONLY, 0);
    if (marker >= 0) {
        sceIoClose(marker);
        return;
    }
    SceUID file = sceIoOpen(mapping_path,
            PSP_O_WRONLY | PSP_O_CREAT | PSP_O_EXCL, 0777);
    if (file >= 0) {
        sceIoWrite(file, psp_controls, sizeof(psp_controls) - 1);
        sceIoClose(file);
    }
    marker = sceIoOpen(marker_path,
            PSP_O_WRONLY | PSP_O_CREAT | PSP_O_TRUNC, 0777);
    if (marker >= 0) {
        sceIoClose(marker);
    }
}

static void log_process_exit(void)
{
    printf("boot: process exit\n");
}

static int callback_thread(SceSize args, void *argp)
{
    (void)args;
    (void)argp;
    SceUID callback = sceKernelCreateCallback("OneShot exit", exit_callback, NULL);
    if (callback >= 0 && sceKernelRegisterExitCallback(callback) >= 0) {
        sceKernelSleepThreadCB();
    }
    return 0;
}

int main(int argc, char **argv)
{
    disc_boot = argc > 0 && argv[0] && strncmp(argv[0], "disc0:", 6) == 0;
    char *save_dir = disc_boot ? DISC_SAVE_DIR : "save";
    const char *log_path = disc_boot ? DISC_SAVE_DIR "/boot.log" : "boot.log";

    SceUID thread = sceKernelCreateThread("OneShot exit thread", callback_thread,
            0x11, 0x1000, PSP_THREAD_ATTR_USER, NULL);
    if (thread >= 0) {
        sceKernelStartThread(thread, 0, NULL);
    }

    if (disc_boot) {
#if PSP_BENCHMARK
        sceIoMkdir("ms0:/PSP/SAVEDATA", 0777);
#endif
        sceIoMkdir(save_dir, 0777);
        SceIoStat st;
        while (sceIoGetstat(save_dir, &st) < 0 || !FIO_S_ISDIR(st.st_mode)) {
            if (psp_slot_question("Нет доступа к Memory Stick. Повторить?", 0, 0) != 1) return 1;
            sceIoMkdir(save_dir, 0777);
        }
    }
    if (!freopen(log_path, "w", stdout)) {
        pspDebugScreenInit();
        pspDebugScreenPrintf("cannot write %s\n", log_path);
        sceKernelDelayThread(3000000);
        return 1;
    }
    setvbuf(stdout, NULL, _IONBF, 0);
    // V prints unhandled errors and panics on stderr. Point it at the same
    // unbuffered stream, otherwise a failure on the console only shows up as
    // a silent return to the XMB.
    stderr = stdout;
    atexit(log_process_exit);

    if (!disc_boot) {
        sceIoMkdir(save_dir, 0777);
    }
#if PSP_BENCHMARK
    if (disc_boot)
        seed_savedata_metadata();
#endif
    if (!psp_slot_active()) seed_psp_controls(save_dir);
#if PSP_PERF
    if (scePowerSetClockFrequency(333, 333, 166) < 0) {
        printf("boot: clock request failed\n");
    }
#endif
    psp_perf_set_save_dir(save_dir);
    psp_perf_init();
#if PSP_PERF
    printf("boot: perf=1 cpu=%d bus=%d requested_pll=333/333/166\n",
            scePowerGetCpuClockFrequency(), scePowerGetBusClockFrequency());
#else
    printf("boot: perf=0 cpu=%d bus=%d requested_pll=none\n",
            scePowerGetCpuClockFrequency(), scePowerGetBusClockFrequency());
#endif
    printf("boot: ram total_free=%u KiB max_block=%u KiB\n",
            (unsigned)(sceKernelTotalFreeMemSize() / 1024),
            (unsigned)(sceKernelMaxFreeMemSize() / 1024));
    char *args[] = {disc_boot ? "EBOOT.BIN" : "EBOOT.PBP", "--save-dir", save_dir, NULL};
    printf("boot: enter game main disc=%d profile=%s\n", disc_boot, save_dir);
    fflush(stdout);
    int status = oneshot_psp_main(3, args);
    psp_perf_shutdown();
    printf("boot: exit status=%d\n", status);
    return status;
}
