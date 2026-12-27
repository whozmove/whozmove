// GitModule: the next steps' face for the core (Module): each row's checkout read (git status, the branch's pull
// request) and its PRs, the steps pressed on a row or in the changes view, the branches a pull request can go into,
// and a PR opened. And a waiting session's pull request, for the waits module (WakeSource, contracts/Wake.h).
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Cocoa/Cocoa.h>
#import "Module.h"
#import "Core.h"
#import "Rows.h"
#import "MenuBar.h"
#import "Page.h"
#import "Row.h"
#import "Checkouts.h"
#import "NextSteps.h"
#import "PullRequests.h"
#import "PRWakes.h"
#import "Wake.h"
#import "GitHub.h"
#import "Processes.h"
#import "CheckoutWatch.h"
#import "Printing.h"
#import "Git.h"
#import "LFSPointers.h"
#import "Links.h"
#import "Files.h"
#import "PanelWindow.h"
#import "Focus.h"

@interface GitModule : NSObject <Module, WakeSource>
@property (weak) Core *core;
@property (strong) PRWakes *prWakes;
@property (strong) Checkouts *checkouts;
@property (strong) NextSteps *nextSteps;
@property (strong) PullRequests *pullRequests;
@property (assign) NSTimeInterval lastChecked;  // when the PRs were last looked at
@end

