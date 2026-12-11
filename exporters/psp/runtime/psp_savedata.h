#ifndef ONESHOT_PSP_SAVEDATA_H
#define ONESHOT_PSP_SAVEDATA_H

#ifndef PSP_SAVE_ID
#define PSP_SAVE_ID "OSHT00001"
#endif
#ifndef PSP_PROFILE_DIR
#if PSP_SLOT_TEST
#define PSP_PROFILE_DIR "ms0:/PSP/" PSP_SAVE_ID
#else
#define PSP_PROFILE_DIR "ms0:/PSP/OneShot"
#endif
#endif
#define PSP_SLOT_DIR "ms0:/PSP/SAVEDATA/" PSP_SAVE_ID
int psp_slot_active(void);
const char *psp_slot_directory(void);
int psp_slot_capacity(void);
int psp_slot_load(void *dst, unsigned capacity, unsigned *used);
int psp_slot_save(const void *src, unsigned size);
int psp_slot_question(const char *message, int default_no, int in_game);
#endif
