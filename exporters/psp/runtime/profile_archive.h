#ifndef ONESHOT_PROFILE_ARCHIVE_H
#define ONESHOT_PROFILE_ARCHIVE_H

/* 0: missing, 1: regular file, 2: directory, negative: I/O error. */
int psp_profile_kind(const char *path);
int psp_archive_tree(const char *source, const char *destination, int resume);

#endif
