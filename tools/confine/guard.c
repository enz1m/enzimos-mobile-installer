// Mandatory ELF dependency of the Flatpak decoder copies. The dynamic
// loader must load this library before main or fail the exec entirely.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <sched.h>
#include <seccomp.h>
#include <stdio.h>
#include <string.h>
#include <sys/prctl.h>
#include <unistd.h>

static void fail(const char *what) {
    fprintf(stderr, "enzimos-confine: %s: %s\n", what, strerror(errno));
    _exit(125);
}

#define CONFINE_GUARD
#include "filter.h"

__attribute__((constructor)) static void confine(void) {
    if (prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0)) fail("no_new_privs");
    filter();
}
