// Updates: whether a newer Whozmove is out, for a copy Homebrew installed (its receipt says from which tap), read from
// that tap's cask, Homebrew's copy on this Mac and GitHub's, the newer counting, against the app's own version. A
// build from a checkout never looks. It only says so: it never installs anything, and never runs brew. Looked at as
// the app opens, every 6 hours after, and at once when Homebrew's receipt changes, off the main thread, one look at a
// time. Once Homebrew has put a newer version in place of this copy, the app restarts into it (InstallModule), once per
// version.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

@class Row;

@interface Updates : NSObject
// Homebrew's folder, the app's own version (Info.plist's), and whether it's a build from a checkout (its build.json).
- (instancetype)initWithPrefix:(NSString *)prefix version:(NSString *)own fromCheckout:(BOOL)checkout;
// Where this copy runs from, its bundle: a version Homebrew put in restarts only the copy it replaced.
@property (copy) NSString *app;
// Reading GitHub's copy of the cask: one web request, with no sign-in and nothing of yours in it; nil for no answer.
@property (copy) NSString *(^fetch)(NSURL *url);
- (void)look;
// Whether a look is under way: its print mode waits until none is.
@property (readonly) BOOL working;
// Each tick: it looks again 6 hours after the last look, or at once when Homebrew's receipt has changed (its date, read
// once a minute), as it does when a version is put in from your terminal.
- (void)tick;
// What it found, on the main thread: {version, command}, a newer version out and the command that updates it; or
// {version, installed}, when Homebrew has put that newer one in and this copy is still the older one, to restart, with
// `stillOld` and this copy's version (`own`) when it has already restarted for that version and came up old (it never
// does by itself again for it), or `elsewhere`, where Homebrew's copy is, when this copy isn't the one Homebrew
// replaced ("" when that can't be read or isn't Whozmove, its name and bundle id this copy's, with `reinstall`, the
// command that puts it in again); or nil (none newer, not Homebrew's, no answer, or you put this version away).
// `onFound` hears when it changes.
@property (readonly) NSDictionary *found;
@property (copy) void (^onFound)(void);
// Your × on its line, for a version out: that version stays away, kept in Whozmove's folder (updates.json); a newer one
// shows again. A version installed isn't put away.
- (void)putAway:(NSString *)version;
// Noted as the app restarts into `version`, so a copy that comes up still old says so rather than restarting again.
// Whether it was kept: without it, the app doesn't restart by itself.
- (BOOL)restartingFor:(NSString *)version;
@end

// Where every release of Whozmove is downloaded from, for a copy Homebrew didn't install.
extern NSString *const kWhozmoveReleases;

// Whether version `a` comes before `b`, part by part (0.2.10 after 0.2.9).
BOOL VersionBefore(NSString *a, NSString *b);
// The newer version out for a copy at `own`, {version, tap, command}, or {version, tap, installed} when Homebrew's
// receipt already has a newer one in, or nil, with what it found in *said, for the log.
NSDictionary *NewerVersion(NSString *prefix, NSString *own, NSString *(^fetch)(NSURL *url), NSString **said);
// What a restart into the new version waits for, or nil when it can go: "request" while a row has a request the panel
// answers waiting, or a "Switch model?" question (one answered only in its terminal doesn't count); "session" while a
// change from the panel is going into a session (`changing`, as Send has it) or something else is under way (`busy`:
// sessions waiting to reload, a check of the hooks); "switches" while any session has a switch on, which a restart
// turns off until you turn it on again; "hidden" while the panel is hidden; and "panel" while you've used it in the
// last 5 seconds. A restart then would send the question back to the session's own prompt, cut a change off half-way,
// stop what you've let a session do by itself, or bring a hidden panel back.
NSString *RestartWaits(NSArray<Row *> *rows, BOOL (^changing)(Row *row), BOOL busy, BOOL switchesOn, BOOL panelShown,
                       BOOL panelInUse);
// `Whozmove --print-updates <case>…`, for the install module's tests: sample Homebrew folders and casks, and GitHub's
// copy from the case, for each what it finds, look by look through Updates itself; and what a restart waits for.
int PrintUpdates(NSArray<NSString *> *cases);
