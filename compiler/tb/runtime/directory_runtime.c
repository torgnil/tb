#if defined(__linux__) && !defined(_GNU_SOURCE)
#define _GNU_SOURCE
#endif
#ifdef __linux__
#include <fcntl.h>
#include <sys/syscall.h>
#endif
#include <errno.h>
#include <dirent.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <limits.h>
#include <sys/stat.h>
#include <unistd.h>
#ifdef _WIN32
#include <direct.h>
#include <windows.h>
#endif

static int tb_directory_name_compare(const void *left, const void *right) {
    const char *const *left_name = (const char *const *)left;
    const char *const *right_name = (const char *const *)right;
    return strcmp(*left_name, *right_name);
}

void tb_directory_list_free(char **names, int64_t count) {
    if (names == NULL) {
        return;
    }
    for (int64_t index = 0; index < count; index += 1) {
        free(names[index]);
    }
    free(names);
}

/* Both owned results and borrowed pending paths use the tb array limit.
   The caller retains ownership of the entry if growing the table fails. */
static int tb_directory_append(char ***entries, size_t *count, size_t *capacity,
                               char *entry) {
    const size_t max_slots = SIZE_MAX / sizeof(**entries);
    const size_t limit = max_slots < INT32_MAX ? max_slots : INT32_MAX;
    if (*count >= limit) {
        errno = EOVERFLOW;
        return -1;
    }
    if (*count == *capacity) {
        size_t next = *capacity == 0 ? 8 :
                      *capacity > limit / 2 ? limit : *capacity * 2;
        char **grown = realloc(*entries, next * sizeof(**entries));
        if (grown == NULL) {
            errno = ENOMEM;
            return -1;
        }
        *entries = grown;
        *capacity = next;
    }
    (*entries)[*count] = entry;
    *count += 1;
    return 0;
}

int tb_directory_list(const char *path, char ***names_out, int64_t *count_out) {
    if (path == NULL || names_out == NULL || count_out == NULL) {
        errno = EINVAL;
        return -1;
    }
    *names_out = NULL;
    *count_out = 0;

    DIR *directory = opendir(path);
    if (directory == NULL) {
        return -1;
    }

    char **names = NULL;
    size_t count = 0;
    size_t capacity = 0;
    int failure = 0;
    int failure_errno = 0;

    for (;;) {
        errno = 0;
        struct dirent *entry = readdir(directory);
        if (entry == NULL) {
            if (errno != 0) {
                failure = 1;
                failure_errno = errno;
            }
            break;
        }
        if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
            continue;
        }

        size_t name_length = strlen(entry->d_name);
        if (name_length == SIZE_MAX) {
            failure = 1;
            failure_errno = EOVERFLOW;
            break;
        }
        char *name_copy = (char *)malloc(name_length + 1);
        if (name_copy == NULL) {
            failure = 1;
            failure_errno = ENOMEM;
            break;
        }
        memcpy(name_copy, entry->d_name, name_length + 1);

        if (tb_directory_append(&names, &count, &capacity, name_copy) != 0) {
            failure_errno = errno;
            free(name_copy);
            failure = 1;
            break;
        }
    }

    if (closedir(directory) != 0 && !failure) {
        failure = 1;
        failure_errno = errno;
    }
    if (failure) {
        tb_directory_list_free(names, (int64_t)count);
        errno = failure_errno;
        return -1;
    }

    if (count > 1) {
        qsort(names, count, sizeof(*names), tb_directory_name_compare);
    }
    *names_out = names;
    *count_out = (int64_t)count;
    return 0;
}

static char *tb_directory_join_path(const char *directory, const char *name) {
    size_t directory_length = strlen(directory);
    size_t name_length = strlen(name);
    while (directory_length > 1 && directory[directory_length - 1] == '/') {
        directory_length -= 1;
    }

    int needs_separator = !(directory_length == 1 && directory[0] == '/');
    size_t separator_length = needs_separator ? 1 : 0;
    if (directory_length > SIZE_MAX - separator_length ||
        directory_length + separator_length > SIZE_MAX - name_length - 1) {
        errno = EOVERFLOW;
        return NULL;
    }

    size_t path_length = directory_length + separator_length + name_length;
    char *joined_path = (char *)malloc(path_length + 1);
    if (joined_path == NULL) {
        errno = ENOMEM;
        return NULL;
    }
    memcpy(joined_path, directory, directory_length);
    if (needs_separator) {
        joined_path[directory_length] = '/';
    }
    memcpy(joined_path + directory_length + separator_length, name, name_length + 1);
    return joined_path;
}

