// Checkouts: keeps each listed checkout's git status and branch PR fresh.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "Checkouts.h"
#import "Row.h"
#import "Log.h"
#import "Git.h"
#import "GitHub.h"
#import "CheckoutWatch.h"
#import "NextSteps.h"

// What a read finds that goes to the page as part of a row's checkout, apart from the PR: cleared before each read's
// results go in, so nothing a failed read couldn't confirm stays up.
static NSArray<NSString *> *ReadKeys(void) {
    return @[@"changes", @"ahead", @"behind", @"upstream", @"remotes", @"base", @"baseRef", @"aheadOfBase",
             @"newFiles", @"filesStaged", @"filesPartly", @"filesUnstaged", @"headAt"];
}

BOOL CheckoutReadDue(BOOL watched, BOOL settled, NSTimeInterval since, BOOL activeSince, NSTimeInterval quietEvery) {
    BOOL timely = since >= 20 || (activeSince && since >= 2);
    return watched ? (settled && (activeSince || since >= 20)) || since >= quietEvery : timely;
}

NSSet<NSString *> *VisitedCheckouts(NSArray<Row *> *rows) {
    NSMutableSet<NSString *> *visited = [NSMutableSet set], *runIn = [NSMutableSet set];
    for (Row *row in rows) {
        if ([row.git[@"root"] isKindOfClass:NSString.class]) [runIn addObject:row.git[@"root"]];
        if ([row.workGit[@"root"] isKindOfClass:NSString.class]) [visited addObject:row.workGit[@"root"]];
    }
    [visited minusSet:runIn];
    return visited;
}

BOOL CheckoutVisitReadDue(NSTimeInterval readAt, NSTimeInterval editedAt, NSTimeInterval firstUnreadAt,
                          NSTimeInterval turnEndedAt, BOOL stepToTake, NSTimeInterval branchMovedAt,
                          NSTimeInterval cameAt, NSTimeInterval now) {
    if (readAt <= 0) return YES;
    if (editedAt > readAt && CheckoutSettled(now - editedAt, now - (firstUnreadAt > 0 ? firstUnreadAt : now)))
        return YES;
    if (turnEndedAt > readAt && stepToTake) return YES;
    // A checkout's files land after its HEAD, so the branch is given the same 2s a burst of edits is.
    if (branchMovedAt > 0 && CheckoutSettled(now - branchMovedAt, now - branchMovedAt)) return YES;
    // Come to after a read a minute old or more, as it was then: a read just before isn't made again later on.
    return cameAt > readAt && cameAt - readAt >= 60;
}

BOOL CheckoutHasStepToTake(NSDictionary *checkout, id branch) {
    return AnyStepOffered(checkout, branch) || ([checkout[@"checkedAt"] doubleValue] > 0 && !checkout[@"changes"]);
}

BOOL BranchHasOwnPR(NSString *branch, NSString *base) {
    return [branch isKindOfClass:NSString.class] && ![branch isEqual:base];
}

// How long after a push, or a session's work, a branch's pull request is still asked once a minute, and how often a
// quiet one is asked while you look, in seconds.
static const NSTimeInterval kPRBusyFor = 300, kPRQuietEvery = 900;

BOOL BranchPRDue(NSString *branch, NSString *base, NSString *lookedUp, NSTimeInterval since, NSTimeInterval sincePush,
                 BOOL looking, NSTimeInterval sinceActive) {
    if (!BranchHasOwnPR(branch, base)) return NO;
    if (![lookedUp isEqual:branch]) return YES;
    if (since < 60) return NO;
    // Since the last look-up, or in the last 5 minutes.
    BOOL (^recent)(NSTimeInterval) = ^BOOL(NSTimeInterval ago) { return ago < kPRBusyFor || ago < since; };
    return recent(sincePush) || (looking && (recent(sinceActive) || since >= kPRQuietEvery));
}

