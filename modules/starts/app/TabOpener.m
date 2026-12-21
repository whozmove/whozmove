// TabOpener: a session asks for a new tab running a new session with its words as the first message (`ask-panel.sh
// open`), in its own folder or one inside its repo or its worktrees. The ask only shows: a card on its row, "Open a
// tab:" and its words, where it opens, Open (Trust Folder and Open for a folder its agent hasn't been trusted with) and
// Not Now, in place of any of that session's own waiting there; the session is answered at once and carries on. Only
// your press opens it, once, through Starts, as a terminal start from the card opens: in the terminal the asking session
// runs in when Whozmove opens tabs there, else the one picked for new conversations. At the press the folder is checked
// again, and nothing is trusted or opened if it isn't the one the card showed (a session may have swapped it for a link
// since); Not Now is there while it opens too, for when macOS is asking about the terminal and the tab never comes.
// Once the tab has opened, which session asked for it is kept (AppDir/opened/<new session's id>.json, only you able to
// read it) and read back onto the new session's row as `openedBy`, while it runs and while its ended row is listed,
// until 3 days after it was last seen. Nothing that decides what a session may do reads it. panel.log says who asked,
// where and how it went, never a word of what it asked.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "TabOpener.h"
#import "Opened.h"
#import "Starts.h"
#import "Core.h"
#import "Rows.h"
#import "Row.h"
#import "Files.h"
#import "Git.h"
#import "Log.h"
#import "Processes.h"
#include <stdio.h>

// How often a record's file is marked as seen while its session is listed, in ms, so a restart knows when it was last
// seen without a write on every read of the rows.
static const double kSeenMarkEveryMs = 3600 * 1000.0;

@interface TabOpener ()
@property (weak) Core *core;
@property (strong) Starts *starts;
@property (strong) dispatch_queue_t queue;
// Each session's ask waiting on its row, by the asking session's id; the rows as last given, by id, for the host a
// session runs in at your press.
@property (strong) NSMutableDictionary<NSString *, TabAsk *> *asks;
@property (strong) NSMutableDictionary<NSString *, Row *> *listed;
// Each record, by the new session's id, with when its session was last seen listed and when its file was last marked
// so (ms since 1970).
@property (strong) NSMutableDictionary<NSString *, NSDictionary *> *records;
@property (strong) NSMutableDictionary<NSString *, NSNumber *> *seenAt, *markedAt;
@property (copy) NSString *folder;
@property (assign) NSInteger pending;
@end

static NSString *OpenedWrite(NSDictionary *record, NSString *folder, NSString *file);

@implementation TabOpener

- (instancetype)initWithCore:(Core *)core starts:(Starts *)starts {
    if (!(self = [super init])) return nil;
    _core = core;
    _starts = starts;
    _queue = dispatch_queue_create("whozmove.tab-opener", DISPATCH_QUEUE_SERIAL);
    _asks = [NSMutableDictionary dictionary];
    _listed = [NSMutableDictionary dictionary];
    _records = [NSMutableDictionary dictionary];
    _seenAt = [NSMutableDictionary dictionary];
    _markedAt = [NSMutableDictionary dictionary];
    return self;
}

- (double)now {
    return self.clock ? self.clock() : floor(NSDate.date.timeIntervalSince1970 * 1000);
}

- (BOOL)busy {
    return self.pending > 0;
}

// Whether a session's process still runs: an ask waits on its row only while it does.
- (BOOL)runs:(Row *)row {
    if (self.givenRuns) return self.givenRuns(row);
    return row.pid > 0 && ![self.core hasEnded:row] && ProcessAlive(row.pid);
}

- (id<AgentStarts>)agent {
    return self.givenAgent ?: [self.core agentsThat:@protocol(AgentStarts)].firstObject;
}

// The terminal a session's tab opens in now (TabTerminal), or nil.
- (id<CommandHost>)terminalFor:(Row *)row {
    id<Host> own = !row ? nil : self.givenHost ? self.givenHost(row) : [self.core hostOf:row];
    NSArray<id<CommandHost>> *terminals = self.givenTerminals ? self.givenTerminals() : self.core.startTerminals;
    id<CommandHost> picked = self.givenPicked ? self.givenPicked() : self.core.startTerminal;
    return TabTerminal(own, terminals, picked);
}