int tb_directory_walk(const char *path, char ***paths_out, int64_t *count_out) {
    if (path == NULL || paths_out == NULL || count_out == NULL) {
        errno = EINVAL;
        return -1;
    }
    *paths_out = NULL;
    *count_out = 0;

    char **paths = NULL;
    size_t path_count = 0;
    size_t path_capacity = 0;
    /* Pending entries borrow path strings owned by paths; string addresses stay stable on realloc. */
    char **pending_directories = NULL;
    size_t pending_count = 0;
    size_t pending_capacity = 0;
    DIR *directory = NULL;
    const char *current_directory = path;
    int failure_errno = 0;

    for (;;) {
        directory = opendir(current_directory);
        if (directory == NULL) {
            failure_errno = errno;
            goto failure;
        }

        for (;;) {
            errno = 0;
            struct dirent *entry = readdir(directory);
            if (entry == NULL) {
                if (errno != 0) {
                    failure_errno = errno;
                    goto failure;
                }
                break;
            }
            if (strcmp(entry->d_name, ".") == 0 || strcmp(entry->d_name, "..") == 0) {
                continue;
            }
            char *child_path = tb_directory_join_path(current_directory, entry->d_name);
            if (child_path == NULL) {
                failure_errno = errno;
                goto failure;
            }

#ifdef _WIN32
            DWORD attributes = GetFileAttributesA(child_path);
            if (attributes == INVALID_FILE_ATTRIBUTES) {
                failure_errno = EIO;
                free(child_path);
                goto failure;
            }
            int descend = (attributes & FILE_ATTRIBUTE_DIRECTORY) &&
                          !(attributes & FILE_ATTRIBUTE_REPARSE_POINT);
#else
            struct stat metadata;
            if (lstat(child_path, &metadata) != 0) {
                failure_errno = errno;
                free(child_path);
                goto failure;
            }
            int descend = S_ISDIR(metadata.st_mode);
#endif

            if (tb_directory_append(&paths, &path_count, &path_capacity, child_path) != 0) {
                failure_errno = errno;
                free(child_path);
                goto failure;
            }
            if (descend &&
                tb_directory_append(&pending_directories, &pending_count,
                                    &pending_capacity, child_path) != 0) {
                failure_errno = errno;
                goto failure;
            }
        }

        int close_result = closedir(directory);
        directory = NULL;
        if (close_result != 0) {
            failure_errno = errno;
            goto failure;
        }
        if (pending_count == 0) {
            break;
        }
        current_directory = pending_directories[--pending_count];
    }

    free(pending_directories);
    if (path_count > 1) {
        qsort(paths, path_count, sizeof(*paths), tb_directory_name_compare);
    }
    *paths_out = paths;
    *count_out = (int64_t)path_count;
    return 0;

failure:
    if (directory != NULL) {
        closedir(directory);
    }
    tb_directory_list_free(paths, (int64_t)path_count);
    free(pending_directories);
    errno = failure_errno;
    return -1;
}

#ifdef _WIN32
/* FILETIME counts 100 ns ticks since 1601. Divide before subtracting the
   epoch offset to keep the fractional part positive for pre-1970 times. */
static void tb_split_file_time(FILETIME time, int64_t *out) {
    ULARGE_INTEGER ticks;
    ticks.LowPart = time.dwLowDateTime;
    ticks.HighPart = time.dwHighDateTime;
    out[0] = (int64_t)(ticks.QuadPart / 10000000) - INT64_C(11644473600);
    out[1] = (int64_t)(ticks.QuadPart % 10000000) * 100;
}
#endif

/* Modified seconds/nanos, birth status (-1 on error), birth seconds/nanos.
   Follow links and never substitute inode change time for creation time. */
void tb_file_times(const char *path, int64_t *out) {
    out[2] = -1;
    out[3] = 0;
    out[4] = 0;
    if (path == NULL || *path == '\0') {
        return;
    }
#ifdef _WIN32
    int size = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1, NULL, 0);
    if (size == 0) {
        return;
    }
    wchar_t *wide = malloc((size_t)size * sizeof(*wide));
    if (!wide || !MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1, wide, size)) {
        free(wide);
        return;
    }
    HANDLE file = CreateFileW(wide, FILE_READ_ATTRIBUTES,
        FILE_SHARE_READ | FILE_SHARE_WRITE | FILE_SHARE_DELETE, NULL,
        OPEN_EXISTING, FILE_FLAG_BACKUP_SEMANTICS, NULL);
    free(wide);
    if (file == INVALID_HANDLE_VALUE) {
        return;
    }
    FILETIME created = {0}, modified = {0};
    BOOL ok = GetFileTime(file, &created, NULL, &modified);
    CloseHandle(file);
    if (!ok) {
        return;
    }
    tb_split_file_time(modified, out);
    out[2] = created.dwLowDateTime != 0 || created.dwHighDateTime != 0;
    if (out[2]) {
        tb_split_file_time(created, out + 3);
    }
