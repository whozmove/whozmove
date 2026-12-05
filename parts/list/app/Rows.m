// Rows: reading the rows, phase by phase, and sending them.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "Rows.h"
#import "Core.h"
#import "Modules.h"
#import "Focus.h"
#import "Page.h"
#import "Allowed.h"
#import "Row.h"
#import "Log.h"
#import "Git.h"
#import "FolderWatch.h"
#import "ProcessWatch.h"
#import "Module.h"
#import "Work.h"

@interface Rows ()
@property (weak) Core *core;
@property (copy) NSDictionary<NSString *, Row *> *byId;
@property (assign) BOOL reading;    // the rows are being read now
@property (assign) BOOL readAgain;  // and a refresh came meanwhile
@property (strong) NSTimer *timer;
@property (strong) dispatch_queue_t queue;  // where the sessions are read
// When the last read began (seconds since 1970), whether something has asked for a read since (readSoon), the folders
// it read from and their changes as it began (FolderWatch), the sessions' processes' ends and pauses as it began
// (ProcessWatch), and whether a session was working as it found them.
@property (assign) NSTimeInterval readAt;
@property (assign) BOOL signalled;
@property (copy) NSSet<NSString *> *folders;
@property (assign) NSUInteger folderChanges, processEvents;
@property (assign) BOOL working;
// The moments modules asked to be read at (readAt:), earliest first.
@property (copy) NSArray<NSNumber *> *moments;
@property (assign) NSUInteger refreshesAsked, readsSoonAsked;
// The rows as the last read listed them, in order.
@property (copy) NSArray<Row *> *listed;
// The rows as last sent to the page, as JSON: the same again only moves its clocks on.
@property (copy) NSData *sent;
@end

const NSTimeInterval kRowsIdleEvery = 5;

// The beat's timer has a little give, so a read due every few seconds may come a moment early.
static const NSTimeInterval kBeatGive = 0.5;

BOOL RowsReadDue(NSTimeInterval sinceRead, BOOL signalled, BOOL working, BOOL inUse, BOOL unwatched) {
    return signalled || working || inUse || unwatched || sinceRead < 0 || sinceRead >= kRowsIdleEvery - kBeatGive;
}

NSArray<NSNumber *> *RowsMoments(NSArray<NSNumber *> *kept, NSTimeInterval asked, NSTimeInterval readFrom) {
    NSMutableOrderedSet<NSNumber *> *moments = [NSMutableOrderedSet orderedSet];
    for (NSNumber *moment in kept ?: @[])
        if (readFrom <= 0 || moment.doubleValue > readFrom) [moments addObject:moment];
    if (asked > 0 && (readFrom <= 0 || asked > readFrom)) [moments addObject:@(asked)];
    return [moments.array sortedArrayUsingSelector:@selector(compare:)];
}

BOOL RowsMomentCame(NSArray<NSNumber *> *moments, NSTimeInterval now) {
    return moments.count && moments.firstObject.doubleValue <= now;
}

@implementation Rows

- (instancetype)initWithCore:(Core *)core {
    if (!(self = [super init])) return nil;
    self.core = core;
    self.queue = dispatch_queue_create("whozmove.sessions", DISPATCH_QUEUE_SERIAL);
    return self;
}

- (void)start {
    StartFolderWatch();
    __weak typeof(self) weakSelf = self;
    self.timer = [NSTimer scheduledTimerWithTimeInterval:1.0 repeats:YES block:^(NSTimer *timer) { [weakSelf beat]; }];
    self.timer.tolerance = 0.3;
}

// Each second: the rows read if one is due, or else the modules' ticks and the page's clocks moved on, on the rows it
// has. Reading every row each second, every folder listed and every file looked at, was most of what Whozmove cost
// with nothing at work. Between reads, the session you're looking at is still marked as seen each second, before the
// ticks (Keep App Switches' goes by it), and the rows go to the page when that moved.
- (void)beat {
    if (!self.core.page.ready) return;
    if ([self readDue]) return [self refresh];
    BOOL seen = self.listed && [self.core.focus noteSeen:self.listed];
    [self.core.modules tick];
    if (self.reading) return;
    if (seen) [self send:self.listed];
    else [self.core.page tick];
}

