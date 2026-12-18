// Non-privileged decoder launcher. Arguments: input|- output-file|- policy|- tool args...
#define _GNU_SOURCE
#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <linux/landlock.h>
#include <sched.h>
#include <seccomp.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/ptrace.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <unistd.h>

static void fail(const char *what) {
    fprintf(stderr, "enzimos-confine: %s: %s\n", what, strerror(errno));
    _exit(125);
}

static void close_fds(void) {
    if (syscall(SYS_close_range, 3u, ~0u, 0) == 0) return;
    DIR *dir = opendir("/proc/self/fd");
    if (!dir) fail("list descriptors");
    for (;;) {
        errno = 0;
        struct dirent *entry = readdir(dir);
        if (!entry) {
            if (errno) fail("read descriptors");
            break;
        }
        int fd = atoi(entry->d_name);
        if (fd >= 3 && fd != dirfd(dir) && close(fd)) fail("close descriptor");
    }
    if (closedir(dir)) fail("close directory");
}

static void grant(int rules, const char *path, unsigned long long access) {
    int fd = open(path, O_PATH | O_CLOEXEC);
    if (fd < 0) fail(path);
    struct landlock_path_beneath_attr rule = { .parent_fd = fd, .allowed_access = access };
    if (syscall(SYS_landlock_add_rule, rules, LANDLOCK_RULE_PATH_BENEATH, &rule, 0))
        fail("Landlock rule");
    close(fd);
}

static int present(const char *arg) { return strcmp(arg, "-") != 0; }

static void landlock(const char *input, const char *policy) {
    int abi = syscall(SYS_landlock_create_ruleset, NULL, 0, LANDLOCK_CREATE_RULESET_VERSION);
    if (abi < 0 && (errno == ENOSYS || errno == EOPNOTSUPP)) return;
    if (abi < 1) fail("Landlock probe");
    // ABI 1 handles bits 0..12, ABI 2 adds REFER and ABI 3 TRUNCATE.
    struct landlock_ruleset_attr attr = {
        .handled_access_fs = (1ULL << (abi >= 3 ? 15 : abi == 2 ? 14 : 13)) - 1
    };
    int rules = syscall(SYS_landlock_create_ruleset, &attr, sizeof(attr.handled_access_fs), 0);
    if (rules < 0) fail("Landlock ruleset");
    const int read_tree = LANDLOCK_ACCESS_FS_READ_FILE | LANDLOCK_ACCESS_FS_READ_DIR;
    grant(rules, "/usr", read_tree | LANDLOCK_ACCESS_FS_EXECUTE);
    if (!access("/.flatpak-info", F_OK))
        grant(rules, "/app", read_tree | LANDLOCK_ACCESS_FS_EXECUTE);
#ifdef CONFINE_TEST
    grant(rules, "./probe", LANDLOCK_ACCESS_FS_READ_FILE | LANDLOCK_ACCESS_FS_EXECUTE);
#endif
    const char *config[] = { "/etc/fonts", "/etc/ImageMagick-7", "/var/cache/fontconfig", NULL };
    for (int i = 0; config[i]; i++)
        if (!access(config[i], F_OK)) grant(rules, config[i], read_tree);
    if (!access("/etc/ld.so.cache", F_OK))
        grant(rules, "/etc/ld.so.cache", LANDLOCK_ACCESS_FS_READ_FILE);
    grant(rules, "/dev/null", LANDLOCK_ACCESS_FS_READ_FILE);
    if (present(input)) grant(rules, input, LANDLOCK_ACCESS_FS_READ_FILE);
    if (present(policy)) grant(rules, policy, read_tree);
    if (syscall(SYS_landlock_restrict_self, rules, 0)) fail("Landlock restriction");
    close(rules);
}

#include "filter.h"