// `Whozmove --print-watched <root>…`: starts telling those checkouts' changes (CheckoutWatch), then reads its standard
// input a line at a time. Each line names a change the test has just made; once macOS has told what it changed, it
// notes which checkouts' counts moved since the line before (files, refs, repo), each named by its last path component.
// Each line after one reading "branches", "<root>\t<branch>", notes whether that branch is on a remote
// (BranchOnRemote). Then when a git status read is due for sample states (CheckoutReadDue), how long each checkout is
// left while nothing in it seems to change (CheckoutQuietEvery), and when a burst of changes has settled for sample
// times (CheckoutSettled). Then when a checkout only visited is due a read (CheckoutVisitReadDue), whether sample
// checkouts have a step to take (CheckoutHasStepToTake), and which checkouts sample rows only visit
// (VisitedCheckouts). As JSON, then quit.
static int PrintWatched(NSArray<NSString *> *roots) {
    StartCheckoutWatch();
    WatchCheckouts(@"print", [NSSet setWithArray:roots]);
    void (^settle)(NSTimeInterval) = ^(NSTimeInterval seconds) {
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
    };
    settle(1);
    NSMutableArray *watched = [NSMutableArray array], *steps = [NSMutableArray array];
    NSMutableArray *branches = [NSMutableArray array];
    for (NSString *root in roots) [watched addObject:@[root.lastPathComponent, @(CheckoutWatched(root))]];
    NSArray *(^counts)(void) = ^NSArray * {
        NSMutableArray *all = [NSMutableArray array];
        for (NSString *root in roots)
            [all addObject:@[@(CheckoutFileChanges(root)), @(CheckoutRefChanges(root)), @(CheckoutRepoChanges(root))]];
        return all;
    };
    NSArray *before = counts();
    BOOL branchLines = NO;
    char buffer[4096];
    while (fgets(buffer, sizeof buffer, stdin)) {
        NSString *line = [@(buffer) stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet];
        NSArray *f = [line componentsSeparatedByString:@"\t"];
        if ([line isEqualToString:@"branches"]) { branchLines = YES; continue; }
        if (branchLines) {
            if (f.count >= 2) [branches addObject:@[[f[0] lastPathComponent], f[1], @(BranchOnRemote(f[0], f[1]))]];
            continue;
        }
        if (!line.length) continue;
        settle(1.5);
        NSArray *after = counts();
        NSMutableArray *moved = [NSMutableArray array];
        for (NSUInteger i = 0; i < roots.count; i++) {
            NSMutableArray *which = [NSMutableArray array];
            NSArray *names = @[@"files", @"refs", @"repo"];
            for (NSUInteger k = 0; k < 3; k++)
                if ([after[i][k] unsignedIntegerValue] > [before[i][k] unsignedIntegerValue])
                    [which addObject:names[k]];
            if (which.count)
                [moved addObject:[NSString stringWithFormat:@"%@: %@", [roots[i] lastPathComponent],
                                                            [which componentsJoinedByString:@" "]]];
        }
        [steps addObject:@[line, moved]];
        before = after;
    }
    // Watched or not, its changes settled or not (which only a watched one goes by), a few seconds and minutes after
    // the last read, with a session active there since.
    NSMutableArray *due = [NSMutableArray array];
    for (NSArray *c in @[@[@NO, @NO, @3, @YES], @[@NO, @NO, @3, @NO], @[@NO, @NO, @21, @NO], @[@YES, @NO, @21, @YES],
                         @[@YES, @YES, @1, @YES], @[@YES, @YES, @3, @NO], @[@YES, @YES, @21, @NO],
                         @[@YES, @NO, @3, @YES], @[@YES, @NO, @(kCheckoutQuietLeast - 1), @NO],
                         @[@YES, @NO, @(kCheckoutQuietLeast + 1), @NO]]) {
        BOOL told = [c[0] boolValue];
        NSString *what = told ? [c[1] boolValue] ? @"watched, settled" : @"watched, unsettled" : @"not watched";
        [due addObject:@[[NSString stringWithFormat:@"%@, %@s, %@", what, c[2],
                          [c[3] boolValue] ? @"active since" : @"quiet"],
                         @(CheckoutReadDue(told, [c[1] boolValue], [c[2] doubleValue], [c[3] boolValue],
                                           kCheckoutQuietLeast))]];
    }
    // A checkout only visited (VisitedCheckouts): when it's due a read, for sample times in seconds, 10000 being now.
    NSMutableArray *visits = [NSMutableArray array];
    // Each: the read's start, the edit, when it was first seen unread, the turn's end, a step to take, when the branch
    // was first seen switched, coming to it.
    for (NSArray *c in @[@[@"no read yet", @0, @0, @0, @0, @NO, @0, @0],
                         @[@"an edit since, settled", @9000, @9997, @9997, @0, @NO, @0, @0],
                         @[@"an edit since, still going", @9000, @9999, @9999, @0, @NO, @0, @0],
                         @[@"edits since, going on for 10s", @9000, @9999.5, @9990, @0, @NO, @0, @0],
                         @[@"an edit during the read, settled", @9990, @9993, @9993, @0, @NO, @0, @0],
                         @[@"a turn ended since, with a step to take", @9000, @0, @0, @9990, @YES, @0, @0],
                         @[@"a turn ended since, with none", @9000, @0, @0, @9990, @NO, @0, @0],
                         @[@"a turn ended before the read, with a step to take", @9000, @0, @0, @8990, @YES, @0, @0],
                         @[@"its branch switched, seen 1s ago", @9000, @0, @0, @0, @NO, @9999, @0],
                         @[@"its branch switched, seen 3s ago", @9000, @0, @0, @0, @NO, @9997, @0],
                         @[@"its row come to, 10s after a read", @9990, @0, @0, @0, @NO, @0, @9995],
                         @[@"its row come to, 200s after a read", @9800, @0, @0, @0, @NO, @0, @9995],
                         @[@"an hour idle since its last read", @6400, @6000, @6000, @6000, @YES, @0, @6000]])
        [visits addObject:@[c[0], @(CheckoutVisitReadDue([c[1] doubleValue], [c[2] doubleValue], [c[3] doubleValue],
                                                         [c[4] doubleValue], [c[5] boolValue], [c[6] doubleValue],
                                                         [c[7] doubleValue], 10000))]];
    // Whether a checkout, as last read, has a step to take (CheckoutHasStepToTake): only then does a turn's end read
    // one. Each read here is a good one (`checkedAt`, `changes`), but for the one that failed.
    NSMutableArray *offered = [NSMutableArray array];
    NSDictionary *read = @{@"checkedAt": @9000, @"changes": @0};
    NSDictionary *pushed = @{@"checkedAt": @9000, @"changes": @0, @"remotes": @1, @"upstream": @YES, @"base": @"main",
                             @"aheadOfBase": @2};
    NSDictionary *(^with)(NSDictionary *, NSDictionary *) = ^(NSDictionary *base, NSDictionary *more) {
        NSMutableDictionary *all = [base mutableCopy];
        [all addEntriesFromDictionary:more];
        return (NSDictionary *)all;
    };
    for (NSArray *c in @[@[@"nothing to commit or push", with(read, @{@"remotes": @1, @"upstream": @YES}), @"main"],
                         @[@"a file changed", with(read, @{@"changes": @1}), @"main"],
                         @[@"a new file", with(read, @{@"newFiles": @1}), NSNull.null],
                         @[@"a commit not pushed", with(read, @{@"remotes": @1, @"upstream": @YES, @"ahead": @1}),
                           @"main"],
                         @[@"a commit, no remote", with(read, @{@"aheadOfBase": @1}), @"try"],
                         @[@"a branch pushed, GitHub says no pull request", with(pushed, @{@"pr": NSNull.null}),
                           @"try"],
                         @[@"a branch pushed, not asked of GitHub yet", pushed, @"try"],
                         @[@"its pull request open", with(pushed, @{@"pr": @{@"state": @"OPEN"}}), @"try"],
                         @[@"its pull request merged", with(pushed, @{@"pr": @{@"state": @"MERGED"}}), @"try"],
                         @[@"its pull request closed", with(pushed, @{@"pr": @{@"state": @"CLOSED"}}), @"try"],
                         @[@"a read that failed", @{@"checkedAt": @9000}, @"main"],
                         @[@"no read yet", @{}, @"main"]])
        [offered addObject:@[c[0], @(CheckoutHasStepToTake(c[1], c[2]))]];
    // Which checkouts sample rows only visit: one runs in shop, one outside any checkout last edited in shop-try, and
    // one outside any last edited in shop, where a session runs.
    NSMutableArray<Row *> *sample = [NSMutableArray array];
    for (NSArray *c in @[@[@"/work/shop", NSNull.null], @[NSNull.null, @"/work/shop-try"],
                         @[NSNull.null, @"/work/shop"]]) {
        Row *row = [[Row alloc] initWithFields:@{}];
        if (c[0] != NSNull.null) row.git = @{@"root": c[0]};
        if (c[1] != NSNull.null) row.workGit = @{@"root": c[1]};
        [sample addObject:row];
    }
    NSArray *visited = [VisitedCheckouts(sample).allObjects sortedArrayUsingSelector:@selector(compare:)];
    // When changes since the last read have settled: seconds since the latest change, and since the first unread one.
    NSMutableArray *settles = [NSMutableArray array];
    for (NSArray *c in @[@[@0, @0], @[@1, @1], @[@1.9, @9.9], @[@2, @2], @[@1, @10], @[@0.5, @12]])
        [settles addObject:@[[NSString stringWithFormat:@"%@s since the latest, %@s since the first", c[0], c[1]],
                            @(CheckoutSettled([c[0] doubleValue], [c[1] doubleValue]))]];
    // How long each one is left while nothing seems to change: within its half hour and ten minutes, whatever its name.
    NSMutableArray *quiet = [NSMutableArray array];
    for (NSString *root in roots) {
        NSTimeInterval every = CheckoutQuietEvery(root);
        [quiet addObject:@[root.lastPathComponent, @((BOOL)(every >= kCheckoutQuietLeast
                                                             && every < kCheckoutQuietLeast + kCheckoutQuietSpread))]];
    }
    return PrintJSON(@{@"watched": watched, @"steps": steps, @"onRemote": branches, @"due": due,
                       @"quietEvery": @{@"least": @(kCheckoutQuietLeast), @"spread": @(kCheckoutQuietSpread),
                                        @"each within": quiet},
                       @"settle": @{@"after": @(kCheckoutSettle), @"most": @(kCheckoutSettleMost),
                                    @"samples": settles},
                       @"visited": @{@"due": visits, @"a step to take": offered, @"of sample rows": visited}});
}

