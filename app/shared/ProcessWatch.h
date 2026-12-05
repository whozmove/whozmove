// ProcessWatch: tells when a process ends, or is paused or carried on (Ctrl+Z, then fg), from the kernel, so what lists
// it is read again then, rather than on a clock.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// Watches these processes, by pid, for `watcher`, alongside the ones other watchers asked for, and stops watching any
// no watcher asks for any more; the same list again costs nothing. A process asked for that has already ended is
// counted once, as if it had ended while watched. Main thread only.
void WatchProcesses(NSString *watcher, NSSet<NSNumber *> *pids);
// How many times, since the app started, a watched process ended, was paused (Ctrl+Z) or was carried on: a reader keeps
// the number it read at, taken as its read starts, and reads again once it has moved. Other signals a process is sent
// (a command it ran ending, its terminal resized) aren't counted. Main thread only.
NSUInteger ProcessEvents(void);
