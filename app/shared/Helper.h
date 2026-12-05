// Helper: Whozmove Helper's copy in Whozmove's folder, put in place, checked before each start, and why it can't be
// used. Processes.m starts programs through it.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// The copy's program, checked, to start a program through; nil when it can't be used (HelperProblem says why).
NSString *HelperToRun(void);
// The helper ran nothing (it refused this copy of Whozmove, or crashed: HelperRefused; macOS refused it its sandbox:
// HelperNoSandbox), or couldn't be started (posix_spawn's error), while the program started without it: it isn't used
// again until Try Again.
enum { HelperRefused = -1, HelperNoSandbox = -2 };
void HelperRanNothing(int startError);
// Whozmove Helper, which every program but Betterleaks' look at files starts through (Processes.m's Spawn): its copy in
// Whozmove's folder put in place and checked now, rather than at the first program; why it can't be used, in plain
// words, or nil while it can; whether only getting Whozmove again would mend it (it carries none, or a broken one);
// whether a restart will (a new version is in place on disk); and a fresh try, after one refused to run anything.
void PutHelperInPlaceNow(void);
NSString *HelperProblem(void);
BOOL HelperNeedsWhozmoveAgain(void);
BOOL HelperAwaitsRestart(void);
void HelperTryAgain(void);