BOOL BranchPushed(NSDictionary *before, NSDictionary *after) {
    NSNumber *wasUp = before[@"upstream"], *up = after[@"upstream"];
    NSNumber *wasAhead = before[@"ahead"], *ahead = after[@"ahead"];
    if (![wasUp isKindOfClass:NSNumber.class] || ![up isKindOfClass:NSNumber.class]
        || ![wasAhead isKindOfClass:NSNumber.class] || ![ahead isKindOfClass:NSNumber.class] || !up.boolValue)
        return NO;
    if (!wasUp.boolValue || ahead.integerValue < wasAhead.integerValue) return YES;
    NSNumber *wasHead = before[@"headAt"], *head = after[@"headAt"];
    return ahead.integerValue == 0 && [wasHead isKindOfClass:NSNumber.class] && [head isKindOfClass:NSNumber.class]
        && ![wasHead isEqual:head];
}


@interface Checkouts ()
// Per checkout (git root), what's known about it. Touched on the main thread only; git and gh run on the queue.
@property (strong) NSMutableDictionary<NSString *, NSDictionary *> *known;
@property (strong) NSMutableSet<NSString *> *reading;  // the checkouts being read now
@property (strong) NSMutableSet<NSString *> *dueNow;   // read on the next refresh, whatever the time (readSoon:)
@property (strong) NSMutableSet<NSString *> *prDueNow;  // their PR looked up on the next refresh (prSoon:)
// When each checkout's git status reads last saw its branch pushed (BranchPushed), in seconds since 1970. Kept here,
// not in what's known of it, which the page gets as the row's checkout.
@property (strong) NSMutableDictionary<NSString *, NSNumber *> *pushedAt;
// The branch each checkout's last git status read was made on (NSNull for none), so a switch between two reads isn't
// taken for a push.
@property (strong) NSMutableDictionary<NSString *, id> *pushReadOn;
// Each checkout's CheckoutFileChanges and CheckoutRefChanges as its last read started, and each repo's (by its main
// checkout) remotes and base branch, which hardly ever change, kept with its CheckoutRepoChanges as they were read:
// {at, remoteNames, baseBranch}.
@property (strong) NSMutableDictionary<NSString *, NSArray<NSNumber *> *> *seen;
@property (strong) NSMutableDictionary<NSString *, NSNumber *> *listedAt;  // when each was last listed
// When each was first seen to have changed since its last read started (a visited one: an edit there newer than that
// read), until its next read starts (CheckoutSettled).
@property (strong) NSMutableDictionary<NSString *, NSNumber *> *unreadSince;
// When each checkout's row last became the one you're on, and which it was at the last refresh.
@property (strong) NSMutableDictionary<NSString *, NSNumber *> *cameAt;
// When each visited checkout's last read started: an edit, a turn's end with a step to take, or a commit that lands
// while a read is out (gh can take seconds) is newer than that, so it's read again, where the time the read ended
// would hide it.
@property (strong) NSMutableDictionary<NSString *, NSNumber *> *readFrom;
// The branch each visited checkout's last read started on (NSNull for none), and when its `.git` was first seen naming
// another since: a branch switched by a shell command is read for, with no git run to notice it.
@property (strong) NSMutableDictionary<NSString *, id> *readBranch;
@property (strong) NSMutableDictionary<NSString *, NSNumber *> *branchMovedAt;
@property (copy) NSString *wasOn;
@property (readwrite, copy) NSDictionary<NSString *, NSNumber *> *visitedEditedAt;
@property (strong) NSMutableDictionary<NSString *, NSDictionary *> *repos;
@property (strong) dispatch_queue_t queue;
@end

@implementation Checkouts