// `Whozmove --print-pr-wakes <activity.json> <since>`: what a waiting session would be woken by on a pull request, from
// gh's answer as the file gives it, for a wait begun at `since` (ISO 8601): the events kept from it, then the wakes
// without comments and with them, and what the row says it waits on. As JSON, then quit.
static int PrintPRWakes(NSArray<NSString *> *arguments) {
    NSDictionary *activity = arguments.count ? AsRecord(ReadJSON(arguments[0])) : nil;
    double since = arguments.count > 1 ? TimestampMs(arguments[1]) : 0;
    if (!activity || !AsText(activity[@"url"])) {
        fprintf(stderr, "--print-pr-wakes: give gh's answer as a JSON file, with its url, and when the wait began\n");
        return 2;
    }
    NSMutableArray *(^listed)(NSArray<Wake *> *) = ^NSMutableArray *(NSArray<Wake *> *wakes) {
        NSMutableArray *out = [NSMutableArray array];
        for (Wake *wake in wakes)
            [out addObject:@{@"kind": wake.kind, @"says": wake.says, @"facts": wake.facts, @"at": @(wake.at)}];
        return out;
    };
    PRWakes *wakes = [PRWakes new];
    Row *row = [Row new];
    row.sessionId = @"s-sample";
    row.checkout = @{@"pr": @{@"url": activity[@"url"] ?: @"", @"number": activity[@"number"] ?: @0, @"state": @"OPEN"}};
    [wakes watch:row since:since options:@{}];
    [wakes took:activity for:activity[@"url"] ?: @""];
    NSArray *without = listed([wakes wakesFor:row.sessionId]);
    [wakes watch:row since:since options:@{@"comments": @YES}];
    [wakes took:activity for:activity[@"url"] ?: @""];
    NSArray *with = listed([wakes wakesFor:row.sessionId]);
    WaitOn *on = [wakes waitsOn:row];
    Row *closed = [Row new];
    closed.sessionId = @"s-merged";
    NSURL *sibling = [[[NSURL URLWithString:activity[@"url"]] URLByDeletingLastPathComponent]
                      URLByAppendingPathComponent:@"9"];
    closed.checkout = @{@"pr": @{@"url": sibling.absoluteString ?: @"", @"number": @9, @"state": @"MERGED"}};
    return PrintJSON(@{@"events": PRActivityEvents(activity), @"wakes": without, @"wakes with comments": with,
                       @"waits on": @{@"says": on.says ?: NSNull.null, @"spoken": on.spoken ?: NSNull.null,
                                      @"on": on.on ?: NSNull.null, @"cant": on.cant ?: NSNull.null},
                       @"waits on a merged one": [wakes waitsOn:closed] ? @"yes" : @"nothing"});
}

