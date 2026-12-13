static void check(int rc) {
    if (rc < 0) { errno = -rc; fail("seccomp"); }
}

static void filter(void) {
    // Default deny, including sockets, ioctl, signals to peers, process access,
    // namespaces, kernel APIs, io_uring and execveat. Only pthread-style clones.
    static const int allowed[] = {
#ifdef __x86_64__
        SCMP_SYS(arch_prctl), SCMP_SYS(access), SCMP_SYS(readlink), SCMP_SYS(poll),
#endif
        SCMP_SYS(read), SCMP_SYS(write), SCMP_SYS(readv), SCMP_SYS(writev),
        SCMP_SYS(pread64), SCMP_SYS(pwrite64), SCMP_SYS(close), SCMP_SYS(lseek),
        SCMP_SYS(fstat), SCMP_SYS(newfstatat), SCMP_SYS(statx), SCMP_SYS(statfs),
        SCMP_SYS(fstatfs), SCMP_SYS(getdents64), SCMP_SYS(readlinkat),
        SCMP_SYS(faccessat), SCMP_SYS(faccessat2), SCMP_SYS(getcwd),
        SCMP_SYS(dup), SCMP_SYS(dup3), SCMP_SYS(pipe2),
        SCMP_SYS(ppoll), SCMP_SYS(pselect6), SCMP_SYS(fsync), SCMP_SYS(fdatasync),
        SCMP_SYS(mmap), SCMP_SYS(mprotect), SCMP_SYS(munmap), SCMP_SYS(mremap),
        SCMP_SYS(brk), SCMP_SYS(madvise), SCMP_SYS(getrandom), SCMP_SYS(uname),
        SCMP_SYS(getpid), SCMP_SYS(getppid), SCMP_SYS(gettid), SCMP_SYS(getuid),
        SCMP_SYS(getgid), SCMP_SYS(geteuid), SCMP_SYS(getegid), SCMP_SYS(sysinfo),
        SCMP_SYS(clock_gettime), SCMP_SYS(clock_getres), SCMP_SYS(gettimeofday),
        SCMP_SYS(nanosleep), SCMP_SYS(clock_nanosleep), SCMP_SYS(getrusage),
        SCMP_SYS(sched_getaffinity), SCMP_SYS(sched_yield), SCMP_SYS(futex),
        SCMP_SYS(set_tid_address), SCMP_SYS(set_robust_list), SCMP_SYS(rseq),
        SCMP_SYS(rt_sigaction), SCMP_SYS(rt_sigprocmask), SCMP_SYS(rt_sigreturn),
        SCMP_SYS(sigaltstack), SCMP_SYS(exit), SCMP_SYS(exit_group),
    };
    scmp_filter_ctx ctx = seccomp_init(SCMP_ACT_ERRNO(EPERM));
    if (!ctx) fail("seccomp init");
    for (size_t i = 0; i < sizeof allowed / sizeof *allowed; ++i)
        check(seccomp_rule_add(ctx, SCMP_ACT_ALLOW, allowed[i], 0));
    // Descriptor duplication and status flags only. In particular, no
    // F_SETOWN/F_SETSIG asynchronous notifications to another process.
    const int commands[] = { F_GETFD, F_SETFD, F_GETFL, F_SETFL, F_DUPFD, F_DUPFD_CLOEXEC };
    for (size_t i = 0; i < sizeof commands / sizeof *commands; ++i)
        check(seccomp_rule_add(ctx, SCMP_ACT_ALLOW, SCMP_SYS(fcntl), 1,
            SCMP_A1(SCMP_CMP_EQ, commands[i], 0)));
    check(seccomp_rule_add(ctx, SCMP_ACT_ALLOW, SCMP_SYS(prlimit64), 2,
        SCMP_A0(SCMP_CMP_EQ, 0, 0), SCMP_A2(SCMP_CMP_EQ, 0, 0)));
    check(seccomp_rule_add(ctx, SCMP_ACT_ERRNO(ENOSYS), SCMP_SYS(clone3), 0));
    check(seccomp_rule_add(ctx, SCMP_ACT_ALLOW, SCMP_SYS(clone), 1,
        SCMP_A0(SCMP_CMP_MASKED_EQ, CLONE_THREAD | CLONE_NEWUSER | CLONE_NEWNS |
            CLONE_NEWPID | CLONE_NEWNET | CLONE_NEWIPC | CLONE_NEWUTS | CLONE_NEWCGROUP,
            CLONE_THREAD)));
    check(seccomp_rule_add(ctx, SCMP_ACT_ALLOW, SCMP_SYS(openat), 1,
        SCMP_A2(SCMP_CMP_MASKED_EQ, O_ACCMODE | O_CREAT | O_TRUNC | O_APPEND, 0)));
#ifndef CONFINE_GUARD
    // Only the first exec has a tracer. Once detached, TRACE returns ENOSYS.
    check(seccomp_rule_add(ctx, SCMP_ACT_TRACE(1), SCMP_SYS(execve), 0));
#endif
    check(seccomp_load(ctx));
}
