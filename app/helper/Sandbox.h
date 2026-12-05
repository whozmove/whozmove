// Sandbox: what every program Whozmove starts may never do, for Whozmove Helper (app/helper/main.c) and for
// app/shared/Processes.m, which starts a program the same way while the helper can't be used.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#ifndef WHOZMOVE_SANDBOX_H
#define WHOZMOVE_SANDBOX_H
#include <unistd.h>

// The programs that take more rights than yours which a program Whozmove runs may still start, each by its full path.
// macOS refuses every set-user-id program in a sandbox, whatever the sandbox allows, so each of these starts outside
// it. That's safe for these read-only tools: each only reads and reports (processes, disk quotas, the way to a host),
// starts no other program and sends no Apple Event, and macOS ignores the DYLD_ variables for a set-user-id program,
// so nothing of the caller's is loaded into one. No other is let out. sudo, su, login and newgrp run any command
// they're given, and crontab, at and batch schedule one, which would then run outside the sandbox, free to send Apple
// Events. atq and atrm stay refused with them, read-only as atq looks: it does whatever at does when started by that
// name, which any program starting it may give it, and macOS lets a program out by its path, never by that name. (atq
// is the same file as atrm, and at the same file as batch.) tests/sandboxed.sh reads these lines, one rule to each and
// nothing else on them, so the tests run where the same tools are let out.
#define READ_ONLY_TOOLS \
    " (allow process-exec (literal \"/bin/ps\") (with no-sandbox))" \
    " (allow process-exec (literal \"/usr/bin/top\") (with no-sandbox))" \
    " (allow process-exec (literal \"/usr/bin/quota\") (with no-sandbox))" \
    " (allow process-exec (literal \"/usr/sbin/traceroute\") (with no-sandbox))" \
    " (allow process-exec (literal \"/usr/sbin/traceroute6\") (with no-sandbox))"

// Send another app an Apple Event, so a Deploy command, a repo's git hook or anything else Whozmove runs can't control
// other apps, and macOS never asks you whether it may. Everything else is as it was, but for the set-user-id programs,
// which no sandbox lets start, and of which only the read-only tools above start, outside it. A sandbox is handed to
// every process started under it and can't be lifted.
#define NO_APPLE_EVENTS "(version 1) (allow default) (deny appleevent-send)" READ_ONLY_TOOLS

// How Whozmove Helper ends when macOS refused it that sandbox, so it ran nothing: apart from every other refusal (64),
// so the line under the header says why.
#define HELPER_NO_SANDBOX 65

// Whether the sandbox `pid` is already in denies it Apple Events (macOS's own answer, without logging the question):
// macOS refuses a sandbox inside another, so in one already (a test's), a program is started there only when that one
// keeps Apple Events from it too.
extern int sandbox_check(pid_t pid, const char *operation, int type, ...);
static inline int AppleEventsDeniedAlready(pid_t pid) {
    return sandbox_check(pid, "appleevent-send", 0x40000000) == 1;
}

#endif
