#include "psp_savedata.h"
#include "profile_archive.h"
#include "psp_render.h"
#include "SDL2/SDL.h"
#include <pspkernel.h>
#include <pspctrl.h>
#include <psputility.h>
#include <errno.h>
#include <stdlib.h>
#include <string.h>

#define DATA_PATH PSP_SLOT_DIR "/DATA.BIN"
#ifndef PSP_CARD_MEDIA_ROOT
#define PSP_CARD_MEDIA_ROOT "disc0:/PSP_GAME"
#endif
extern int oneshot_psp_disc_boot(void);

int psp_slot_active(void) { return !PSP_BENCHMARK && oneshot_psp_disc_boot(); }
const char *psp_slot_directory(void) { return PSP_SLOT_DIR; }

int psp_slot_capacity(void)
{
    SceIoStat st;
    int rc = sceIoGetstat(DATA_PATH, &st);
    if ((unsigned)rc == 0x80010002) return 1;  /* Still run AUTOLOAD on first start. */
    if (rc < 0) return rc;
    if (!FIO_S_ISREG(st.st_mode) || st.st_size <= 0 || st.st_size > 2097152 + 16) return -EFBIG;
    return (int)st.st_size;
}

static void dialog_common(pspUtilityDialogCommon *base, unsigned size)
{
    base->size = size;
    base->graphicsThread = 0x11;
    base->accessThread = 0x13;
    base->fontThread = 0x12;
    base->soundThread = 0x10;
    sceUtilityGetSystemParamInt(PSP_SYSTEMPARAM_ID_INT_LANGUAGE, &base->language);
    sceUtilityGetSystemParamInt(PSP_SYSTEMPARAM_ID_INT_BUTTON_SWAP, &base->buttonSwap);
}

static int run_savedata(SceUtilitySavedataParam *p)
{
    dialog_common(&p->base, sizeof(*p));
    strcpy(p->gameName, PSP_SAVE_ID);
    strcpy(p->fileName, "DATA.BIN");
    int rc = sceUtilitySavedataInitStart(p);
    if (rc < 0) return rc;
    int closing = 0;
    for (;;) {
        int status = sceUtilitySavedataGetStatus();
        if (status == PSP_UTILITY_DIALOG_VISIBLE) sceUtilitySavedataUpdate(1);
        else if (status == PSP_UTILITY_DIALOG_QUIT && !closing) {
            rc = sceUtilitySavedataShutdownStart();
            closing = rc >= 0;
        } else if (status == PSP_UTILITY_DIALOG_NONE) return p->base.result;
        /* Keep firmware-owned buffers alive until shutdown, including after PS. */
        sceKernelDelayThreadCB(16000);
    }
}

int psp_slot_load(void *dst, unsigned capacity, unsigned *used)
{
    SceUtilitySavedataParam p = {0};
    p.mode = PSP_UTILITY_SAVEDATA_AUTOLOAD;
    p.dataBuf = dst;
    p.dataBufSize = capacity;
    int rc = run_savedata(&p);
    /* AUTOLOAD can report either no save data or a missing file in a legacy card. */
    if (((unsigned)rc == 0x80110307u || (unsigned)rc == 0x80110309u) &&
            psp_profile_kind(DATA_PATH) == 0 &&
            psp_profile_kind("ms0:/PSP") == 2) return 1;
    if (rc != 0) return rc;
    if (!p.dataSize || p.dataSize > capacity) return -EIO;
    *used = p.dataSize;
    return 0;
}

typedef struct {
    const char *path;
    PspUtilitySavedataFileData *media;
    void *allocation;
} CardFile;

static int load_media(CardFile *file, unsigned char **workspace, size_t *remaining)
{
    SceIoStat st;
    int rc = sceIoGetstat(file->path, &st);
    if (rc < 0) return rc;
    if (st.st_size <= 0 || st.st_size > 500000) return -EINVAL;
    unsigned size = (unsigned)st.st_size;
    size_t padded = (size + 63u) & ~63u;
    unsigned char *data;
    if (padded <= *remaining) {
        data = *workspace;
        *workspace += padded;
        *remaining -= padded;
    } else {
        data = file->allocation = malloc(size);
        if (!data) return -ENOMEM;
    }
    SceUID fd = sceIoOpen(file->path, PSP_O_RDONLY, 0);
    if (fd < 0) return fd;
    for (unsigned offset = 0; offset < size;) {
        int n = sceIoRead(fd, data + offset, size - offset);
        if (n <= 0) { rc = n < 0 ? n : -EIO; break; }
        offset += (unsigned)n;
    }
    int closed = sceIoClose(fd);
    if (rc < 0) return rc;
    if (closed < 0) return closed;
    file->media->buf = data;
    file->media->size = file->media->bufSize = size;
    return 0;
}

