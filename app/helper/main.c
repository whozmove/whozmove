// Whozmove Helper: starts one program for Whozmove, and waits for it. Whozmove starts this helper as its own in
// macOS's eyes, and the helper starts the program as the helper's, so macOS asks for a folder (Documents, Desktop,
// Downloads, a removable or network volume) in the helper's name, and the program and everything it starts (git's
// hooks, a Deploy command's tools) read only the folders you allowed the helper. Apple's own programs, git among them,
// can't ask macOS for a folder themselves: without the helper, macOS would refuse them there without a word.
//   Whozmove Helper <program> <arguments…>    with descriptor 3 a socket Whozmove reads the program's pid from
// It runs a program only for Whozmove: the process at the socket's other end must be the one that started it, signed
// as Whozmove is (StartedByWhozmove). It asks macOS for nothing itself, has no entitlements, and runs with the hardened
// runtime (tools/bundle.sh). The program, and all it starts, runs in a sandbox that sends no Apple Event
// (Sandbox.h), so nothing Whozmove starts controls another app, and macOS never asks you whether it may.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#include <Security/Security.h>
#include <sandbox.h>
#include <bsm/libbsm.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <spawn.h>
#include <stddef.h>
#include <stdlib.h>
#include <sys/resource.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/wait.h>
#include <unistd.h>
#include "Sandbox.h"

extern char **environ;

// The socket Whozmove opened for the program's pid: the first descriptor after the standard three.
static const int kReport = 3;
static volatile pid_t program;

// A request to stop (Quit in Activity Monitor, a hangup) goes on to the program and all it started, its group; the
// helper itself ends once the program has.
static void PassOn(int signal) {
    if (program > 0) killpg(program, signal);
}

// Whether a socket end has no name: a socket pair's ends never do, while a connection to a listening socket has its
// path at one end or the other (its peer's, for the end that connected; its own, for the end the listener accepted).
static int Unnamed(int fd, int peer) {
    struct sockaddr_un address = {0};
    socklen_t size = sizeof address;
    int got = peer ? getpeername(fd, (struct sockaddr *)&address, &size)
                   : getsockname(fd, (struct sockaddr *)&address, &size);
    return got == 0 && address.sun_family == AF_UNIX
           && (size <= offsetof(struct sockaddr_un, sun_path) || !address.sun_path[0]);
}

// Whether the process at the socket's other end started this helper and is Whozmove: signed as this helper is
// (its designated requirement: with a Developer ID, Apple's rule naming the developer's team; ad hoc, the id alone),
// with Whozmove's id in place of the helper's, which is Whozmove's with ".helper" after it. So a folder you allowed
// Whozmove Helper is used only for a program Whozmove asked for, never one another program started it for. The socket
// must be a socket pair, the one Whozmove makes for each start: a program Whozmove started (when the helper couldn't be
// used) could otherwise connect to a socket Whozmove listens on, or accept Whozmove's connection to one it listens on,
// and start the helper with that, as Whozmove's child, with Whozmove at the other end.
static int StartedByWhozmove(void) {
    if (!Unnamed(kReport, 0) || !Unnamed(kReport, 1)) return 0;
    audit_token_t token;
    socklen_t size = sizeof token;
    if (getsockopt(kReport, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &size) != 0 || size != sizeof token) return 0;
    if (audit_token_to_pid(token) != getppid()) return 0;
    int whozmove = 0;
    SecCodeRef me = NULL, parent = NULL;
    SecRequirementRef own = NULL, wanted = NULL;
    CFDictionaryRef info = NULL;
    CFStringRef ownText = NULL;
    CFMutableStringRef text = NULL;
    CFDataRef tokenData = CFDataCreate(NULL, (const UInt8 *)&token, sizeof token);
    const void *keys[] = {kSecGuestAttributeAudit}, *values[] = {tokenData};
    CFDictionaryRef guest = CFDictionaryCreate(NULL, keys, values, 1, &kCFTypeDictionaryKeyCallBacks,
                                               &kCFTypeDictionaryValueCallBacks);
    if (SecCodeCopySelf(kSecCSDefaultFlags, &me) || SecCodeCopyDesignatedRequirement(me, kSecCSDefaultFlags, &own)
        || SecRequirementCopyString(own, kSecCSDefaultFlags, &ownText)
        || SecCodeCopySigningInformation((SecStaticCodeRef)me, kSecCSDefaultFlags, &info))
        goto done;
    CFStringRef id = CFDictionaryGetValue(info, kSecCodeInfoIdentifier);
    if (!id || !CFStringHasSuffix(id, CFSTR(".helper"))) goto done;
    CFStringRef appId = CFStringCreateWithSubstring(NULL, id, CFRangeMake(0, CFStringGetLength(id) - 7));
    CFStringRef from = CFStringCreateWithFormat(NULL, NULL, CFSTR("identifier \"%@\""), id);
    CFStringRef to = CFStringCreateWithFormat(NULL, NULL, CFSTR("identifier \"%@\""), appId);
    text = CFStringCreateMutableCopy(NULL, 0, ownText);
    CFIndex replaced = CFStringFindAndReplace(text, from, to, CFRangeMake(0, CFStringGetLength(text)), 0);
    CFRelease(appId);
    CFRelease(from);
    CFRelease(to);
    if (replaced != 1 || SecRequirementCreateWithString(text, kSecCSDefaultFlags, &wanted)
        || SecCodeCopyGuestWithAttributes(NULL, guest, kSecCSDefaultFlags, &parent))
        goto done;
    whozmove = SecCodeCheckValidity(parent, kSecCSDefaultFlags, wanted) == errSecSuccess;
done:
    if (me) CFRelease(me);
    if (parent) CFRelease(parent);
    if (own) CFRelease(own);
    if (wanted) CFRelease(wanted);
    if (info) CFRelease(info);
    if (ownText) CFRelease(ownText);
    if (text) CFRelease(text);
    CFRelease(guest);
    CFRelease(tokenData);
    return whozmove;
}