// `Whozmove --print-pr-due`: for sample states, whether a checkout's branch can have a pull request of its own, kept
// or dropped at once (BranchHasOwnPR: the branch and the repo's base branch as last read), and whether it's due its
// look-up (BranchPRDue: those, the branch last looked up, how long ago, and with a session at work there while you
// look, which asks as often as anything does; then quiet, away, and after a push); whether two reads saw a push
// (BranchPushed); and how many times a quiet branch is asked in made-up hours, each starting long after its last
// look-up. As JSON, then quit.
static int PrintPRDue(void) {
    id none = NSNull.null;
    NSString *(^named)(id) = ^NSString *(id name) { return [name isKindOfClass:NSString.class] ? name : @"none"; };
    NSMutableArray *own = [NSMutableArray array], *due = [NSMutableArray array];
    for (NSArray *c in @[@[@"main", @"main"], @[@"fix-cart", @"main"], @[@"main", none], @[@"main", @"develop"],
                         @[none, @"main"]])
        [own addObject:@[[NSString stringWithFormat:@"%@ (base %@)", named(c[0]), named(c[1])],
                         @(BranchHasOwnPR(AsText(c[0]), AsText(c[1])))]];
    for (NSArray *c in @[@[@"main", @"main", @"main", @61], @[@"main", @"main", @"fix-cart", @5],
                         @[@"fix-cart", @"main", @"fix-cart", @30], @[@"fix-cart", @"main", @"fix-cart", @61],
                         @[@"fix-cart", @"main", @"main", @5], @[@"main", none, none, @0],
                         @[@"main", none, @"main", @61], @[@"main", @"develop", @"main", @61],
                         @[none, @"main", @"main", @61]])
        [due addObject:@[[NSString stringWithFormat:@"%@ (base %@, looked up for %@, %@s ago)", named(c[0]),
                          named(c[1]), named(c[2]), c[3]],
                         @(BranchPRDue(AsText(c[0]), AsText(c[1]), AsText(c[2]), [c[3] doubleValue], INFINITY, YES,
                                       0))]];
    // fix-cart, looked up for itself `since` seconds ago: [what's going on, since, last push or nil, looking, a
    // session's last work or nil], those last two as seconds ago.
    NSMutableArray *when = [NSMutableArray array];
    for (NSArray *c in @[@[@"quiet, looking", @61, none, @YES, none], @[@"quiet, looking", @899, none, @YES, none],
                         @[@"quiet, looking", @900, none, @YES, none],
                         @[@"a session at work, looking", @30, none, @YES, @0],
                         @[@"a session at work, away", @61, none, @NO, @0],
                         @[@"a session's work 4 min ago, looking", @61, none, @YES, @240],
                         @[@"a session's work 6 min ago, looked up since", @61, none, @YES, @360],
                         @[@"back after 10 min away, a session's work meanwhile", @600, none, @YES, @120],
                         @[@"quiet, away", @3600, none, @NO, none],
                         @[@"pushed 30s ago, away", @61, @30, @NO, none],
                         @[@"pushed 30s ago, looked up 20s ago", @20, @30, @NO, none],
                         @[@"pushed 6 min ago, looked up 2 min ago, away", @120, @360, @NO, none],
                         @[@"pushed 6 min ago, not looked up since, away", @500, @360, @NO, none],
                         @[@"pushed 30s ago, on the base branch", @61, @30, @YES, @0]]) {
        BOOL base = [c[0] hasSuffix:@"on the base branch"];
        [when addObject:@[[NSString stringWithFormat:@"%@ (looked up %@s ago)", c[0], c[1]],
                          @(BranchPRDue(base ? @"main" : @"fix-cart", @"main", base ? @"main" : @"fix-cart",
                                        [c[1] doubleValue], c[2] == none ? INFINITY : [c[2] doubleValue],
                                        [c[3] boolValue], c[4] == none ? INFINITY : [c[4] doubleValue]))]];
    }
    // Two reads of a checkout, the one before and this one: {upstream, ahead, headAt}.
    NSMutableArray *pushes = [NSMutableArray array];
    NSDictionary *(^read)(BOOL, NSInteger, NSInteger) = ^NSDictionary *(BOOL up, NSInteger ahead, NSInteger head) {
        return @{@"upstream": @(up), @"ahead": @(ahead), @"headAt": @(head)};
    };
    for (NSArray *c in @[@[@"published (first push)", read(NO, 0, 100), read(YES, 0, 100)],
                         @[@"pushed 2 of 3", read(YES, 3, 100), read(YES, 1, 100)],
                         @[@"committed and pushed together", read(YES, 0, 100), read(YES, 0, 160)],
                         @[@"committed", read(YES, 0, 100), read(YES, 1, 160)],
                         @[@"nothing moved", read(YES, 1, 100), read(YES, 1, 100)],
                         @[@"its upstream gone", read(YES, 1, 100), read(NO, 0, 100)],
                         @[@"no read before", @{}, read(YES, 0, 100)],
                         @[@"a read that failed", read(YES, 2, 100), @{}]])
        [pushes addObject:@[c[0], @(BranchPushed(c[1], c[2]))]];
    // An hour, a second at a time, asking whenever it's due: [what's going on, looking, pushed as it starts, a session
    // at work all along].
    NSMutableArray *hours = [NSMutableArray array];
    for (NSArray *c in @[@[@"away", @NO, @NO, @NO], @[@"looking, quiet", @YES, @NO, @NO],
                         @[@"looking, just after a push", @YES, @YES, @NO],
                         @[@"away, just after a push", @NO, @YES, @NO],
                         @[@"looking, a session at work", @YES, @NO, @YES]]) {
        NSInteger asks = 0;
        double asked = -1000;
        for (int t = 0; t < 3600; t++)
            if (BranchPRDue(@"fix-cart", @"main", @"fix-cart", t - asked, [c[2] boolValue] ? t : INFINITY,
                            [c[1] boolValue], [c[3] boolValue] ? 0 : INFINITY)) {
                asks++;
                asked = t;
            }
        [hours addObject:@[c[0], @(asks)]];
    }
    return PrintJSON(@{@"hasOwnPR": own, @"prDue": due, @"prDueWhen": when, @"pushed": pushes,
                       @"asksInAnHour": hours});
}