int psp_slot_save(const void *src, unsigned size)
{
    if (!size || size > 2097152) return -EFBIG;
    SceUtilitySavedataParam p = {0};
    p.mode = PSP_UTILITY_SAVEDATA_AUTOSAVE;
    p.overwrite = 1;
    p.dataBuf = (void *)src;
    p.dataSize = p.dataBufSize = size;
    strcpy(p.sfoParam.title, "OneShot: World Machine Edition");
    strcpy(p.sfoParam.savedataTitle, "OneShot");
    strcpy(p.sfoParam.detail, "OneShot: игровой прогресс и настройки.");
    CardFile files[] = {
        {PSP_CARD_MEDIA_ROOT "/USRDIR/TOWER.AT3", &p.snd0FileData, NULL},
        {PSP_CARD_MEDIA_ROOT "/PIC1.PNG", &p.pic1FileData, NULL},
        {PSP_CARD_MEDIA_ROOT "/ICON0.PNG", &p.icon0FileData, NULL},
    };
    size_t remaining;
    unsigned char *workspace = psp_render_readback_workspace(&remaining);
    int rc = 0;
    for (size_t i = 0; i < sizeof(files) / sizeof(files[0]); ++i) {
        rc = load_media(&files[i], &workspace, &remaining);
        if (rc < 0) break;
    }
    if (!rc) rc = run_savedata(&p);
    if (rc < 0) printf("profile: AUTOSAVE preparation/utility failed: 0x%08x\n", (unsigned)rc);
    for (size_t i = 0; i < sizeof(files) / sizeof(files[0]); ++i) free(files[i].allocation);
    return rc;
}

/* The only interactive utility is for real errors. The first load precedes SDL. */
int psp_slot_question(const char *message, int default_no, int in_game)
{
    if (psp_sdl_quit_requested()) return -1;
    if (!in_game && psp_render_init() != 0) return -1;
    pspUtilityMsgDialogParams p = {0};
    dialog_common(&p.base, sizeof(p));
    p.mode = PSP_UTILITY_MSGDIALOG_MODE_TEXT;
    p.options = PSP_UTILITY_MSGDIALOG_OPTION_TEXT | PSP_UTILITY_MSGDIALOG_OPTION_YESNO_BUTTONS;
    if (default_no) p.options |= PSP_UTILITY_MSGDIALOG_OPTION_DEFAULT_NO;
    snprintf(p.message, sizeof(p.message), "%s", message);
    psp_render_begin_screen();
    psp_render_finish();
    int rc = sceUtilityMsgDialogInitStart(&p);
    if (rc >= 0) {
        int closing = 0, aborting = 0;
        for (;;) {
            int status = sceUtilityMsgDialogGetStatus();
            if (status == PSP_UTILITY_DIALOG_NONE) break;
            psp_render_begin_screen();
            psp_render_clear(0xff000000);
            psp_render_finish();
            if (status == PSP_UTILITY_DIALOG_VISIBLE) {
                if (psp_sdl_quit_requested() && !aborting) aborting = sceUtilityMsgDialogAbort() >= 0;
                sceUtilityMsgDialogUpdate(1);
            } else if (status == PSP_UTILITY_DIALOG_QUIT && !closing) {
                sceUtilityMsgDialogShutdownStart();
                closing = 1;
            }
            psp_render_present();
        }
        rc = p.base.result;
        SceCtrlData pad = {0};
        while (!psp_sdl_quit_requested() && sceCtrlPeekBufferPositive(&pad, 1) > 0 &&
                (pad.Buttons & (PSP_CTRL_CROSS | PSP_CTRL_CIRCLE))) sceKernelDelayThreadCB(16000);
    }
    if (!in_game) psp_render_shutdown();
    if (rc < 0 || psp_sdl_quit_requested()) return -1;
    return p.buttonPressed == PSP_UTILITY_MSGDIALOG_RESULT_YES ? 1 : 0;
}
