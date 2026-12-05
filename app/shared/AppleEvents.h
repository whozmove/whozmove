// AppleEvents: asking another app things, and telling it what to do, with Apple events of Whozmove's own rather than
// AppleScript, which may run only on the main thread. Plain helpers, any app's: each module keeps its app's own codes.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// A property of the app (`of` nil) or of one of its things, as an Apple event names it.
NSAppleEventDescriptor *AppleEventProperty(FourCharCode code, NSAppleEventDescriptor *of);
// Every element of a class in `of` (the app itself when nil), as an Apple event names them.
NSAppleEventDescriptor *AppleEventEvery(FourCharCode cls, NSAppleEventDescriptor *of);
// The element at `index` (1 the first, as AppleScript counts) of a class in `of` (the app itself when nil): an app's
// front window, which is its first, where it has no property for it.
NSAppleEventDescriptor *AppleEventElement(FourCharCode cls, NSInteger index, NSAppleEventDescriptor *of);
// Asks the process `pid` for what `specifier` names, waiting `timeout` seconds at most, and never asking you anything:
// without your leave to control it (macOS asks the first time a script tells it something), there's just no answer.
// Its answer, or nil. It blocks only the thread it's on, so it can run off the main thread.
NSAppleEventDescriptor *AskQuietly(pid_t pid, NSAppleEventDescriptor *specifier, NSTimeInterval timeout);
// Asks the process `pid` the same way for a property of every element of a class in `of` (the app itself when nil):
// each as text, in their order, or nil without an answer.
NSArray<NSString *> *AskEvery(pid_t pid, FourCharCode cls, FourCharCode property, NSAppleEventDescriptor *of,
                              NSTimeInterval timeout);
// Asks the same way for what `specifier` names when it's a list (a property of a property of every element), read the
// same way: each item as text, in their order. Only a flat list: a list's items that are lists come back empty.
NSArray<NSString *> *AskList(pid_t pid, NSAppleEventDescriptor *specifier, NSTimeInterval timeout);
// One Apple event to the process `pid`, waiting `timeout` seconds at most: its answer (the null descriptor when it
// gives none), or nil with why in `status`.
NSAppleEventDescriptor *SendAppleEvent(pid_t pid, AEEventClass eventClass, AEEventID eventId,
                                       NSAppleEventDescriptor *object, NSAppleEventDescriptor *data,
                                       NSTimeInterval timeout, OSStatus *status);
// Whether macOS lets Whozmove send `pid` Apple events: noErr, -1743 (not allowed) or, when `ask` is NO and you
// haven't been asked yet, errAEEventWouldRequireUserConsent. Asking waits for your answer.
// Each of these sends nothing, as if not allowed (nil, -1743), while Whozmove may not act on other apps
// (MayActOnOtherApps: this run's home isn't surely yours).
OSStatus AutomationPermission(pid_t pid, BOOL ask);