@implementation GitModule

+ (NSString *)moduleName {
    return @"git";
}

+ (NSDictionary<NSString *, PrintMode> *)printModes {
    return @{@"--print-watched": ^(Core *core, NSArray *a) { return PrintWatched(a); },
             @"--print-pr-wakes": ^(Core *core, NSArray *a) { return PrintPRWakes(a); },
             @"--print-pr-due": ^(Core *core, NSArray *a) { return PrintPRDue(); }};
}

// Git LFS's pointers, answered to a git Whozmove runs (GitReads starts git with it).
+ (NSDictionary<NSString *, HelperRun> *)helperRuns {
    return @{kLFSPointersFlag: ^int(Core *core, NSArray<NSString *> *arguments) {
        return LFSPointersRun(stdin, stdout);
    }};
}

- (instancetype)initWithCore:(Core *)core {
    if (!(self = [super init])) return nil;
    self.core = core;
    // What a print run prints never depends on the network.
    if (core.printing) NeverAskGitHub = YES;
    self.checkouts = [Checkouts new];
    __weak Core *weakCore = core;
    self.checkouts.changed = ^{ [weakCore.rows readSoon]; };
    self.nextSteps = [[NextSteps alloc] initWithCore:core];
    self.pullRequests = [PullRequests new];
    self.pullRequests.core = core;
    self.prWakes = [PRWakes new];
    self.prWakes.pullRequests = self.pullRequests;
    return self;
}

