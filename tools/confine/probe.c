// Test executable only. No device, network or user files are needed.
#define _GNU_SOURCE
#undef NDEBUG
#include <assert.h>
#include <errno.h>
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/prctl.h>
#include <sys/socket.h>
#include <sys/syscall.h>
#include <unistd.h>

static void *blocked(void *unused) {
    (void)unused;
    assert(socket(AF_INET, SOCK_STREAM, 0) == -1 && errno == EPERM);
    assert(socket(AF_UNIX, SOCK_STREAM, 0) == -1 && errno == EPERM);
    assert(open("/dev/null", O_WRONLY) == -1 && errno == EPERM);
    assert(syscall(SYS_ptrace, 0, 0, 0, 0) == -1 && errno == EPERM);
    assert(syscall(SYS_mount, NULL, NULL, NULL, 0, NULL) == -1 && errno == EPERM);
    assert(syscall(SYS_keyctl, -1) == -1 && errno == EPERM);
    assert(syscall(SYS_bpf, -1, NULL, 0) == -1 && errno == EPERM);
    assert(syscall(SYS_perf_event_open, NULL, 0, 0, -1, 0) == -1 && errno == EPERM);
    char *args[] = { "/bin/sh", "-c", "exit 77", NULL };
    assert(execveat(AT_FDCWD, args[0], args, NULL, 0) == -1 && errno == EPERM);
#ifdef CONFINE_GUARD
    assert(execve(args[0], args, NULL) == -1 && errno == EPERM);
#else
    assert(execve(args[0], args, NULL) == -1 && errno == ENOSYS);
#endif
    return NULL;
}

int main(int argc, char **argv) {
    if (argc > 1) {
        assert(open(argv[1], O_RDONLY) == -1 && errno == EACCES);
        puts("PASS: Landlock denied unrelated input");
    }
    assert(!getenv("CONFINE_LEAK"));
    assert(fcntl(9, F_GETFD) == -1 && errno == EBADF);
    blocked(NULL);
    pthread_t thread;
    assert(!pthread_create(&thread, NULL, blocked, NULL));
    assert(!pthread_join(thread, NULL));
    puts("PASS: environment, descriptors, sockets, writes, ptrace, mount, keyctl, bpf, perf, execveat and execve (main and worker)");
}