// The folders a session may name: its repo's, as its row's `git` (and `cwd`) and the repo's own records of its worktrees
// say. Reads files, so a press runs it on the queue, from what it took of the row on the main thread.
static NSArray<NSString *> *PlacesIn(NSDictionary *git, NSString *cwd) {
    NSString *repo = AsText(git[@"mainRoot"]) ?: AsText(git[@"root"]);
    return TabPlaces(git, cwd, repo ? CheckoutsInFiles(repo).allKeys : nil);
}

static NSString *ShortName(NSString *folder) {
    return folder.lastPathComponent.length ? folder.lastPathComponent : @"its folder";
}

#pragma mark Records

// Records are kept in `folder`, one file a new session, only you able to read them; what's there is read once, and each
// is taken as seen when it was last marked so, or written.
- (void)keepIn:(NSString *)folder {
    self.folder = folder;
    [self.records removeAllObjects];
    [self.seenAt removeAllObjects];
    [self.markedAt removeAllObjects];
    NSArray<NSString *> *names = [[NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil]
                                  sortedArrayUsingSelector:@selector(compare:)];
    for (NSString *name in names) {
        if (![name.pathExtension isEqual:@"json"]) continue;
        NSString *path = [folder stringByAppendingPathComponent:name];
        NSDictionary *record = OpenedRecordRead(ReadJSON(path), name);
        if (!record) {
            PanelLog(@"opened: %@ isn't a record Whozmove kept of who opened a tab, so it's left out", Clip(name, 80));
            continue;
        }
        NSString *sessionId = record[@"sessionId"];
        double seen = MAX([record[@"at"] doubleValue], FileModifiedAt(path) * 1000);
        self.records[sessionId] = record;
        self.seenAt[sessionId] = @(seen);
        self.markedAt[sessionId] = @(seen);
    }
}

#pragma mark What a session asks

- (NSString *)ask:(NSDictionary *)asked from:(Row *)row {
    NSString *sessionId = row.sessionId;
    if (!sessionId.length) return @"refused: this doesn't run in one of the sessions Whozmove lists";
    if (![self runs:row]) {
        PanelLog(@"%@ asked open-tab: refused, its session has ended", sessionId);
        return @"refused: this session has ended, so there's no row to show it on";
    }
    TabAsk *waiting = self.asks[sessionId];
    if (waiting.opening) {
        PanelLog(@"%@ asked open-tab: refused, its last is opening", sessionId);
        return @"refused: the user's Open is opening your last tab just now: ask again in a moment if you need another";
    }
    NSString *words = TabAskWords(asked[@"words64"]);
    if (!words.length) {
        PanelLog(@"%@ asked open-tab: refused, no words", sessionId);
        return @"refused: there are no words for the new session: give its first message on stdin";
    }
    NSString *wordsWhy = TabWordsWhyNot(words);
    if (wordsWhy) {
        PanelLog(@"%@ asked open-tab: refused, its words start with a command's mark", sessionId);
        return [@"refused: " stringByAppendingString:wordsWhy];
    }
    id given = asked[@"folder"];
    if (given && !AsText(given)) {
        PanelLog(@"%@ asked open-tab: refused, its folder couldn't be read", sessionId);
        return @"refused: Whozmove couldn't read the folder named: name it with --folder";
    }
    NSString *place = nil;
    NSString *why = TabFolderWhyNot(AsText(given), row.cwd, PlacesIn(row.git, row.cwd), &place);
    if (why) {
        PanelLog(@"%@ asked open-tab in %@: refused, %@", sessionId, ShortName(AsText(given) ?: row.cwd),
                 AsText(given) ? @"a folder outside its repo, or not there" : @"no folder of its own");
        return [@"refused: " stringByAppendingString:why];
    }
    id<CommandHost> terminal = [self terminalFor:row];
    if (!terminal) {
        PanelLog(@"%@ asked open-tab in %@: refused, no terminal to open it in", sessionId, ShortName(place));
        return @"refused: there's no terminal on this Mac that Whozmove opens tabs in: ask the user to open it themselves";
    }
    id<AgentStarts> agent = self.agent;
    if (!agent) {
        PanelLog(@"%@ asked open-tab in %@: refused, no agent to start it with", sessionId, ShortName(place));
        return @"refused: there's no agent here to start it with";
    }
    TabAsk *ask = [TabAsk new];
    // Each ask its own time, so a press on a card drawn for the one before never counts for this one.
    ask.at = MAX([self now], waiting.at + 1);
    ask.words = words;
    ask.folder = place;
    ask.own = !AsText(given) || [place isEqualToString:RealPath(row.cwd ?: @"")];
    ask.terminal = terminal.name;
    ask.checking = YES;
    self.asks[sessionId] = ask;
    self.listed[sessionId] = row;
    PanelLog(@"%@ asked open-tab in %@: shown on its row%@", sessionId, ShortName(place),
             waiting ? @" in place of its last" : @"");
    [self checkTrust:ask agent:agent];
    [self.core.rows refresh];
    return [NSString stringWithFormat:@"shown on your row for the user's Open: a new tab in %@, in %@, with your words as "
            @"its first message%@. Carry on meanwhile: nothing opens until they press Open there, and then Whozmove "
            @"keeps that you asked for it, and shows its row with your family where it can",
            terminal.name, ShortName(place), waiting ? @", in place of your last ask" : @""];
}