// A new PR link in a session's record has its state asked at once, rather than with the next check. And each listed
// checkout's changes are told from now on, so git runs only for the ones that changed (CheckoutWatch).
- (void)launch {
    StartCheckoutWatch();
    __weak PullRequests *pullRequests = self.pullRequests;
    for (id<AgentWork> agent in [self.core agentsThat:@protocol(AgentWork)])
        agent.onPRLinks = ^{ [pullRequests check]; };
}

- (NSDictionary<NSString *, void (^)(NSDictionary *)> *)messages {
    __weak typeof(self) weakSelf = self;
    return @{
        @"gitStep": ^(NSDictionary *msg) { [weakSelf.nextSteps takeStep:msg]; },
        @"gitWays": ^(NSDictionary *msg) { [weakSelf.nextSteps commitMenu:msg]; },
        // Create PR pointed at: its branches, and the branch's own pull request asked again, so what it offers goes by
        // GitHub's answer now, however long ago that was last asked.
        @"prBranches": ^(NSDictionary *msg) {
            [weakSelf.nextSteps branchesFor:msg];
            Row *row = weakSelf.core.rows.byId[msg[@"sessionId"]];
            [weakSelf.checkouts prSoon:(row.workGit ?: row.git)[@"root"]];
        },
        @"openPR": ^(NSDictionary *msg) {
            NSURL *url = [NSURL URLWithString:msg[@"url"]];
            if ([url.scheme isEqualToString:@"https"]) OpenInOtherApp(url);
        },
    };
}

#pragma mark The rows

- (void)rows:(NSArray<Row *> *)rows phase:(RowPhase)phase {
    switch (phase) {
        case RowPhaseCheckout: return [self checkoutsOf:rows];
        case RowPhaseWork:
            for (Row *row in rows) row.prs = [self.pullRequests prsFor:row];
            return;
        case RowPhaseDetails: return;
        case RowPhaseListed: return;
    }
}

- (BOOL)working {
    return self.checkouts.checking;
}