- (BOOL)readDue {
    BOOL unwatched = NO;
    NSUInteger changes = 0;
    for (NSString *folder in self.folders) {
        if (!FolderWatched(folder)) unwatched = YES;
        changes += FolderChanges(folder);
    }
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    return RowsReadDue(now - self.readAt,
                       self.signalled || changes != self.folderChanges || ProcessEvents() != self.processEvents
                           || RowsMomentCame(self.moments, now),
                       self.working, [self.core.focus inUse],
                       unwatched);
}

- (void)readSoon {
    self.readsSoonAsked++;
    self.signalled = YES;
}

- (void)readAt:(NSTimeInterval)when {
    self.moments = RowsMoments(self.moments, when, 0);
}

- (void)pageLoaded {
    self.sent = nil;
}

// When a read is due, and whenever a row has something new to show at once. The rows are read alongside and sent once
// they're back; a refresh that comes while they're being read waits for them, then reads again. Each module's tick
// comes first, with every refresh. What's due is taken as the read begins, so what asks for one meanwhile makes the
// next one due.
- (void)refresh {
    self.refreshesAsked++;
    if (!self.core.page.ready) return;
    [self.core.modules tick];
    if (self.reading) {
        self.readAgain = YES;
        return;
    }
    self.reading = YES;
    [self noteRead];
    [self read:^(NSArray<Row *> *rows) {
        self.reading = NO;
        if (rows) self.working = [rows indexOfObjectPassingTest:^BOOL(Row *row, NSUInteger i, BOOL *stop) {
            return SessionWorking(row);
        }] != NSNotFound;
        if (rows) self.listed = rows;
        if (rows) [self watchProcessesOf:rows];
        if (rows && self.core.page.ready) [self send:rows];
        if (self.readAgain) {
            self.readAgain = NO;
            [self refresh];
        }
    }];
}

// As a read begins: when, and nothing asked for since; and the folders the modules read from (ReadsFrom), watched, with
// their changes so far.
- (void)noteRead {
    self.readAt = NSDate.date.timeIntervalSince1970;
    self.signalled = NO;
    self.moments = RowsMoments(self.moments, 0, self.readAt);
    NSMutableSet<NSString *> *folders = [NSMutableSet set];
    for (id<ReadsFrom> module in [self.core modulesThat:@protocol(ReadsFrom)])
        for (NSString *folder in [module foldersReadFrom])
            if ([folder isKindOfClass:NSString.class] && folder.length) [folders addObject:folder];
    WatchFolders(@"rows", folders);
    self.folders = folders;
    NSUInteger changes = 0;
    for (NSString *folder in folders) changes += FolderChanges(folder);
    self.folderChanges = changes;
    self.processEvents = ProcessEvents();
}

// The processes of the sessions listed, watched, so one ending, or paused with Ctrl+Z and carried on, is read at the
// next second. A process that ended while they were read is counted as it's asked for, so it's read then too.
- (void)watchProcessesOf:(NSArray<Row *> *)rows {
    NSMutableSet<NSNumber *> *pids = [NSMutableSet set];
    for (Row *row in rows)
        if (row.pid > 0) [pids addObject:@(row.pid)];
    WatchProcesses(@"rows", pids);
}

// The rows go to the page whole only when they differ from the last sent: the same again only moves its clocks on.
- (void)send:(NSArray<Row *> *)rows {
    NSArray *json = [rows valueForKey:@"json"];
    NSError *error = nil;
    NSData *data = [NSJSONSerialization isValidJSONObject:json]
        ? [NSJSONSerialization dataWithJSONObject:json options:NSJSONWritingSortedKeys error:&error] : nil;
    if (!data) {
        LogProblem([@"rows not sent: " stringByAppendingString:error.localizedDescription ?: @"not JSON"]);
        return;
    }
    if ([data isEqualToData:self.sent]) return [self.core.page tick];
    self.sent = data;
    [self.core.page update:data];
}