// Whether the agent may work in the ask's folder, found off the main thread: the card shows once it's known, with
// Trust Folder and Open for a folder it may not.
- (void)checkTrust:(TabAsk *)ask agent:(id<AgentStarts>)agent {
    self.pending++;
    NSString *folder = ask.folder;
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.queue, ^{
        BOOL trusted = [agent folderTrusted:folder];
        dispatch_async(dispatch_get_main_queue(), ^{
            TabOpener *opener = weakSelf;
            opener.pending--;
            ask.trust = !trusted;
            ask.checking = NO;
            if ([opener.asks.allValues containsObject:ask]) [opener.core.rows refresh];
        });
    });
}

#pragma mark Your press on its card

- (void)answer:(NSString *)act for:(NSString *)sessionId at:(NSNumber *)at {
    TabAsk *ask = sessionId ? self.asks[sessionId] : nil;
    // Only for the ask the card showed, by when it was asked, once it's shown.
    if (!ask || ask.checking || !at || at.doubleValue != ask.at) return;
    NSString *name = ShortName(ask.folder);
    if ([act isEqual:@"notNow"]) {
        // Not Now is there while it opens too, as macOS may be asking you something first and the tab may never come: it
        // gives that start up, so nothing is kept or forwarded if the tab opens after all.
        [self.asks removeObjectForKey:sessionId];
        PanelLog(@"%@: Not Now for its tab in %@%@", sessionId, name, ask.opening ? @", given up while it opened" : @"");
        if (ask.opening && ask.tabId) [self.starts giveUpTab:ask.tabId];
        [self.core.rows refresh];
        return;
    }
    // Never twice while it opens, and nothing once the folder was found changed: only Not Now is left.
    if (ask.opening || ask.changed) return;
    // Trust Folder and Open only on a card that showed it, and Open only on one that didn't: a press on a card that
    // has changed since counts for nothing.
    BOOL trust = [act isEqual:@"trust"];
    if ((!trust && ![act isEqual:@"open"]) || trust != ask.trust) return;
    Row *row = self.listed[sessionId];
    id<CommandHost> terminal = [self terminalFor:row];
    id<AgentStarts> agent = self.agent;
    if (!terminal || !agent) {
        ask.problem = terminal ? @"there's no agent here to start it with"
                               : @"there's no terminal on this Mac that Whozmove opens tabs in now";
        PanelLog(@"%@: Open for its tab in %@: couldn't open, %@", sessionId, name,
                 terminal ? @"no agent to start it with" : @"no terminal to open it in");
        [self.core.rows refresh];
        return;
    }
    ask.terminal = terminal.name;
    ask.opening = YES;
    ask.problem = nil;
    [self.core.rows refresh];
    self.pending++;
    NSString *folder = ask.folder, *cwd = row.cwd;
    NSDictionary *git = row.git;
    BOOL own = ask.own;
    __weak typeof(self) weakSelf = self;
    dispatch_async(self.queue, ^{
        // The folder is checked again right before anything is trusted or opened: the session was asked for it when it
        // asked, and a session that swapped it for a link since would otherwise have your press trust and open
        // somewhere else. Only the folder the card showed, still in the session's repo, is acted on, as that very path.
        BOOL moved = TabFolderChanged(folder, own, cwd, PlacesIn(git, cwd));
        // Your press on Trust Folder and Open is your yes to it, recorded as the new conversation card's is.
        NSString *notTrusted = trust && !moved ? [agent trustFolder:folder] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            TabOpener *opener = weakSelf;
            opener.pending--;
            // Not Now came while this ran (or the ask was taken back): nothing is opened.
            if (opener.asks[sessionId] != ask) {
                PanelLog(@"%@: its tab in %@ wasn't opened, as it was given up meanwhile", sessionId, name);
                return;
            }
            if (moved) {
                ask.opening = NO;
                ask.changed = YES;
                PanelLog(@"%@: its folder %@ has changed since it asked: nothing trusted or opened", sessionId, name);
                return [opener.core.rows refresh];
            }
            if (notTrusted) {
                ask.opening = NO;
                ask.problem = notTrusted;
                PanelLog(@"%@: Trust Folder and Open for its tab in %@: couldn't trust it: %@", sessionId, name,
                         notTrusted);
                return [opener.core.rows refresh];
            }
            if (trust) PanelLog(@"%@: Trust Folder and Open: %@ trusted", sessionId, name);
            ask.trust = NO;
            NSString *newId = opener.givenId ? opener.givenId() : NSUUID.UUID.UUIDString.lowercaseString;
            ask.tabId = newId;
            opener.pending++;
            [opener.starts openTab:newId in:folder words:ask.words terminal:terminal agent:agent
                            opened:^(NSString *why) {
                TabOpener *again = weakSelf;
                again.pending--;
                [again opened:ask for:sessionId as:newId in:terminal why:why];
            }];
        });
    });
}

