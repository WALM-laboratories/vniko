#include "profile_archive.h"
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/stat.h>
#include <unistd.h>
#ifdef __PSP__
#include <pspiofilemgr.h>
#endif

int psp_profile_kind(const char *path)
{
#ifdef __PSP__
    SceIoStat st;
    int rc = sceIoGetstat(path, &st);
    if ((unsigned)rc == 0x80010002) return 0;
    if (rc < 0) return rc;
    if (FIO_S_ISDIR(st.st_mode)) return 2;
    return FIO_S_ISREG(st.st_mode) ? 1 : -EINVAL;
#else
    struct stat st;
    if (lstat(path, &st) < 0) return errno == ENOENT ? 0 : -errno;
    if (S_ISDIR(st.st_mode)) return 2;
    return S_ISREG(st.st_mode) ? 1 : -EINVAL;
#endif
}

/* On resumption the destination may be a verified prefix. Never truncate it. */
static int compare_file(const char *from, const char *to, int copy)
{
    unsigned char src[8192], dst[8192];
    FILE *in = fopen(from, "rb");
    if (!in) return -1;
    FILE *out = fopen(to, copy ? "r+b" : "rb");
    if (!out && copy && psp_profile_kind(to) == 0) {
        int fd = open(to, O_CREAT | O_EXCL | O_RDWR, 0666);
        if (fd >= 0 && !(out = fdopen(fd, "r+b"))) close(fd);
    }
    int rc = out ? 0 : -1;
    int appending = 0;
    while (rc == 0) {
        size_t n = fread(src, 1, sizeof(src), in);
        size_t k = appending ? 0 : fread(dst, 1, sizeof(dst), out);
        if (ferror(in) || ferror(out) || k > n || memcmp(src, dst, k)) { rc = -1; break; }
        if (k < n) {
            if (!copy || (!appending && fseek(out, 0, SEEK_END) != 0) ||
                    fwrite(src + k, 1, n - k, out) != n - k) { rc = -1; break; }
            appending = 1;
        }
        if (n == 0) break;
    }
    if (out && fclose(out) != 0) rc = -1;
    if (fclose(in) != 0) rc = -1;
    return rc;
}

static int walk(const char *from, const char *to, int copy)
{
    int target = psp_profile_kind(to);
    if (target != 2 && !(target == 0 && copy && mkdir(to, 0777) == 0)) return -1;
    DIR *dir = opendir(from);
    if (!dir) return -1;
    int rc = 0;
    while (rc == 0) {
        errno = 0;
        struct dirent *entry = readdir(dir);
        if (!entry) { if (errno) rc = -1; break; }
        const char *name = entry->d_name;
        if (!strcmp(name, ".") || !strcmp(name, "..")) continue;
        char src[1024], dst[1024];
        if (snprintf(src, sizeof(src), "%s/%s", from, name) >= (int)sizeof(src) ||
            snprintf(dst, sizeof(dst), "%s/%s", to, name) >= (int)sizeof(dst)) { rc = -1; break; }
        int kind = psp_profile_kind(src);
        if (kind == 2) rc = walk(src, dst, copy);
        else if (kind == 1) {
            target = psp_profile_kind(dst);
            rc = target == 1 || (target == 0 && copy) ? compare_file(src, dst, copy) : -1;
        } else rc = -1;
        if (rc < 0) printf("profile: archive failed: %s\n", src);
    }
    if (closedir(dir) < 0) rc = -1;
    return rc;
}

int psp_archive_tree(const char *source, const char *destination, int resume)
{
    if ((!resume && psp_profile_kind(destination) != 0) || psp_profile_kind(source) != 2) return -1;
    if (walk(source, destination, 1) < 0) return -1;
#ifdef __PSP__
    if (sceIoSync("ms0:", 0) < 0) return -1;
#endif
    /* Match both directory listings, including empty directories and extra files. */
    if (walk(source, destination, 0) < 0) return -1;
    return walk(destination, source, 0);
}