- (instancetype)init {
    if (!(self = [super init])) return nil;
    self.known = [NSMutableDictionary dictionary];
    self.reading = [NSMutableSet set];
    self.dueNow = [NSMutableSet set];
    self.prDueNow = [NSMutableSet set];
    self.pushedAt = [NSMutableDictionary dictionary];
    self.pushReadOn = [NSMutableDictionary dictionary];
    self.seen = [NSMutableDictionary dictionary];
    self.listedAt = [NSMutableDictionary dictionary];
    self.unreadSince = [NSMutableDictionary dictionary];
    self.cameAt = [NSMutableDictionary dictionary];
    self.readFrom = [NSMutableDictionary dictionary];
    self.readBranch = [NSMutableDictionary dictionary];
    self.branchMovedAt = [NSMutableDictionary dictionary];
    self.repos = [NSMutableDictionary dictionary];
    self.queue = dispatch_queue_create("whozmove.checkouts", DISPATCH_QUEUE_SERIAL);
    self.looksUpPRs = YES;
    self.looking = YES;
    return self;
}

- (NSDictionary *)stateOf:(NSString *)root {
    return self.known[root];
}

- (void)readSoon:(NSString *)root {
    if (root) [self.dueNow addObject:root];
}

- (void)prSoon:(NSString *)root {
    if (root) [self.prDueNow addObject:root];
}

- (void)cameTo:(NSString *)root at:(NSTimeInterval)at {
    if (root && at > self.cameAt[root].doubleValue) self.cameAt[root] = @(at);
}

- (BOOL)checking {
    return self.reading.count > 0;
}

