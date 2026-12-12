# Builds libunix.a, the C stubs of OCaml's unix library (POSIX systems only,
# which includes Cygwin and WSL).
# This directory is copied into the runtime tree, so ROOTDIR is its parent,
# which must already be configured.  The source lists follow upstream's
# otherlibs/unix/Makefile.

ROOTDIR = ..
include $(ROOTDIR)/Makefile.build_config

COMMON_C_SOURCES = $(addsuffix .c, \
  access addrofstr chdir chmod cst2constr cstringv execv execve execvp fsync \
  mkdir exit getaddrinfo getcwd gethost gethostname getnameinfo getproto \
  getserv gmtime mmap_ba putenv rmdir socketaddr strofaddr time unlink)

UNIX_C_SOURCES = $(addsuffix _unix.c, \
  accept bind channels close connect dup envir errmsg getpeername getpid \
  getsockname gettimeofday isatty link listen lockf lseek mmap open pipe \
  read readlink realpath rename select sendrecv shutdown sleep socket \
  socketpair sockopt stat symlink times truncate unixsupport utimes write)

UNIX_C_SOURCES += $(addsuffix .c, \
  alarm chown chroot closedir dup2 fchmod fchown fcntl fork ftruncate \
  getegid geteuid getgid getgr getgroups getlogin getppid getpw getuid \
  initgroups itimer kill mkfifo nice opendir readdir rewinddir setgid \
  setgroups setsid setuid signals spawn termios umask wait)

obj = $(patsubst %.c,%.$(O),$(COMMON_C_SOURCES) $(UNIX_C_SOURCES))

CFLAGS = $(OC_CFLAGS) $(OC_CPPFLAGS) -DCAML_BUILDING_UNIX -I.

all: libunix.$(A)

%.$(O): %.c
	$(CC) -c $(CFLAGS) $(OUTPUTOBJ)$@ $<

libunix.$(A): $(obj)
	$(call MKLIB,$@,$^)

.PHONY: all clean
clean:
	rm -f *.o libunix.a
