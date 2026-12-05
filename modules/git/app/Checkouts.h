// Checkouts: keeps each listed checkout's git status and branch PR fresh.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

@class Row;

// Whether a checkout's git status is due a read, `since` seconds after its last: every 20s, and 2s after a session's
// activity there (`activeSince`), when it isn't `watched`; watched, once what changed in it since its last read has
// `settled` (CheckoutSettled), and 20s on while no session is at work there (a dev server writing in an idle agent's
// folder), and every `quietEvery` seconds anyway. Plain, for the tests.
BOOL CheckoutReadDue(BOOL watched, BOOL settled, NSTimeInterval since, BOOL activeSince, NSTimeInterval quietEvery);

// The checkouts these rows only visit: each one a row outside any checkout goes by (`workGit`, the last it edited files
// in) that no row runs in (`git`). Such a checkout is read only as CheckoutVisitReadDue says, and its row's checkout
// says `visited`, so the changes module counts it after those reads. Plain, for the tests.
NSSet<NSString *> *VisitedCheckouts(NSArray<Row *> *rows);

// Whether a checkout only visited (VisitedCheckouts), its last read started at `readAt` (0 for none), is due a read,
// all in seconds since 1970: at once with no read yet; once an edit there (`editedAt`, the latest of the sessions whose
// edits last landed there) newer than that read has settled, `firstUnreadAt` being when one was first seen unread
// (CheckoutSettled); once one of them ends a turn after it (`turnEndedAt`) while the checkout has a step to take
// (`stepToTake`: CheckoutHasStepToTake), as a commit, push or pull request a shell command made there isn't an edit;
// 2s after its branch, as its `.git` names it, was first seen to differ from the one that read was made on
// (`branchMovedAt`, 0 while it doesn't), so a branch switched by a shell command isn't shown with the old one's counts;
// and once you've come to its row (`cameAt`: it became the one you're on, or its changes were opened) after a read a
// minute old or more. Nothing else: no file event, timer or session's work elsewhere. Plain, for the tests.
BOOL CheckoutVisitReadDue(NSTimeInterval readAt, NSTimeInterval editedAt, NSTimeInterval firstUnreadAt,
                          NSTimeInterval turnEndedAt, BOOL stepToTake, NSTimeInterval branchMovedAt,
                          NSTimeInterval cameAt, NSTimeInterval now);

// Whether a checkout, as last read (`checkout`, on `branch`), has a step to take: Commit, Push, Publish or Create PR
// (AnyStepOffered, the next steps' rule), or a read that couldn't confirm its tree (`checkedAt` with no `changes`: git
// failed or timed out), which is tried again at the next turn's end rather than left showing nothing. Plain, for the
// tests.
BOOL CheckoutHasStepToTake(NSDictionary *checkout, id branch);

// Whether a checkout's branch can have a pull request of its own, to look up and keep: a branch, and not the repo's
// base branch (`base`, its default, as last read), which pull requests go into rather than come from, and the next
// steps never offer Create PR there. Plain, for the tests.
BOOL BranchHasOwnPR(NSString *branch, NSString *base);

// Whether a checkout's branch is due its pull request's look-up, `since` seconds after the last: at once for a branch
// other than the one last looked up (`lookedUp`); and, a minute or more after the last, while a push was seen there
// since that look-up or in the last 5 minutes (`sincePush` seconds ago, BranchPushed), whoever's looking; and, while
// you're `looking` (at the Mac, the panel showing), while a session worked there since then or in the last 5 minutes
// (`sinceActive` seconds ago), else every 15 minutes. Nothing timed while you aren't looking, as nobody sees the
// answer: a pull request opened after a push is found within the minute, and one opened on GitHub's site with no push
// here within 15 minutes while you look, or as you come back once that's due. Never for a branch that can't have a PR
// of its own (BranchHasOwnPR). Plain, for the tests.
BOOL BranchPRDue(NSString *branch, NSString *base, NSString *lookedUp, NSTimeInterval since, NSTimeInterval sincePush,
                 BOOL looking, NSTimeInterval sinceActive);

// Whether a checkout's branch was pushed between two of its git status reads (`before` and `after`, as Checkouts keeps
// them): it newly follows a branch on GitHub, or is fewer commits ahead of the one it follows, or its last commit moved
// and it's level with that one now (a commit and its push made together, which one read may see as one; a fast-forward
// pull looks the same). Never with no read before, or either read one that couldn't confirm the checkout; Checkouts
// asks it only of two reads on the same branch, as a switch can look like a push too. Plain, for the tests.
BOOL BranchPushed(NSDictionary *before, NSDictionary *after);

@interface Checkouts : NSObject
// Starts the git and gh reads that are due for the checkouts these sessions work in, and for those they only visit
// (VisitedCheckouts) by their own rule.
- (void)refreshFor:(NSArray<Row *> *)sessions;
// What's known about a checkout (its git root): {changes, ahead, behind, upstream, remotes, added, removed, base,
// aheadOfBase, newFiles, filesStaged, filesPartly, filesUnstaged, pr, prBranch, checkedAt, prCheckedAt}, or nil before
// its first read.
- (NSDictionary *)stateOf:(NSString *)root;
// Has the checkout read again on the next refresh, as something has just changed it.
- (void)readSoon:(NSString *)root;
// Has the checkout's branch's pull request looked up on the next refresh, unless it was in the last 10 seconds: you
// pointed at Create PR, so what it offers goes by GitHub's answer now. Only for a checkout a session works in (a
// visited one's is asked with its reads), and only while it's looked up at all (looksUpPRs, gh there, a branch that can
// have a PR of its own).
- (void)prSoon:(NSString *)root;
// The checkout of the row you're on, as last listed: a visited one is read as you come to it (CheckoutVisitReadDue).
@property (copy) NSString *onRoot;
// The checkouts these sessions only visit (VisitedCheckouts), as of the last refresh, each with when a session whose
// edits last landed there last edited there, in seconds since 1970 (0 for unknown): the one place that's worked out.
@property (readonly) NSDictionary<NSString *, NSNumber *> *visitedEditedAt;
// You came to a checkout's row at `at` (seconds since 1970) some other way: its changes opened.
- (void)cameTo:(NSString *)root at:(NSTimeInterval)at;
// Whether each branch's pull request is looked up: not while the next steps, which go by it, are switched off (Show
// Next Steps).
@property (atomic, assign) BOOL looksUpPRs;
// Whether you're looking: at the Mac, with the panel showing. While you aren't, a branch's pull request is asked only
// after a push or a branch switch there (BranchPRDue).
@property (atomic, assign) BOOL looking;
// Whether any read is still out. A test run waits until none is.
@property (readonly) BOOL checking;
// Called on the main thread when a git or gh read lands with something new about a checkout (anything but when it was
// read), so the rows are read again to show it: the read that set it going had gone by then.
@property (copy) void (^changed)(void);
@end