// Keeps each listed checkout's real state fresh, for the row's next steps. Once macOS tells its changes
// (CheckoutWatch), git status is read only after something in it has changed since its last read, once those changes
// settle: 2s after the latest, or 10s after the first, while an agent keeps writing (CheckoutSettled), and 20s on while
// no session is at work there (CheckoutReadDue). A commit an agent just made moves its refs, so it's read 2s on, and
// isn't shown against the uncommitted changes from before it. And every half hour or so anyway, in case an event was
// missed (CheckoutQuietEvery). A checkout macOS doesn't tell of is read every 20s, and within 2s of any activity by a
// session working there (a tool call, Claude stopping). While the next steps are on (Show Next Steps), the branch's PR
// (state, checks, reviews) is read as soon as the branch changes, once the branch is on GitHub (one never pushed has
// none), and then as BranchPRDue says: once a minute for 5 minutes after a push, and while you look, once a minute
// while a session works there, else every 15 minutes. gh reads about 28 MB each time it starts, so a branch nobody
// pushes or looks at isn't asked about at all.
// A checkout a session outside any checkout only visits, as the last it edited files in, while no session runs there
// (VisitedCheckouts), isn't watched and has no timer: it's read once at first, then when a session whose edits last
// landed there edits there, or ends a turn while it has a step to take, when its branch changes, and as you come to its
// row (CheckoutVisitReadDue), with its PR asked at each of those reads alone. So a repo no session works in runs no
// git, whatever is written in it.
- (void)refreshFor:(NSArray<Row *> *)sessions {
    NSString *gh = GhPath();
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    NSMutableDictionary<NSString *, id> *branches = [NSMutableDictionary dictionary];  // root -> branch or NSNull
    NSMutableDictionary<NSString *, NSNumber *> *activity = [NSMutableDictionary dictionary];  // root -> latest, in s
    for (Row *row in sessions) {
        NSDictionary *git = row.workGit ?: row.git;
        if (![git isKindOfClass:NSDictionary.class] || ![git[@"root"] isKindOfClass:NSString.class]) continue;
        branches[git[@"root"]] = git[@"branch"] ?: NSNull.null;
        double latest = MAX(row.stageAt.doubleValue,
                            MAX(row.lastReplyAt.doubleValue, row.outcomeAt.doubleValue)) / 1000;
        activity[git[@"root"]] = @(MAX(latest, [activity[git[@"root"]] doubleValue]));
    }
    // A visited checkout's edits and turns are those of every session whose edits last landed there, wherever it runs.
    NSSet<NSString *> *visited = VisitedCheckouts(sessions);
    NSMutableDictionary<NSString *, NSNumber *> *editedAt = [NSMutableDictionary dictionary];
    NSMutableDictionary<NSString *, NSNumber *> *turnEndedAt = [NSMutableDictionary dictionary];
    for (Row *row in sessions) {
        NSString *root = row.workGit[@"root"] ?: row.workRoot;
        if (![root isKindOfClass:NSString.class] || ![visited containsObject:root]) continue;
        editedAt[root] = @(MAX(row.workEditedAt / 1000, [editedAt[root] doubleValue]));
        turnEndedAt[root] = @(MAX(row.lastReplyAt.doubleValue / 1000, [turnEndedAt[root] doubleValue]));
    }
    self.visitedEditedAt = editedAt;
    if (self.onRoot && ![self.onRoot isEqual:self.wasOn]) self.cameAt[self.onRoot] = @(now);
    self.wasOn = self.onRoot;
    NSMutableSet<NSString *> *watching = [NSMutableSet setWithArray:branches.allKeys];
    [watching minusSet:visited];
    WatchCheckouts(@"checkouts", watching);
    // A checkout no session works in any longer is forgotten a minute after it was last listed, so a row missing for a
    // moment, or a session started again there, finds it as it was.
    for (NSString *root in branches) self.listedAt[root] = @(now);
    for (NSString *root in self.listedAt.allKeys)
        if (!branches[root] && now - self.listedAt[root].doubleValue > 60) {
            [self.listedAt removeObjectForKey:root];
            [self.known removeObjectForKey:root];
            [self.seen removeObjectForKey:root];
            [self.unreadSince removeObjectForKey:root];
            [self.cameAt removeObjectForKey:root];
            [self.readFrom removeObjectForKey:root];
            [self.readBranch removeObjectForKey:root];
            [self.branchMovedAt removeObjectForKey:root];
            [self.pushedAt removeObjectForKey:root];
            [self.pushReadOn removeObjectForKey:root];
            [self.prDueNow removeObject:root];
        }
    BOOL prs = self.looksUpPRs, looking = self.looking;
    for (NSString *root in branches) {
        if ([self.reading containsObject:root]) continue;
        NSDictionary *known = self.known[root];
        id branch = branches[root];
        BOOL isVisited = [visited containsObject:root];
        // On the base branch, as last read, there's no PR of its own to keep: another branch's from before a switch,
        // or one whose look-up landed just after it, goes at once, with no gh, so a session that waits on its PR
        // never takes it (PRWakes).
        if (!BranchHasOwnPR(branch, known[@"base"]) && (known[@"pr"] || known[@"prBranch"])) {
            NSMutableDictionary *entry = [known mutableCopy];
            [entry removeObjectsForKeys:@[@"pr", @"prBranch"]];
            self.known[root] = known = entry;
        }
        double checkedAt = [known[@"checkedAt"] doubleValue];
        BOOL watched = !isVisited && CheckoutWatched(root);
        NSArray *counts = @[@(CheckoutFileChanges(root)), @(CheckoutRefChanges(root))];
        BOOL changed = ![self.seen[root] isEqualToArray:counts];
        BOOL treeDue, prDue;
        if (isVisited) {
            // Known only from a read: one that never finished counts as none.
            double readAt = checkedAt > 0 ? self.readFrom[root].doubleValue : 0, edited = [editedAt[root] doubleValue];
            if (edited <= readAt) [self.unreadSince removeObjectForKey:root];
            else if (!self.unreadSince[root]) self.unreadSince[root] = @(now);
            id readOn = self.readBranch[root];
            if (!readOn || [readOn isEqual:branch]) [self.branchMovedAt removeObjectForKey:root];
            else if (!self.branchMovedAt[root]) self.branchMovedAt[root] = @(now);
            treeDue = CheckoutVisitReadDue(readAt, edited, self.unreadSince[root].doubleValue,
                                           [turnEndedAt[root] doubleValue], CheckoutHasStepToTake(known, branch),
                                           self.branchMovedAt[root].doubleValue, self.cameAt[root].doubleValue, now)
                || [self.dueNow containsObject:root];
            // Its PR goes with its reads alone, never on the minute's clock; one known for another branch than the
            // one it's on now (switched by a shell command, which isn't an edit) goes at once, with no gh, so a
            // session waiting on its PR never takes the old branch's.
            prDue = treeDue && prs && gh && BranchHasOwnPR(branch, known[@"base"]);
            if (!prDue && known[@"prBranch"] && ![known[@"prBranch"] isEqual:branch]) {
                NSMutableDictionary *entry = [known mutableCopy];
                [entry removeObjectsForKeys:@[@"pr", @"prBranch"]];
                self.known[root] = known = entry;
            }
        } else {
            if (!changed) [self.unreadSince removeObjectForKey:root];
            else if (!self.unreadSince[root]) self.unreadSince[root] = @(now);
            BOOL settled = changed && CheckoutSettled(now - CheckoutChangedAt(root),
                                                      now - self.unreadSince[root].doubleValue);
            treeDue = CheckoutReadDue(watched, settled, now - checkedAt, [activity[root] doubleValue] > checkedAt,
                                      CheckoutQuietEvery(root))
                || [self.dueNow containsObject:root];
            // The branch's PR is only for the next steps, so it isn't looked up while they're off, nor on the repo's
            // base branch, as last read, where they never offer one (BranchPRDue).
            NSNumber *pushAt = self.pushedAt[root];
            prDue = prs && gh && BranchPRDue(branch, known[@"base"], known[@"prBranch"],
                                             now - [known[@"prCheckedAt"] doubleValue],
                                             pushAt ? now - pushAt.doubleValue : INFINITY, looking,
                                             now - [activity[root] doubleValue]);
            // Create PR pointed at: asked now, unless it just was.
            if ([self.prDueNow containsObject:root] && prs && gh && BranchHasOwnPR(branch, known[@"base"])
                && now - [known[@"prCheckedAt"] doubleValue] >= 10)
                prDue = YES;
        }
        [self.prDueNow removeObject:root];
        if (!treeDue && !prDue) continue;
        [self.reading addObject:root];
        if (treeDue) {
            if (isVisited) {
                self.readFrom[root] = @(now);
                self.readBranch[root] = branch;
                [self.branchMovedAt removeObjectForKey:root];
            }
            [self.dueNow removeObject:root];
            [self.unreadSince removeObjectForKey:root];
            self.seen[root] = counts;
        }
        // The repo's remotes and base branch, as last read, while nothing they come from has changed since, as macOS
        // tells it; asked again by a read that comes with nothing changed, the one every half hour or so in case an
        // event was missed, and kept only from a read whose checkout was watched as it started.
        NSString *repo = ProjectRoot(root) ?: root;
        NSUInteger repoAt = CheckoutRepoChanges(root);
        NSDictionary *kept = watched && changed && [self.repos[repo][@"at"] isEqual:@(repoAt)] ? self.repos[repo] : nil;
        // A PR's turn alone leaves the checkout's state as it was read last.
        BOOL upstreamKnown = [known[@"upstream"] boolValue];
        dispatch_async(self.queue, ^{
            NSDictionary *tree = treeDue ? FetchCheckoutState(root, kept[@"remoteNames"]) : nil;
            NSDictionary *counts = tree ? FetchChangeCounts(root, kept[@"baseBranch"]) : nil;
            // A branch never pushed (no upstream on a remote, no copy on one) has no PR to ask GitHub for.
            BOOL pushed = [branch isKindOfClass:NSString.class]
                && ((treeDue ? [tree[@"upstream"] boolValue] : upstreamKnown) || BranchOnRemote(root, branch));
            BOOL prFound = NO;
            id pr = prDue && pushed ? FetchBranchPR(gh, root, branch, &prFound) : nil;
            dispatch_async(dispatch_get_main_queue(), ^{
                [self.reading removeObject:root];
                if (watched && tree[@"remoteNames"] && counts[@"baseBranch"])
                    self.repos[repo] = @{@"at": @(repoAt), @"remoteNames": tree[@"remoteNames"],
                                         @"baseBranch": counts[@"baseBranch"]};
                NSMutableDictionary *entry = [self.known[root] mutableCopy] ?: [NSMutableDictionary dictionary];
                NSTimeInterval at = NSDate.date.timeIntervalSince1970;
                // A failed git status (worktree removed, repo moved) clears what was known rather than
                // leaving old changes up; a detached HEAD has no branch PR, so drop the previous branch's.
                if (treeDue) {
                    id before = entry[@"changes"];
                    // A push seen between this read and the one before it, on the same branch (none from a read
                    // that failed, which confirms nothing, nor across a switch), for the pull request's look-ups that
                    // follow it (BranchPRDue). A fast-forward pull can't be told from a commit and its push, so it
                    // counts as one too: a few more look-ups for 5 minutes.
                    NSMutableDictionary *read = [NSMutableDictionary dictionary];
                    if (tree && counts) {
                        [read addEntriesFromDictionary:tree];
                        [read addEntriesFromDictionary:counts];
                    }
                    id readOn = branch ?: NSNull.null;
                    if (entry[@"checkedAt"] && entry[@"changes"] && read.count
                        && [self.pushReadOn[root] isEqual:readOn] && BranchPushed(entry, read))
                        self.pushedAt[root] = @(at);
                    self.pushReadOn[root] = readOn;
                    [entry removeObjectsForKeys:ReadKeys()];
                    for (NSDictionary *part in @[tree ?: @{}, counts ?: @{}])
                        for (NSString *key in part)
                            if ([ReadKeys() containsObject:key]) entry[key] = part[key];
                    if (before && ![before isEqual:entry[@"changes"]])
                        PanelLog(@"checkout %@: %@ -> %@ uncommitted changes", root.lastPathComponent, before,
                                 entry[@"changes"] ?: @"?");
                    entry[@"checkedAt"] = @(at);
                }
                // The base branch has no PR of its own to show either (BranchHasOwnPR, with the base this read found),
                // so the one a launch's first read may ask for, before the base is known, goes too.
                if (!BranchHasOwnPR(branch, entry[@"base"])) [entry removeObjectsForKeys:@[@"pr", @"prBranch"]];
                else if (!pushed && prs && gh) {
                    // Not on GitHub: it has no PR, as gh would say (so Create PR is there as soon as it's pushed),
                    // and an old branch's goes at once.
                    entry[@"pr"] = NSNull.null;
                    entry[@"prBranch"] = branch;
                    if (prDue) entry[@"prCheckedAt"] = @(at);
                } else if (prDue) {
                    // Asked again when it's next due (BranchPRDue) even when gh couldn't answer (a visited
                    // checkout's, at its next read); a PR known for another branch is dropped rather than shown
                    // against this one.
                    if (prFound) entry[@"pr"] = pr;
                    else if (![entry[@"prBranch"] isEqual:branch]) [entry removeObjectForKey:@"pr"];
                    entry[@"prBranch"] = branch;
                    entry[@"prCheckedAt"] = @(at);
                }
                NSMutableDictionary *was = [self.known[root] mutableCopy], *now = [entry mutableCopy];
                [was removeObjectsForKeys:@[@"checkedAt", @"prCheckedAt"]];
                [now removeObjectsForKeys:@[@"checkedAt", @"prCheckedAt"]];
                self.known[root] = entry;
                if (![was isEqual:now] && self.changed) self.changed();
            });
        });
    }
}

@end
