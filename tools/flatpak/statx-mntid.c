/* libenzimos-statx-mntid.so: statx(2) with the mount ID on kernels older than 5.8.
 *
 * Flatpak (libglnx) won't install or open anything unless statx returns STATX_MNT_ID,
 * which Linux has only since 5.8; Android phones run older kernels. The same ID is in
 * /proc/self/fdinfo/<fd> (`mnt_id:`) since 3.15: when a caller asks for the mount ID
 * and the kernel didn't give it, it's filled in from there. Nothing else changes.
 * Both ways in are covered: glibc's statx(), and syscall(__NR_statx, …), which libglnx
 * uses (every other syscall() goes straight through, with all six arguments).
 *
 * And pidfds where the kernel has only half of them: Android kernels before 5.4 may carry
 * pidfd_open (5.3) but not waitid(P_PIDFD) (5.4). GLib then watches a child with a pidfd
 * it can't wait on, and every child's exit is lost (GLib reports status -1: Flatpak's
 * Spawn portal, and with it glycin's image loaders, fail). Where waitid can't take a pidfd,
 * pidfd_open() says ENOSYS, as on any kernel before 5.3, and programs reap children the
 * classic way.
 * Preloaded in the phone's Linux system (/etc/ld.so.preload, enzimos-mobile-flatpak). */
#define _GNU_SOURCE
#include <dlfcn.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <stdarg.h>
#include <sys/syscall.h>
#include <unistd.h>
#include <sys/wait.h>

#ifndef SYS_pidfd_open
#define SYS_pidfd_open 434
#endif
#define P_PIDFD_ 3

/* 1: waitid takes pidfds (or nothing can be said: leave them be), 0: it doesn't */
static int
pidfd_wait_works (void)
{
  static int known = -1;
  if (known < 0)
    {
      int saved = errno;
      siginfo_t info;
      /* (a bad pidfd: EBADF where P_PIDFD exists, EINVAL where it doesn't) */
      long r = syscall (SYS_waitid, P_PIDFD_, -1, &info, WEXITED | WNOHANG, NULL);
      known = !(r < 0 && errno == EINVAL);
      errno = saved;
    }
  return known;
}

int
pidfd_open (pid_t pid, unsigned int flags)
{
  typedef int (*fn) (pid_t, unsigned int);
  static fn real;
  if (!pidfd_wait_works ())
    {
      errno = ENOSYS;
      return -1;
    }
  if (!real)
    real = (fn) dlsym (RTLD_NEXT, "pidfd_open");
  if (!real)
    {
      errno = ENOSYS;
      return -1;
    }
  return real (pid, flags);
}

#ifndef STATX_MNT_ID
#define STATX_MNT_ID 0x00001000U
#endif
#define STATX_MNT_ID_UNIQUE_ 0x00004000U

typedef int (*statx_fn) (int, const char *, int, unsigned int, struct statx *);

static int
fd_mnt_id (int fd, unsigned long long *id)
{
  char path[64], line[128];
  FILE *f;
  int found = 0;
  snprintf (path, sizeof path, "/proc/self/fdinfo/%d", fd);
  f = fopen (path, "re");
  if (!f)
    return 0;
  while (fgets (line, sizeof line, f))
    if (strncmp (line, "mnt_id:", 7) == 0)
      {
        *id = strtoull (line + 7, NULL, 10);
        found = 1;
        break;
      }
  fclose (f);
  return found;
}

/* the mount ID from fdinfo when statx was asked for it and gave none */
static void
fill_mnt_id (int r, int dfd, const char *path, int flags, unsigned int mask, struct statx *buf)
{
  int saved, fd, own = 0;
  unsigned long long id;

  if (r != 0 || !(mask & (STATX_MNT_ID | STATX_MNT_ID_UNIQUE_)) ||
      (buf->stx_mask & (STATX_MNT_ID | STATX_MNT_ID_UNIQUE_)))
    return;

  saved = errno;
  if ((flags & AT_EMPTY_PATH) && path && path[0] == '\0' && dfd != AT_FDCWD)
    fd = dfd;
  else
    {
      fd = openat (dfd, (path && path[0]) ? path : ".",
                   O_PATH | O_CLOEXEC | ((flags & AT_SYMLINK_NOFOLLOW) ? O_NOFOLLOW : 0));
      own = 1;
    }
  if (fd >= 0)
    {
      if (fd_mnt_id (fd, &id))
        {
          buf->stx_mnt_id = id;
          buf->stx_mask |= STATX_MNT_ID;
        }
      if (own)
        close (fd);
    }
  errno = saved;
}

int
statx (int dfd, const char *path, int flags, unsigned int mask, struct statx *buf)
{
  static statx_fn real;
  int r;

  if (!real)
    real = (statx_fn) dlsym (RTLD_NEXT, "statx");
  if (!real)
    {
      errno = ENOSYS;
      return -1;
    }
  r = real (dfd, path, flags, mask, buf);
  fill_mnt_id (r, dfd, path, flags, mask, buf);
  return r;
}

typedef long (*syscall_fn) (long, ...);

long
syscall (long number, ...)
{
  static syscall_fn real;
  va_list ap;
  long a[6];
  long r;
  int i;

  va_start (ap, number);
  for (i = 0; i < 6; i++)
    a[i] = va_arg (ap, long);
  va_end (ap);
  if (!real)
    real = (syscall_fn) dlsym (RTLD_NEXT, "syscall");
  if (!real)
    {
      errno = ENOSYS;
      return -1;
    }
  if (number == SYS_pidfd_open && !pidfd_wait_works ())
    {
      errno = ENOSYS;
      return -1;
    }
  r = real (number, a[0], a[1], a[2], a[3], a[4], a[5]);
  if (number == SYS_statx)
    fill_mnt_id ((int) r, (int) a[0], (const char *) a[1], (int) a[2], (unsigned int) a[3], (struct statx *) a[4]);
  return r;
}