// The PRs due a check, every 10s; and each row's checkout, which what's counted of its changes goes by (the commits
// waiting, say). The git and gh reads run alongside; what they find shows in the rows from a later read on.
- (void)checkoutsOf:(NSArray<Row *> *)rows {
    self.pullRequests.rows = rows;
    // What gh is asked on a timer is for your eyes, so it waits while you aren't at the Mac or the panel is hidden
    // (from the menu bar; flicked off the screen's edge it's still yours to pull back), and what came due meanwhile is
    // asked as you come back.
    BOOL looking = self.core.window.shown && AtTheMac();
    self.checkouts.looking = looking;
    self.pullRequests.looking = looking;
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    if (now - self.lastChecked >= 10) {
        self.lastChecked = now;
        [self.pullRequests check];
    }
    // Branches' PRs are looked up only while the next steps, which go by them, are on (Show Next Steps).
    if (self.core.menuBar) self.checkouts.looksUpPRs = self.core.menuBar.showsNextSteps;
    // As last listed (these rows aren't marked yet), the row you're on, and when each row's changes were last opened
    // (the changes view, from its numbers): a checkout only visited is read as you come to it either way, so an ended
    // session's row, which can't be the one you're on, still has a press that brings its numbers up to date.
    NSString *onRoot = nil;
    for (Row *row in self.core.rows.byId.allValues) {
        NSString *root = (row.workGit ?: row.git)[@"root"];
        if (row.focused) onRoot = root;
        double opened = [row.changes[@"openedAt"] doubleValue] / 1000;
        if (root && opened > 0) [self.checkouts cameTo:root at:opened];
    }
    self.checkouts.onRoot = onRoot;
    [self.checkouts refreshFor:rows];
    NSDictionary<NSString *, NSNumber *> *visited = self.checkouts.visitedEditedAt;
    for (Row *row in rows) {
        NSString *root = (row.workGit ?: row.git)[@"root"];  // the checkout its row is about (Rows' addCheckoutTo:)
        NSDictionary *state = root ? [self.checkouts stateOf:root] : nil;
        if (!state) continue;
        // Marked for the changes module, which counts a visited one only after its reads, and once the edits there
        // settle by when they last landed (rows.md).
        if (visited[root]) {
            NSMutableDictionary *marked = [state mutableCopy];
            marked[@"visited"] = @{@"editedAt": visited[root]};
            state = marked;
        }
        row.checkout = state;
    }
}

#pragma mark Waking a session that waits

// Its watched pull requests asked of gh once a minute each, as long as a session waits on them.
- (void)tick {
    if (!self.core.printing) [self.prWakes check];
}

- (WaitOn *)waitsOn:(Row *)row {
    return [self.prWakes waitsOn:row];
}

- (BOOL)watch:(Row *)row since:(double)since options:(NSDictionary *)options {
    return [self.prWakes watch:row since:since options:options];
}

- (void)unwatch:(NSString *)sessionId {
    [self.prWakes unwatch:sessionId];
}

- (NSArray<Wake *> *)wakesFor:(NSString *)sessionId {
    return [self.prWakes wakesFor:sessionId];
}

#pragma mark On the panel's back

// Git on the panel's back: what Whozmove does with it, and whether each row shows its next steps (Deploy adds its own
// switch, and install the card for Apple's developer tools). It's always listed, as every session's checkout is read
// with it. Its switch waits for the developer tools, as git does (DeveloperToolsReady).
- (NSArray<AppEntry *> *)appEntries {
    __weak typeof(self) weakSelf = self;
    AppEntry *git = [AppEntry appWithId:@"git" name:@"Git"
                                   does:@"Reads each session's checkout: what's changed, committed and on GitHub, for "
                                        @"the next steps on its row, the changes view and Deploy; and makes worktrees "
                                        @"for new conversations."
                                  order:60];
    git.present = ^BOOL { return YES; };
    AppSwitch *steps = [AppSwitch switchWithKey:@"nextSteps" title:@"Show Next Steps"
                                           help:@"On the row you're on: what's changed, committed and on GitHub, and "
                                                @"the step that's next"
                                             on:^BOOL { return weakSelf.core.menuBar.showsNextSteps; }
                                            set:^(BOOL on) { weakSelf.core.menuBar.showsNextSteps = on; }];
    steps.enabled = ^BOOL { return DeveloperToolsReady(); };
    git.switches = @[steps];
    return @[git];
}

@end
