// tb 0.8 has no streaming stdin or explicit stdout flush. Keep framing here.
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <strings.h>

extern unsigned char *lsp_input(int64_t size);
extern void lsp_drop(unsigned char *data);
extern int64_t lsp_dispatch(unsigned char *message);

static int read_frame(void) {
    char line[1024];
    long size = -1;
    for (;;) {
        if (!fgets(line, sizeof line, stdin)) return 1;
        if (!strcmp(line, "\r\n") || !strcmp(line, "\n")) break;
        if (!strchr(line, '\n')) return 1;
        if (!strncasecmp(line, "Content-Length:", 15)) {
            char *end;
            if (size != -1) return 1;
            size = strtol(line + 15, &end, 10);
            if (size <= 0 || size > 32 * 1024 * 1024 || (*end != '\r' && *end != '\n')) return 1;
        }
    }
    if (size <= 0) return 1;
    unsigned char *message = lsp_input(size);
    int status = 1;
    if (fread(message, 1, size, stdin) == (size_t)size)
        status = (int)lsp_dispatch(message);
    lsp_drop(message);
    return fflush(stdout) == 0 ? status : 1;
}

int main(int argc, char **argv) {
    if (argc != 2 || strcmp(argv[1], "--stdio")) {
        fprintf(stderr, "Usage: tb-lsp --stdio\n");
        return 2;
    }
    int status;
    do { status = read_frame(); } while (status < 0);
    return status;
}