// The tab has opened, or couldn't: the card goes, and which session asked for it is kept; or the card says why, with
// Try Again.
- (void)opened:(TabAsk *)ask for:(NSString *)sessionId as:(NSString *)newId in:(id<CommandHost>)terminal
           why:(NSString *)why {
    ask.opening = NO;
    NSString *name = ShortName(ask.folder);
    // Given up at your Not Now while it opened: the card is gone, and nothing about the tab is kept.
    if (self.asks[sessionId] != ask) return;
    if (why) {
        ask.problem = why;
        PanelLog(@"%@: Open for its tab in %@: couldn't open in %@: %@", sessionId, name, terminal.name, why);
        [self.core.rows refresh];
        return;
    }
    [self.asks removeObjectForKey:sessionId];
    double now = [self now];
    NSDictionary *record = OpenedRecord(newId, sessionId, ask.folder, now);
    PanelLog(@"%@: Open for its tab in %@: opened in %@ as %@", sessionId, name, terminal.name, newId);
    if (record) {
        self.records[newId] = record;
        self.seenAt[newId] = @(now);
        self.markedAt[newId] = @(now);
        NSString *folder = self.folder;
        self.pending++;
        __weak typeof(self) weakSelf = self;
        dispatch_async(self.queue, ^{
            NSString *problem = OpenedWrite(record, folder, OpenedRecordName(newId));
            dispatch_async(dispatch_get_main_queue(), ^{
                weakSelf.pending--;
                if (problem) PanelLog(@"opened %@: who asked for it couldn't be kept: %@", newId, problem);
            });
        });
    }
    [self.core.rows refresh];
}

