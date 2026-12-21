// Opened: the plain functions of a session's ask for a new tab (ask-panel.sh open-tab) and of the record of which
// session asked for which: its words, the folders it may name, its folder checked, the terminal it opens in, the row's
// card, and the record kept and read back. TabOpener.m does what they decide; nothing here asks anything of the app.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import "Host.h"

// How long a record is kept once its session was last seen listed, in ms: 3 days, as an ended session's row is kept.
extern const double kOpenedKeptForMs;

// A session's ask waiting on its row for your Open: when it was asked (ms since 1970, which the card's press names),
// the new session's first message, the folder it opens in (a real path) and whether that's the session's own, the
// terminal it opens in, by name; whether that folder isn't trusted for the agent yet, so the card's press trusts it
// too; and whether its trust is still being checked (the card shows only once it's known), whether your press is
// opening it now, whether it was found at your press not to be the folder the card showed any more (`changed`: nothing
// was trusted or opened, and only Not Now is left), the new session's id once your press names it (so a Not Now while
// it opens can give that start up), and why the last try couldn't, for Try Again.
@interface TabAsk : NSObject
@property (assign) double at;
@property (copy) NSString *words, *folder, *terminal, *problem, *tabId;
@property (assign) BOOL own, trust, checking, opening, changed;
@end

// The new session's first message as the session sent it, base64 (ask-panel.sh's words64), as a start takes words
// (StartWords: trimmed, and clipped to the most a start carries); empty when there's none or it can't be read.
NSString *TabAskWords(id words64);
// Why a session's words (as TabAskWords gives them, trimmed again here) can't be a new session's first message, said to
// the session in plain words; nil when they can. They are only ever words to the new session, so a first character
// that makes them a flag (-), a slash command (/) or a shell line (!) is turned away, however the agent's command is
// put together: a session's words never run as a command under a plain Open.
NSString *TabWordsWhyNot(NSString *words);

// The folders a session's tab may open in, as real paths: its repo's main checkout and its own checkout (its row's
// `git`), and the repo's worktrees (`worktrees`, as the repo's own records list them); outside git, the session's own
// folder alone. Empty for a session with no folder.
NSArray<NSString *> *TabPlaces(NSDictionary *git, NSString *cwd, NSArray<NSString *> *worktrees);
// Why a tab can't open in the folder asked for (`asked`, nil for the session's own, `cwd`), said to the session in plain
// words; nil when it can, with the folder's real path in `place`. A folder named must be there, and in one of `places`
// (TabPlaces).
NSString *TabFolderWhyNot(NSString *asked, NSString *cwd, NSArray<NSString *> *places, NSString **place);
// Whether the folder an ask's card showed (`shown`, a real path; `own` when it's the session's own, `cwd`) is no longer
// where the ask would open now: it no longer passes TabFolderWhyNot for the session, or its real path has become
// another, as when the folder was swapped for a link after the session asked. Checked at your press, before anything is
// trusted or opened, so the press only ever acts on the folder the card showed.
BOOL TabFolderChanged(NSString *shown, BOOL own, NSString *cwd, NSArray<NSString *> *places);

// The terminal a tab opens in: the one the asking session runs in (`own`, the host its row runs in) when it's one of
// those Whozmove opens tabs in (`terminals`, the core's startTerminals), else the one new conversations open in
// (`picked`); nil with neither.
id<CommandHost> TabTerminal(id<Host> own, NSArray<id<CommandHost>> *terminals, id<CommandHost> picked);

// The row's `tabAsk` for an ask waiting, once its folder's trust is known: {at, words, folder, path, terminal, trust,
// opening, changed, problem}, `folder` only when it isn't the session's own, `path` (the folder's full path, the home
// folder as ~) only on a card that trusts it, each of the last four only when it holds; nil while its trust is still
// being checked.
NSDictionary *TabAskShown(TabAsk *ask);

// The file a record is kept in, in Whozmove's opened folder: the new session's id, as JSON.
NSString *OpenedRecordName(NSString *sessionId);
// The record kept once a tab has opened, {sessionId, openedBy, folder, at}: the new session, the session that asked
// for it, where it opened, and when (ms since 1970). Read back, nil for one that isn't whole, whose ids aren't plain
// (IsPlainId) or are the same, whose folder isn't a full path, or that's in a file not named for its session (`file`).
NSDictionary *OpenedRecord(NSString *sessionId, NSString *openedBy, NSString *folder, double at);
NSDictionary *OpenedRecordRead(id record, NSString *file);
// Whether a record whose session was last seen listed at `seenAt` goes at `now` (both ms since 1970).
BOOL OpenedGone(double seenAt, double now);