#else
#if defined(__linux__) && defined(STATX_BTIME) && defined(SYS_statx)
    struct statx info = {0};
    if (syscall(SYS_statx, AT_FDCWD, path, 0, STATX_MTIME | STATX_BTIME, &info) == 0) {
        if (!(info.stx_mask & STATX_MTIME)) {
            return;
        }
        out[0] = info.stx_mtime.tv_sec;
        out[1] = info.stx_mtime.tv_nsec;
        out[2] = (info.stx_mask & STATX_BTIME) != 0;
        if (out[2]) {
            out[3] = info.stx_btime.tv_sec;
            out[4] = info.stx_btime.tv_nsec;
        }
        return;
    }
    if (errno != ENOSYS) {
        return;
    }
#endif
    struct stat metadata;
    if (stat(path, &metadata) != 0) {
        return;
    }
#ifdef __APPLE__
    out[0] = metadata.st_mtimespec.tv_sec;
    out[1] = metadata.st_mtimespec.tv_nsec;
    out[2] = metadata.st_birthtimespec.tv_sec != 0 || metadata.st_birthtimespec.tv_nsec != 0;
    if (out[2]) {
        out[3] = metadata.st_birthtimespec.tv_sec;
        out[4] = metadata.st_birthtimespec.tv_nsec;
    }
#else
    out[0] = metadata.st_mtim.tv_sec;
    out[1] = metadata.st_mtim.tv_nsec;
    out[2] = 0;
#endif
#endif
}

/* kind: 0 = any existing target, 1 = regular file, 2 = directory. */
int tb_path_test(const char *path, int32_t kind, int32_t *matches_out) {
    if (path == NULL || matches_out == NULL || kind < 0 || kind > 2) {
        errno = EINVAL;
        return -1;
    }
    *matches_out = 0;

    struct stat metadata;
    if (stat(path, &metadata) != 0) {
        if (errno == ENOENT || errno == ENOTDIR) {
#ifdef _WIN32
            char full_path[MAX_PATH];
            DWORD length = GetFullPathNameA(path, MAX_PATH, full_path, NULL);
            /* The CRT can report a long name as missing. Full-path
               resolution can also fail before returning a required size. */
            if (length >= MAX_PATH ||
                (!length && (GetLastError() == ERROR_FILENAME_EXCED_RANGE ||
                             strlen(path) >= MAX_PATH))) {
                errno = ENAMETOOLONG;
                return -1;
            }
#endif
            return 0;
        }
        return -1;
    }

    if (kind == 0 ||
        (kind == 1 && S_ISREG(metadata.st_mode)) ||
        (kind == 2 && S_ISDIR(metadata.st_mode))) {
        *matches_out = 1;
    }
    return 0;
}

static int tb_directory_ensure_component(const char *path) {
#ifdef _WIN32
    int status = _mkdir(path);
#else
    int status = mkdir(path, 0777);
#endif
    if (status == 0) {
        return 0;
    }
    if (errno != EEXIST) {
        return -1;
    }

    struct stat metadata;
    if (stat(path, &metadata) != 0) {
        return -1;
    }
    if (!S_ISDIR(metadata.st_mode)) {
        errno = ENOTDIR;
        return -1;
    }
    return 0;
}

int tb_directory_ensure(const char *path) {
    if (path == NULL || path[0] == '\0') {
        errno = EINVAL;
        return -1;
    }

    size_t path_length = strlen(path);
    if (path_length == SIZE_MAX) {
        errno = EOVERFLOW;
        return -1;
    }
    char *path_copy = (char *)malloc(path_length + 1);
    if (path_copy == NULL) {
        errno = ENOMEM;
        return -1;
    }
    memcpy(path_copy, path, path_length + 1);

    int result = 0;
    int failure_errno = 0;
    for (size_t index = 0; index <= path_length; index += 1) {
        if (path_copy[index] != '/' && path_copy[index] != '\0') {
            continue;
        }

        char separator = path_copy[index];
        path_copy[index] = '\0';
        if (path_copy[0] != '\0' && tb_directory_ensure_component(path_copy) != 0) {
            failure_errno = errno;
            result = -1;
            path_copy[index] = separator;
            break;
        }
        path_copy[index] = separator;
    }

    if (result == 0) {
        failure_errno = errno;
    }
    free(path_copy);
    errno = failure_errno;
    return result;
}

int tb_directory_remove_path(const char *path) {
    if (path == NULL) {
        errno = EINVAL;
        return -1;
    }
    return unlink(path);
}

int tb_directory_rename_path(const char *source, const char *destination) {
    if (source == NULL || destination == NULL) {
        errno = EINVAL;
        return -1;
    }
#ifdef _WIN32
    if (!MoveFileExA(source, destination, MOVEFILE_REPLACE_EXISTING)) {
        errno = EIO;
        return -1;
    }
    return 0;
#else
    return rename(source, destination);
#endif
}