static int supervise(pid_t child) {
    int status;
    if (waitpid(child, &status, 0) != child || !WIFSTOPPED(status) || WSTOPSIG(status) != SIGSTOP) {
        fputs("enzimos-confine: decoder setup failed before tracing\n", stderr);
        return 125;
    }
    if (ptrace(PTRACE_SETOPTIONS, child, 0, PTRACE_O_TRACESECCOMP | PTRACE_O_EXITKILL) ||
        ptrace(PTRACE_CONT, child, 0, 0)) fail("enable exec tracing");
    if (waitpid(child, &status, 0) != child || (status >> 16) != PTRACE_EVENT_SECCOMP) {
        fputs("enzimos-confine: decoder did not reach filtered exec\n", stderr);
        return 125;
    }
    if (ptrace(PTRACE_DETACH, child, 0, 0)) fail("release decoder");
    if (waitpid(child, &status, 0) != child) fail("wait for decoder");
    return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + WTERMSIG(status);
}

int main(int argc, char **argv) {
    if (argc < 5 || !getuid() || !geteuid()) {
        fputs("enzimos-confine: expected non-root user and input|- output-file|- policy|- tool [args]\n", stderr);
        return 125;
    }
    const char *tools[] = { "/usr/bin/ffmpeg", "/usr/bin/ffprobe", "/usr/bin/pdfinfo",
        "/usr/bin/pdftoppm", "/usr/bin/dcraw_emu", "/usr/bin/magick",
#ifdef CONFINE_TEST
        "./probe",
#endif
        NULL };
    int i = 0;
    while (tools[i] && strcmp(argv[4], tools[i])) ++i;
    if (!tools[i] || (present(argv[2]) && strcmp(argv[4], "/usr/bin/ffmpeg")) ||
        (present(argv[3]) && strcmp(argv[4], "/usr/bin/magick"))) {
        fputs("enzimos-confine: invalid decoder profile\n", stderr);
        return 125;
    }
    close_fds();
    if (clearenv() || setenv("OMP_NUM_THREADS", "1", 1) ||
        (present(argv[3]) && setenv("MAGICK_CONFIGURE_PATH", argv[3], 1)))
        fail("decoder environment");
    if (prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0)) fail("no_new_privs");
    // Flatpak blocks ptrace. Its immutable /app holds private ELF copies
    // with an unconditional DT_NEEDED guard. No PATH or runtime fallback.
    int flatpak = !access("/.flatpak-info", F_OK);
    pid_t parent = getpid(), child = flatpak ? 0 : fork();
    if (child < 0) fail("fork");
    if (child) return supervise(child);
    if (!flatpak && (prctl(PR_SET_PDEATHSIG, SIGKILL) || getppid() != parent))
        fail("decoder lifetime");
    // The encoder needs a seekable MP4. Only this newly created file can
    // be written, even on kernels without Landlock. Never inherit fd 3.
    if (present(argv[2]) && open(argv[2], O_RDWR | O_CREAT | O_EXCL | O_NOFOLLOW, 0600) != 3)
        fail("create video output");
    landlock(argv[1], argv[3]);
    if (flatpak) {
        int photo = !strcmp(argv[4], "/usr/bin/magick") || !strcmp(argv[4], "/usr/bin/dcraw_emu");
        if (!strcmp(argv[4], "/usr/bin/magick") && setenv("MAGICK_CODER_MODULE_PATH", "/app/libexec/photo-codecs", 1))
            fail("Flatpak coder path");
        if (setenv("LD_LIBRARY_PATH", photo ? "/app/libexec/photo-codecs:/usr/lib/aarch64-linux-gnu" :
                   "/usr/lib/aarch64-linux-gnu/codecs-extra/lib:/app/lib", 1))
            fail("Flatpak codec path");
        char path[128];
        snprintf(path, sizeof(path), "/app/libexec/guarded-%s", strrchr(argv[4], '/') + 1);
        execv(path, argv + 4);
        fail("exec guarded decoder");
    }
    if (ptrace(PTRACE_TRACEME, 0, 0, 0) || raise(SIGSTOP)) fail("request exec tracing");
    filter();
    execv(argv[4], argv + 4);
    fail("exec decoder");
}
