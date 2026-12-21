// StartedBy: which session started another by itself, from what Claude Code records (ClaudeCodeFacts.h): a teammate's
// arguments, the process a `claude` runs under, and a starter's transcript answering its `claude … --bg`. Plain
// functions, so the rules are tested without sessions. Nothing guesses from timing or folders: a session nothing names
// was started by nobody here.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// The session that started one, or nil: the lead its arguments name (a teammate in a pane of its own), else the
// session it runs under (`above`, one run from that session's shell) unless its arguments resume or continue a
// conversation that already existed (a copy of it, which the session above didn't start), else the session whose
// transcript started its job (`startersByJob`, job id -> session, for a session in the background, `job`). Never
// itself.
NSString *StartedByOf(NSString *sessionId, NSArray<NSString *> *arguments, NSString *above, NSString *job,
                      NSDictionary<NSString *, NSString *> *startersByJob);

// The name a lead gave a teammate it put in a pane of its own, from its arguments, for its row in place of the folder's
// stand-in its registry entry has (`nameSource`); nil for any other session, or a name that isn't plain words.
NSString *TeammateName(NSArray<NSString *> *arguments, NSString *nameSource);

// Whether a program ends the walk up from a `claude` to the session it runs under: one inside an app bundle (a
// terminal app, `….app/Contents/…`), which a session's shell may have started directly, and every session typed in it
// after that is its own, never that session's.
BOOL EndsStarterWalk(NSString *programPath);

// Whether a shell command runs `claude` with `--bg` in one of its steps (split at ;, &&, || and |), as a session that
// starts a session in the background runs it.
BOOL StartsInBackground(NSString *command);

// What a part of a transcript says about the sessions it started in the background: {calls: [the ids of the Bash calls
// in it that run `claude … --bg`], jobs: [the job ids Claude Code answered those calls with, in order, each call
// answering one for each `claude --bg` it ran]}. `calls` are the ids already known from earlier parts, as a call's
// result can come in a later read than the call. Looks at no tool result unless a call is known or in this part, and
// then reads only those that name one of them. Read on the transcripts' queue.
NSDictionary *StartedNews(NSData *chunk, NSUInteger end, NSSet<NSString *> *calls);

// Adds that news to a session's transcript state: `bgCalls` and `startedJobs`, the newest 50 of each. On the main
// thread.
void AddStartedNews(NSMutableDictionary *state, NSDictionary *news);

// Whether kept parts of a transcript state are these, each the kind AddStartedNews makes, for a kept read taken back.
BOOL StartedPartsFit(NSDictionary *found);