// The sessions are read on their own queue, and the modules add their parts here. An exception left to escape would
// end the app, so one is logged instead, and the next refresh tries again.
- (void)read:(void (^)(NSArray<Row *> *rows))done {
    dispatch_async(self.queue, ^{
        NSArray<Row *> *sessions = nil;
        @try {
            sessions = [self sessions];
        } @catch (NSException *e) {
            LogProblem([NSString stringWithFormat:@"sessions not read: %@: %@", e.name, e.reason]);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            NSArray<Row *> *rows = nil;
            @try {
                if (sessions) rows = [self complete:sessions];
            } @catch (NSException *e) {
                LogProblem([NSString stringWithFormat:@"rows not built: %@: %@", e.name, e.reason]);
            }
            done(rows);
        });
    });
}

// On the queue: each agent's running sessions; then what the apps that keep sessions as conversations of their own add,
// those whose sessions you track (Claude Desktop: its own record of each conversation, which goes on the row before the
// agent's hooks', and its conversations that aren't running, which come back with status "closed"); then each agent's
// terminal sessions that have ended, which come back the same way, after those, so a conversation the app keeps is
// listed once, as its; then, with the sessions of an app whose sessions you don't track taken out, what each session's
// agent's hooks recorded and the checkout it runs in; and the requests waiting on them.
- (NSArray<Row *> *)sessions {
    NSMutableArray<Row *> *rows = [NSMutableArray array];
    for (id<Agent> agent in self.core.agents) [rows addObjectsFromArray:[agent readSessions]];
    NSArray<Row *> *running = [rows copy];
    NSMutableArray<id<Host>> *untracked = [NSMutableArray array];
    for (id<ConversationHost> host in [self.core hostsThat:@protocol(ConversationHost)]) {
        if (host.tracked) [rows addObjectsFromArray:[host readRows:running]];
        else [untracked addObject:host];
    }
    NSArray<Row *> *listed = [rows copy];
    for (id<Agent> agent in self.core.agents) [rows addObjectsFromArray:[agent readEndedSessions:listed]];
    if (untracked.count)
        [rows filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(Row *row, id bindings) {
            id<Host> host = [self.core hostOf:row];
            return !host || ![untracked containsObject:host];
        }]];
    for (Row *row in rows) {
        [[self.core agentOf:row] addRecordTo:row];
        [self addCheckoutTo:row];
    }
    for (id<Agent> agent in self.core.agents) [agent addRequestsTo:rows];
    return rows;
}

// The checkout's branch and worktree. A row is about the checkout its session runs in, whatever it edits elsewhere: its
// numbers, next steps and Deploy are that checkout's. Only one that runs outside any checkout (opened in the folder
// above some, say) goes by the checkout it last edited files in (from its hooks).
- (void)addCheckoutTo:(Row *)row {
    if (row.cwd) row.git = GitInfo(row.cwd);
    if (!row.git && row.workRoot) {
        NSDictionary *workGit = GitInfo(row.workRoot);
        if (workGit) row.workGit = workGit;
    }
}

// Each phase in turn, every module's part of it in the modules' order. Once the rows are whole, they're kept by id,
// before the last phase, whose parts act on them as they are; then each ended session's row says where a press opens
// it again, and the session you're on is marked.
- (NSArray<Row *> *)complete:(NSArray<Row *> *)rows {
    for (RowPhase phase = RowPhaseCheckout; phase < RowPhaseListed; phase++) [self.core.modules rows:rows phase:phase];
    NSMutableDictionary *byId = [NSMutableDictionary dictionary];
    for (Row *row in rows)
        if (row.sessionId) byId[row.sessionId] = row;
    self.byId = byId;
    [self.core.modules rows:rows phase:RowPhaseListed];
    [self.core.allowed rowsListed:rows];
    [self.core.focus nameReopens:rows];
    [self.core.focus mark:rows];
    return rows;
}

@end