int main(int argc, char **argv) {
    // Run any other way (opened from Finder, with no program named, or by anything but Whozmove), it runs nothing.
    if (argc < 2 || fcntl(kReport, F_GETFD) == -1 || !StartedByWhozmove()) return 64;
    fcntl(kReport, F_SETFD, FD_CLOEXEC);
    // sandbox_init is deprecated, with nothing public in its place for a program to sandbox itself and what it starts,
    // and still works on every macOS Whozmove runs on (15 to 27). Refused (unless a sandbox it's already in denies
    // Apple Events), the helper runs nothing and ends with HELPER_NO_SANDBOX, so Whozmove starts the program without it,
    // with none of your permissions, in the same sandbox where it can (Processes.m).
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wdeprecated-declarations"
    // A refusal is printed on its errors as well as given back, and those are the program's own (a Deploy's log): they
    // go nowhere meanwhile.
    char *refused = NULL;
    int errors = dup(2), quiet = open("/dev/null", O_WRONLY);
    if (quiet >= 0) dup2(quiet, 2);
    int sandboxed = sandbox_init(NO_APPLE_EVENTS, 0, &refused);
    if (errors >= 0) dup2(errors, 2);
    if (errors >= 0) close(errors);
    if (quiet >= 0) close(quiet);
    if (sandboxed != 0) {
        sandbox_free_error(refused);
        if (!AppleEventsDeniedAlready(getpid())) return HELPER_NO_SANDBOX;
    }
#pragma clang diagnostic pop

    // Every signal held until the program's pid is known, so one that comes as it starts is passed on, not lost.
    sigset_t all, none;
    sigfillset(&all);
    sigemptyset(&none);
    sigprocmask(SIG_SETMASK, &all, NULL);
    struct sigaction passOn = {.sa_handler = PassOn};
    sigemptyset(&passOn.sa_mask);
    const int passed[] = {SIGHUP, SIGINT, SIGTERM, SIGQUIT};
    for (size_t i = 0; i < sizeof passed / sizeof *passed; i++) sigaction(passed[i], &passOn, NULL);

    // In a process group of its own, so Whozmove stops the program and what it started by its pid, as it always has,
    // and only what the program takes on: its own output, errors and input, and nothing else this helper has open.
    // It starts with signals as a new program has them. And it isn't started as its own, so macOS counts this helper
    // as responsible for it.
    posix_spawnattr_t attributes;
    posix_spawnattr_init(&attributes);
    // In macOS's background band when the helper is (Whozmove put it there as it started), before it runs a single
    // instruction: started suspended, put in the band, then let go, as Whozmove starts a tool there.
    errno = 0;
    int priority = getpriority(PRIO_DARWIN_PROCESS, 0);
    int background = errno == 0 && priority != 0;
    posix_spawnattr_setflags(&attributes, POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_SETSIGMASK | POSIX_SPAWN_SETSIGDEF
                                          | POSIX_SPAWN_CLOEXEC_DEFAULT
                                          | (background ? POSIX_SPAWN_START_SUSPENDED : 0));
    posix_spawnattr_setpgroup(&attributes, 0);
    posix_spawnattr_setsigmask(&attributes, &none);
    posix_spawnattr_setsigdefault(&attributes, &all);
    posix_spawn_file_actions_t files;
    posix_spawn_file_actions_init(&files);
    for (int fd = 0; fd <= 2; fd++) posix_spawn_file_actions_addinherit_np(&files, fd);
    pid_t pid = 0;
    int failed = posix_spawn(&pid, argv[1], &files, &attributes, argv + 1, environ);
    posix_spawn_file_actions_destroy(&files);
    posix_spawnattr_destroy(&attributes);
    if (failed == 0 && background) {
        setpriority(PRIO_DARWIN_PROCESS, pid, PRIO_DARWIN_BG);
        kill(pid, SIGCONT);
    }
    program = failed == 0 ? pid : 0;

    // Whozmove learns the program's pid, or why it didn't start, then the helper lets go of the program's output, so
    // whoever reads it sees its end as the program closes it.
    int report[2] = {program, failed};
    ssize_t written;
    do written = write(kReport, report, sizeof report);
    while (written == -1 && errno == EINTR);
    close(kReport);
    if (failed) return 127;
    int nothing = open("/dev/null", O_RDWR);
    for (int fd = 0; fd <= 2; fd++) dup2(nothing, fd);
    if (nothing > 2) close(nothing);
    sigprocmask(SIG_SETMASK, &none, NULL);

    // It ends as the program did: its exit code, or 128 plus the signal that ended it, as a shell says it. It never
    // raises that signal on itself, so a program that crashes never leaves a crash report naming the helper.
    int status = 0;
    while (waitpid(pid, &status, 0) == -1)
        if (errno != EINTR) return 127;
    return WIFEXITED(status) ? WEXITSTATUS(status) : 128 + (WIFSIGNALED(status) ? WTERMSIG(status) : 0);
}