// The record written, only you able to read it: whole or not at all, as it's written beside its place and then moved
// there. Why it couldn't be, in plain words, or nil.
static NSString *OpenedWrite(NSDictionary *record, NSString *folder, NSString *file) {
    if (!folder.length) return @"there's nowhere on this Mac to keep it";
    if (![NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES
                                                  attributes:@{NSFilePosixPermissions: @0700} error:nil])
        return @"its folder couldn't be made on this Mac";
    NSData *data = [NSJSONSerialization dataWithJSONObject:record options:NSJSONWritingSortedKeys error:nil];
    NSString *path = [folder stringByAppendingPathComponent:file];
    NSString *beside = [path stringByAppendingString:@".new"];
    if (!data || ![NSFileManager.defaultManager createFileAtPath:beside contents:data
                                                      attributes:@{NSFilePosixPermissions: @0600}])
        return @"its folder on this Mac may be full or locked";
    if (rename(beside.fileSystemRepresentation, path.fileSystemRepresentation) != 0) {
        [NSFileManager.defaultManager removeItemAtPath:beside error:nil];
        return @"its folder on this Mac may be full or locked";
    }
    return nil;
}

#pragma mark The rows

- (void)rows:(NSArray<Row *> *)rows {
    double now = [self now];
    NSMutableDictionary<NSString *, Row *> *listed = [NSMutableDictionary dictionary];
    for (Row *row in rows) {
        NSString *sessionId = row.sessionId;
        if (!sessionId.length) continue;
        listed[sessionId] = row;
        TabAsk *ask = self.asks[sessionId];
        // A session that has ended takes its ask with it, unless your press is opening it already.
        if (ask && !ask.opening && ![self runs:row]) {
            [self.asks removeObjectForKey:sessionId];
            PanelLog(@"%@: its ask for a tab in %@ was taken back, as its session ended", sessionId,
                     ShortName(ask.folder));
            ask = nil;
        }
        row.tabAsk = TabAskShown(ask);
        NSDictionary *record = self.records[sessionId];
        if (record) {
            row.openedBy = record[@"openedBy"];
            [self saw:sessionId at:now];
        }
    }
    self.listed = listed;
    // An ask whose session is no longer listed goes too, but one opening.
    for (NSString *sessionId in self.asks.allKeys) {
        TabAsk *ask = self.asks[sessionId];
        if (listed[sessionId] || ask.opening) continue;
        [self.asks removeObjectForKey:sessionId];
        PanelLog(@"%@: its ask for a tab in %@ was taken back, as its session is no longer listed", sessionId,
                 ShortName(ask.folder));
    }
    // A record goes 3 days after its session was last seen listed.
    for (NSString *sessionId in self.records.allKeys) {
        if (listed[sessionId] || !OpenedGone(self.seenAt[sessionId].doubleValue, now)) continue;
        [self.records removeObjectForKey:sessionId];
        [self.seenAt removeObjectForKey:sessionId];
        [self.markedAt removeObjectForKey:sessionId];
        NSString *path = [self.folder stringByAppendingPathComponent:OpenedRecordName(sessionId)];
        PanelLog(@"opened %@: who asked for it is forgotten, 3 days after it was last seen", sessionId);
        if (self.folder.length) dispatch_async(self.queue, ^{
            [NSFileManager.defaultManager removeItemAtPath:path error:nil];
        });
    }
}

// A record's session is listed now: kept in memory, and marked on its file now and then, so a restart knows.
- (void)saw:(NSString *)sessionId at:(double)now {
    self.seenAt[sessionId] = @(now);
    if (now - self.markedAt[sessionId].doubleValue < kSeenMarkEveryMs || !self.folder.length) return;
    self.markedAt[sessionId] = @(now);
    NSString *path = [self.folder stringByAppendingPathComponent:OpenedRecordName(sessionId)];
    NSDate *when = [NSDate dateWithTimeIntervalSince1970:now / 1000];
    dispatch_async(self.queue, ^{
        [NSFileManager.defaultManager setAttributes:@{NSFileModificationDate: when} ofItemAtPath:path error:nil];
    });
}

@end
