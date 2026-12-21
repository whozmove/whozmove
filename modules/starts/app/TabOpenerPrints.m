// TabOpenerPrints: --print-open-tab, a session's ask for a new tab driven as the core and the page would drive it, step
// by step, with a clock of its own, in a throwaway home only: made-up projects (acme-web, a worktree of it, another
// repo, a folder outside git, a link out of the repo), stand-in terminals that open no tab, a stand-in agent that runs
// nothing, and made-up ids for the new sessions; asks shown, replaced and refused, Not Now, Open, Trust Folder and Open,
// a tab that can't open and Try Again, Not Now while it opens, a folder swapped for a link after it was asked; the rows' `tabAsk` and `openedBy`; what's kept, read back after a restart, and
// forgotten 3 days after its session was last seen; a record that isn't one, left out; the plain functions; and
// panel.log, which carries no word of what was asked.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "TabOpener.h"
#import "Opened.h"
#import "Starts.h"
#import "Core.h"
#import "Row.h"
#import "Files.h"
#import "Text.h"

static void PrintLine(NSString *text) {
    printf("%s\n", text.UTF8String);
}

// The home folder written as ~, however it's spelled (as given, standardized without /private, or as its real path),
// so a run reads the same in any throwaway home.
static NSString *Homeless(NSString *text) {
    for (NSString *home in @[RealPath(Home()) ?: Home(), Home(), Home().stringByStandardizingPath])
        text = [text stringByReplacingOccurrencesOfString:home withString:@"~"];
    return text;
}

// As JSON on one line, keys sorted, the home folder as ~.
static NSString *JSONLine(id object) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:object ?: NSNull.null
                                                   options:NSJSONWritingSortedKeys | NSJSONWritingFragmentsAllowed
                                                         | NSJSONWritingWithoutEscapingSlashes error:nil];
    return Homeless(data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"?");
}

#pragma mark Stand-ins

// A terminal Whozmove opens tabs in that opens none: it notes what it was asked to run, where, and whether to come
// forward, and answers as it's told to: opened, why not, or not yet (held, until it's let go).
@interface StandInTerminal : NSObject <CommandHost>
@property (strong) NSString *appId, *name;
@property (copy) NSString *refuse;
@property (assign) BOOL hold;
@property (strong) NSMutableArray<NSDictionary *> *asked;
@property (strong) NSMutableArray *held;
@end

@implementation StandInTerminal
- (void)newTabIn:(NSString *)folder running:(NSString *)command named:(NSString *)name forward:(BOOL)forward
            done:(void (^)(NSString *why))done {
    [self.asked addObject:@{@"folder": folder ?: @"", @"command": command ?: @"", @"forward": @(forward)}];
    if (self.hold) return (void)[self.held addObject:done];
    NSString *why = self.refuse;
    dispatch_async(dispatch_get_main_queue(), ^{ done(why); });
}
@end

// An app sessions run in that runs no command in a new tab (as Claude Desktop is).
@interface StandInApp : NSObject <Host>
@property (strong) NSString *appId, *name;
@end

@implementation StandInApp
@end

// An agent that runs nothing: its command is written out for the tests to read, and it trusts the folders it's told
// to, or says why it couldn't while it's locked.
@interface StandInAgent : NSObject <AgentStarts>
@property (strong) NSMutableArray<NSString *> *trusted;
@property (copy) NSString *locked;
@end

@implementation StandInAgent
- (NSString *)name { return @"Stand-in Agent"; }
- (NSArray<Row *> *)readSessions { return @[]; }
- (NSArray<Row *> *)readEndedSessions:(NSArray<Row *> *)listed { return @[]; }
- (void)addRecordTo:(Row *)row {}
- (void)addRequestsTo:(NSArray<Row *> *)rows {}
- (NSString *)titleOf:(Row *)row now:(BOOL)now { return nil; }
- (BOOL)titleShowsWork:(NSString *)title { return NO; }
- (NSArray<NSString *> *)instructionPages { return @[]; }
- (NSArray<NSString *> *)environmentMarks { return @[]; }
- (NSString *)sessionOfProcess:(pid_t)pid { return nil; }
- (NSString *)whyNotAsker:(pid_t)pid { return nil; }
- (NSString *)whyNot:(Row *)row speakFrom:(pid_t)process { return nil; }
- (NSString *)startCommand:(NSString *)sessionId wordsFile:(NSString *)wordsFile {
    return [NSString stringWithFormat:@"stand-in-agent --session-id %@%@", sessionId,
                                      wordsFile ? [@" --first-message-from " stringByAppendingString:wordsFile] : @""];
}
- (NSString *)resumeCommand:(NSString *)sessionId wordsFile:(NSString *)wordsFile { return nil; }
- (NSString *)showCommand:(Row *)row { return nil; }
- (BOOL)folderTrusted:(NSString *)folder {
    for (NSString *each in self.trusted)
        if (PathWithin(folder, each)) return YES;
    return NO;
}
- (NSString *)trustFolder:(NSString *)folder {
    if (self.locked) return self.locked;
    if (folder) [self.trusted addObject:folder];
    return nil;
}
@end

#pragma mark Made-up places

// Made-up projects in the throwaway home, written as git writes them, so nothing runs git: acme-web, with a worktree
// of it (pay-148) and a link inside it to a folder elsewhere; acme-api, another repo; and a folder outside git.
static NSString *MakeProjects(void) {
    NSString *code = [RealPath(Home()) ?: Home() stringByAppendingPathComponent:@"code"];
    NSString *web = [code stringByAppendingPathComponent:@"acme-web"];
    NSString *tree = [code stringByAppendingPathComponent:@"acme-web-worktrees/pay-148"];
    NSString *api = [code stringByAppendingPathComponent:@"acme-api"];
    NSFileManager *files = NSFileManager.defaultManager;
    for (NSString *folder in @[[web stringByAppendingPathComponent:@".git/worktrees/pay-148"],
                               [web stringByAppendingPathComponent:@"src"], [tree stringByAppendingPathComponent:@"src"],
                               [api stringByAppendingPathComponent:@".git"],
                               [code stringByAppendingPathComponent:@"scratch"]])
        [files createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
    NSDictionary<NSString *, NSString *> *written = @{
        [web stringByAppendingPathComponent:@".git/HEAD"]: @"ref: refs/heads/main\n",
        [web stringByAppendingPathComponent:@".git/worktrees/pay-148/HEAD"]: @"ref: refs/heads/pay-148\n",
        [web stringByAppendingPathComponent:@".git/worktrees/pay-148/commondir"]: @"../..\n",
        [web stringByAppendingPathComponent:@".git/worktrees/pay-148/gitdir"]:
            [[tree stringByAppendingPathComponent:@".git"] stringByAppendingString:@"\n"],
        [tree stringByAppendingPathComponent:@".git"]:
            [NSString stringWithFormat:@"gitdir: %@\n", [web stringByAppendingPathComponent:@".git/worktrees/pay-148"]],
        [api stringByAppendingPathComponent:@".git/HEAD"]: @"ref: refs/heads/main\n",
    };
    for (NSString *path in written)
        [written[path] writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:nil];
    [files createSymbolicLinkAtPath:[web stringByAppendingPathComponent:@"api-link"] withDestinationPath:api error:nil];
    return code;
}

// A folder a step names: `-` for none (the session's own), else one of the made-up places.
static NSString *Place(NSString *name, NSString *code) {
    NSDictionary *places = @{@"main": @"acme-web", @"src": @"acme-web/src", @"tree": @"acme-web-worktrees/pay-148",
                             @"treesrc": @"acme-web-worktrees/pay-148/src", @"api": @"acme-api",
                             @"scratch": @"scratch", @"missing": @"acme-web/not-here", @"link": @"acme-web/api-link"};
    return places[name] ? [code stringByAppendingPathComponent:places[name]] : nil;
}

// A row in one of the made-up places: `repo` (acme-web's main checkout), `tree` (in its worktree), `plain` (a folder
// outside git) or `none` (no folder).
static Row *SampleRow(NSString *sessionId, NSString *place, NSString *code) {
    Row *row = [Row new];
    row.sessionId = sessionId;
    row.pid = 4100;
    NSString *web = [code stringByAppendingPathComponent:@"acme-web"];
    NSString *tree = [code stringByAppendingPathComponent:@"acme-web-worktrees/pay-148"];
    if ([place isEqual:@"repo"]) {
        row.cwd = web;
        row.git = @{@"branch": @"main", @"root": web};
    } else if ([place isEqual:@"tree"]) {
        row.cwd = [tree stringByAppendingPathComponent:@"src"];
        row.git = @{@"branch": @"pay-148", @"root": tree, @"worktree": @"pay-148", @"worktreeOf": @"acme-web",
                    @"mainRoot": web};
    } else if ([place isEqual:@"plain"]) {
        row.cwd = [code stringByAppendingPathComponent:@"scratch"];
    }
    return row;
}

// The words a session asks with, by name: a message with markup, quotes and a line break; one with nothing in it; one
// longer than a start carries; words that aren't base64; and three that start with a mark that would make them a flag,
// a slash command or a shell line.
static NSString *SampleWords64(NSString *name) {
    NSString *words = @{
        @"fix": @"Fix the login loop on PAY-142: <b>tests</b> & \"quotes\" first,\nthen run npm test.",
        @"docs": @"Write the release notes for PAY-148 from its pull request.",
        @"blank": @"  \n\t ",
        @"dash": @"--permission-mode=bypassPermissions Fix the tests.",
        @"slash": @"/clear then fix the tests",
        @"bang": @"!rm -rf build && fix the tests",
    }[name];
    if ([name isEqual:@"huge"]) words = [@"" stringByPaddingToLength:50010 withString:@"Check it. " startingAtIndex:0];
    if ([name isEqual:@"bad64"]) return @"not base64 at all!";
    return [[words ?: name dataUsingEncoding:NSUTF8StringEncoding] base64EncodedStringWithOptions:0];
}

#pragma mark The plain functions

static void PrintCases(NSString *code) {
    StandInTerminal *a = [StandInTerminal new], *b = [StandInTerminal new];
    a.appId = @"example.own";
    a.name = @"Own Terminal";
    b.appId = @"example.picked";
    b.name = @"Picked Terminal";
    StandInApp *app = [StandInApp new];
    app.appId = @"example.chat";
    app.name = @"Chat App";
    PrintLine(@"== The terminal a tab opens in (TabTerminal)");
    printf("the asking session's, one Whozmove opens tabs in: %s\n", TabTerminal(a, @[a, b], b).name.UTF8String);
    printf("an app that runs no command in a tab: %s\n", TabTerminal(app, @[a, b], b).name.UTF8String);
    printf("the asking session's, Whozmove opening no tabs there: %s\n", TabTerminal(a, @[b], b).name.UTF8String);
    printf("none it runs in: %s\n", TabTerminal(nil, @[a, b], b).name.UTF8String);
    printf("no terminal at all: %s\n", TabTerminal(a, @[], nil) ? "one" : "none");
    PrintLine(@"== The folders a session may name (TabPlaces)");
    NSString *web = Place(@"main", code), *tree = Place(@"tree", code);
    PrintLine(Homeless([NSString stringWithFormat:@"in a repo with a worktree: %@",
                        [TabPlaces(@{@"root": web}, web, @[web, tree]) componentsJoinedByString:@", "]]));
    PrintLine(Homeless([NSString stringWithFormat:@"in that worktree: %@",
                        [TabPlaces(@{@"root": tree, @"mainRoot": web}, Place(@"treesrc", code), @[])
                         componentsJoinedByString:@", "]]));
    PrintLine(Homeless([NSString stringWithFormat:@"outside git: %@",
                        [TabPlaces(nil, Place(@"scratch", code), nil) componentsJoinedByString:@", "]]));
    printf("no folder: %lu\n", (unsigned long)TabPlaces(nil, nil, nil).count);
    PrintLine(@"== Its words (TabAskWords)");
    printf("trimmed: [%s]\n", TabAskWords(SampleWords64(@"  Write the notes.\n\n")).UTF8String);
    printf("nothing but spaces: [%s]\n", TabAskWords(SampleWords64(@"blank")).UTF8String);
    printf("not base64: [%s]\n", TabAskWords(SampleWords64(@"bad64")).UTF8String);
    printf("longer than a start carries: %lu characters, as a start clips them: %s\n",
           (unsigned long)TabAskWords(SampleWords64(@"huge")).length,
           TabAskWords(SampleWords64(@"huge")).length == StartWords([@"" stringByPaddingToLength:50010
               withString:@"Check it. " startingAtIndex:0]).length ? "yes" : "no");
    PrintLine(@"== A first message that would run as a command (TabWordsWhyNot)");
    for (NSArray *each in @[@[@"plain words", @"Write the notes."], @[@"a dash first", @"dash"],
                            @[@"a slash first", @"slash"], @[@"a bang first", @"bang"],
                            @[@"a space, then a dash", @"  --add-dir /tmp Write the notes."],
                            @[@"a dash in the middle", @"Write the notes -- then stop."]]) {
        // A name in the table, or the words themselves.
        NSString *why = TabWordsWhyNot(TabAskWords(SampleWords64(each[1])));
        printf("%s: %s\n", [each[0] UTF8String], why ? why.UTF8String : "allowed");
    }
    PrintLine(@"== A record read back (OpenedRecordRead)");
    NSString *sid = @"00000000-0000-4000-8000-000000000009";
    NSDictionary *good = @{@"sessionId": sid, @"openedBy": @"s1", @"folder": web, @"at": @2e12};
    NSArray *records = @[
        @[@"whole, in its own file", good, OpenedRecordName(sid)],
        @[@"in a file named for another session", good, @"00000000-0000-4000-8000-000000000008.json"],
        @[@"a session id that isn't a plain id", @{@"sessionId": @"../team", @"openedBy": @"s1", @"folder": web,
                                                   @"at": @2e12}, @"../team.json"],
        @[@"an asker that isn't a plain id", @{@"sessionId": sid, @"openedBy": @"s1\nrm", @"folder": web,
                                               @"at": @2e12}, OpenedRecordName(sid)],
        @[@"opened by itself", @{@"sessionId": sid, @"openedBy": sid, @"folder": web, @"at": @2e12},
          OpenedRecordName(sid)],
        @[@"a folder that isn't a full path", @{@"sessionId": sid, @"openedBy": @"s1", @"folder": @"code/acme-web",
                                                @"at": @2e12}, OpenedRecordName(sid)],
        @[@"no time", @{@"sessionId": sid, @"openedBy": @"s1", @"folder": web}, OpenedRecordName(sid)],
        @[@"not a record", @[sid], OpenedRecordName(sid)],
    ];
    for (NSArray *each in records)
        printf("%s: %s\n", [each[0] UTF8String], OpenedRecordRead(each[1], each[2]) ? "read" : "refused");
    PrintLine(@"== When a record goes (OpenedGone)");
    printf("a second before 3 days since its session was seen: %s\n",
           OpenedGone(2e12, 2e12 + kOpenedKeptForMs - 1000) ? "goes" : "kept");
    printf("a second after: %s\n", OpenedGone(2e12, 2e12 + kOpenedKeptForMs + 1000) ? "goes" : "kept");
}

#pragma mark The steps

// Steps, each one argument: `row <id> <repo|tree|plain|none>`, a session's row (in Own Terminal); `runs-in <id>
// <own|app|none>`, the app it runs in (Own Terminal, Chat App, or none known); `terminals <both|picked|none>`, the
// terminals Whozmove opens tabs in (Own Terminal and Picked Terminal, the one picked for new conversations; Picked
// Terminal alone; none); `ended <id>`, its session ended; `gone <id>`, its row no longer listed; `ask <id> <words>
// <folder>`, its ask (SampleWords64's words, a place's name or - for its own); `trusted <place>`, the agent trusts
// that folder; `lock-trust` and `unlock-trust`, the agent can't record a trust, and can again; `tab-fails`,
// `tab-works`, `tab-holds` and `tab-answers`, how the terminals answer (why not, opened, not yet, and then opened);
// `open <id>`, `trust <id>`, `notnow <id>`, your press on its card, for the ask it shows; `stale <id>`, Open for an ask
// gone since; `wrong <id>`, the button its card doesn't show; `listed <n>`, the nth new session listed; `later
// <seconds>`, the clock on; `rows`, each row's tabAsk and openedBy; `tabs`, what the terminals were asked to open;
// `words`, the words kept for them; `swap <place>`, that folder replaced by a link to another repo (acme-api), as a session might after it asked; `kept`, what's in the folder; `bad <kind>`, a record that isn't one put there;
// `relaunch`, a new copy reading it back; `cases`, the plain functions; `log`, whether panel.log has a word of an ask;
// and `logged`, its lines since the last, without their times.
static int PrintOpenTab(Core *core, NSArray<NSString *> *steps) {
    if (HomeIsYourOwn()) {
        fprintf(stderr, "--print-open-tab runs only in a throwaway home\n");
        return 2;
    }
    __block double now = 2e12;
    NSString *code = MakeProjects(), *folder = AppDir(@"opened");
    [NSFileManager.defaultManager createDirectoryAtPath:folder.stringByDeletingLastPathComponent
                            withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0700} error:nil];
    StandInTerminal *own = [StandInTerminal new], *picked = [StandInTerminal new];
    own.appId = @"example.own";
    own.name = @"Own Terminal";
    picked.appId = @"example.picked";
    picked.name = @"Picked Terminal";
    for (StandInTerminal *each in @[own, picked]) {
        each.asked = [NSMutableArray array];
        each.held = [NSMutableArray array];
    }
    StandInApp *app = [StandInApp new];
    app.appId = @"example.chat";
    app.name = @"Chat App";
    StandInAgent *agent = [StandInAgent new];
    agent.trusted = [NSMutableArray array];
    __block NSArray<id<CommandHost>> *terminals = @[own, picked];
    __block id<CommandHost> pickedNow = picked;
    NSMutableDictionary<NSString *, id> *hosts = [NSMutableDictionary dictionary];
    NSMutableSet<NSString *> *ended = [NSMutableSet set];
    __block NSUInteger made = 0;
    NSString *(^newId)(NSUInteger) = ^NSString *(NSUInteger n) {
        return [NSString stringWithFormat:@"00000000-0000-4000-8000-%012lu", (unsigned long)n];
    };
    Starts *starts = [[Starts alloc] initWithCore:core];
    TabOpener *(^make)(void) = ^TabOpener * {
        TabOpener *opener = [[TabOpener alloc] initWithCore:core starts:starts];
        opener.clock = ^double { return now; };
        opener.givenRuns = ^BOOL(Row *row) { return ![ended containsObject:row.sessionId]; };
        opener.givenHost = ^id<Host>(Row *row) {
            id host = hosts[row.sessionId] ?: own;
            return host == NSNull.null ? nil : host;
        };
        opener.givenTerminals = ^NSArray<id<CommandHost>> * { return terminals; };
        opener.givenPicked = ^id<CommandHost> { return pickedNow; };
        opener.givenAgent = agent;
        opener.givenId = ^NSString * { return newId(++made); };
        [opener keepIn:folder];
        return opener;
    };
    __block TabOpener *opener = make();
    NSMutableDictionary<NSString *, Row *> *rows = [NSMutableDictionary dictionary];
    NSMutableArray<NSString *> *order = [NSMutableArray array];
    NSUInteger logRead = 0, bads = 0;
    NSArray<Row *> *(^listed)(void) = ^NSArray<Row *> * {
        NSMutableArray *all = [NSMutableArray array];
        for (NSString *sessionId in order) [all addObject:rows[sessionId]];
        return all;
    };
    // Until what the opener set going is done, but a tab a terminal holds back.
    void (^settle)(void) = ^{
        NSDate *until = [NSDate dateWithTimeIntervalSinceNow:10];
        while ((opener.busy && !own.held.count && !picked.held.count) && until.timeIntervalSinceNow > 0)
            [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
        // Starts' own queue, which writes and drops the words, has had its turn too.
        [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    };
    for (NSString *step in steps) {
        NSArray<NSString *> *words = [step componentsSeparatedByString:@" "];
        NSString *verb = words.firstObject, *sessionId = words.count > 1 ? words[1] : @"";
        NSString *rest = words.count > 2 ? words[2] : @"";
        printf("== %s\n", step.UTF8String);
        if ([verb isEqual:@"row"]) {
            if (!rows[sessionId]) [order addObject:sessionId];
            rows[sessionId] = SampleRow(sessionId, rest, code);
            [ended removeObject:sessionId];
        } else if ([verb isEqual:@"runs-in"]) {
            hosts[sessionId] = [rest isEqual:@"app"] ? app : [rest isEqual:@"none"] ? NSNull.null : own;
        } else if ([verb isEqual:@"terminals"]) {
            terminals = [sessionId isEqual:@"both"] ? @[own, picked] : [sessionId isEqual:@"picked"] ? @[picked] : @[];
            pickedNow = terminals.count ? picked : nil;
        } else if ([verb isEqual:@"ended"]) {
            [ended addObject:sessionId];
        } else if ([verb isEqual:@"gone"]) {
            [order removeObject:sessionId];
            [rows removeObjectForKey:sessionId];
        } else if ([verb isEqual:@"ask"]) {
            NSString *place = words.count > 3 ? Place(words[3], code) : nil;
            NSMutableDictionary *asked = [@{@"ask": @"open-tab", @"words64": SampleWords64(rest)} mutableCopy];
            if (place) asked[@"folder"] = place;
            Row *row = rows[sessionId] ?: SampleRow(sessionId, @"none", code);
            PrintLine(Homeless([opener ask:asked from:row]));
            settle();
        } else if ([verb isEqual:@"trusted"]) {
            [agent.trusted addObject:Place(sessionId, code) ?: sessionId];
        } else if ([verb isEqual:@"lock-trust"] || [verb isEqual:@"unlock-trust"]) {
            agent.locked = [verb isEqual:@"lock-trust"] ? @"its settings were being saved just then: try again" : nil;
        } else if ([@[@"tab-fails", @"tab-works", @"tab-holds"] containsObject:verb]) {
            for (StandInTerminal *each in @[own, picked]) {
                each.refuse = [verb isEqual:@"tab-fails"] ? [NSString stringWithFormat:@"%@ didn't let Whozmove open "
                                                             @"a tab: allow it in System Settings", each.name] : nil;
                each.hold = [verb isEqual:@"tab-holds"];
            }
        } else if ([verb isEqual:@"tab-answers"]) {
            for (StandInTerminal *each in @[own, picked]) {
                each.hold = NO;
                for (void (^done)(NSString *) in each.held) done(nil);
                [each.held removeAllObjects];
            }
            settle();
        } else if ([@[@"open", @"trust", @"notnow", @"stale", @"wrong"] containsObject:verb]) {
            [opener rows:listed()];
            NSDictionary *shown = rows[sessionId].tabAsk;
            NSString *act = [verb isEqual:@"stale"] ? @"open" : [verb isEqual:@"notnow"] ? @"notNow"
                : [verb isEqual:@"wrong"] ? ([shown[@"trust"] isEqual:@YES] ? @"open" : @"trust") : verb;
            NSNumber *at = [verb isEqual:@"stale"] ? @([shown[@"at"] doubleValue] - 1000) : shown[@"at"] ?: @0;
            [opener answer:act for:sessionId at:at];
            settle();
        } else if ([verb isEqual:@"swap"]) {
            NSString *path = Place(sessionId, code);
            [NSFileManager.defaultManager removeItemAtPath:path error:nil];
            [NSFileManager.defaultManager createSymbolicLinkAtPath:path withDestinationPath:Place(@"api", code) error:nil];
            printf("%s is a link to another repo's folder now\n", sessionId.UTF8String);
        } else if ([verb isEqual:@"listed"]) {
            NSString *sid = newId((NSUInteger)sessionId.integerValue);
            if (!rows[sid]) [order addObject:sid];
            Row *row = SampleRow(sid, @"repo", code);
            rows[sid] = row;
        } else if ([verb isEqual:@"later"]) {
            now += sessionId.doubleValue * 1000;
        } else if ([verb isEqual:@"rows"]) {
            [starts watch:listed()];
            [opener rows:listed()];
            settle();
            for (NSString *each in order) {
                NSMutableDictionary *shown = [rows[each].tabAsk mutableCopy];
                // Times as seconds from now, and long words by their length, so a run reads the same every time.
                if (shown[@"at"]) shown[@"at"] = [NSString stringWithFormat:@"%+.0fs", ([shown[@"at"] doubleValue] - now) / 1000];
                if ([shown[@"words"] length] > 200)
                    shown[@"words"] = [NSString stringWithFormat:@"(%lu characters)", (unsigned long)[shown[@"words"] length]];
                printf("%s: %s%s\n", each.UTF8String, shown ? JSONLine(shown).UTF8String : "no card",
                       rows[each].openedBy ? [@", opened by " stringByAppendingString:rows[each].openedBy].UTF8String : "");
            }
        } else if ([verb isEqual:@"tabs"]) {
            for (StandInTerminal *each in @[own, picked])
                for (NSDictionary *tab in each.asked)
                    PrintLine(Homeless([NSString stringWithFormat:@"%@: in %@, %@, running %@", each.name, tab[@"folder"],
                                        [tab[@"forward"] boolValue] ? @"brought forward" : @"behind",
                                        tab[@"command"]]));
            for (NSString *trusted in agent.trusted) PrintLine(Homeless([@"trusted: " stringByAppendingString:trusted]));
        } else if ([verb isEqual:@"words"]) {
            NSString *kept = AppDir(@"starts");
            NSArray *names = [[NSFileManager.defaultManager contentsOfDirectoryAtPath:kept error:nil]
                              sortedArrayUsingSelector:@selector(compare:)];
            printf("%lu file%s of words for a tab\n", (unsigned long)names.count, names.count == 1 ? "" : "s");
            for (NSString *name in names) {
                NSString *path = [kept stringByAppendingPathComponent:name];
                NSDictionary *about = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
                NSString *text = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil];
                printf("   %s, %s: %s\n", name.UTF8String,
                       about.filePosixPermissions == 0600 ? "only you can read it" : "readable by others",
                       Clip(text ?: @"", 60).UTF8String);
            }
        } else if ([verb isEqual:@"kept"]) {
            NSDictionary *about = [NSFileManager.defaultManager attributesOfItemAtPath:folder error:nil];
            NSArray *names = [[NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:nil]
                              sortedArrayUsingSelector:@selector(compare:)];
            printf("%lu file%s%s\n", (unsigned long)names.count, names.count == 1 ? "" : "s",
                   !about ? "" : about.filePosixPermissions == 0700 ? ", in a folder only you can open" : ", in a folder others can open");
            for (NSString *name in names) {
                NSString *path = [folder stringByAppendingPathComponent:name];
                NSDictionary *its = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil];
                NSMutableDictionary *record = [AsRecord(ReadJSON(path)) mutableCopy];
                if (AsNumber(record[@"at"])) record[@"at"] = [NSString stringWithFormat:@"%+.0fs", ([record[@"at"] doubleValue] - now) / 1000];
                NSString *mode = its.filePosixPermissions == 0600 ? @"only you can read it"
                    : [NSString stringWithFormat:@"mode %lo", (unsigned long)its.filePosixPermissions];
                printf("   %s, %s: %s\n", name.UTF8String, mode.UTF8String, record ? JSONLine(record).UTF8String : "not JSON");
            }
        } else if ([verb isEqual:@"bad"]) {
            NSString *sid = newId(90 + ++bads);
            NSDictionary *bad = @{
                @"named": @{@"sessionId": newId(99), @"openedBy": @"s1", @"folder": Place(@"main", code), @"at": @(now)},
                @"id": @{@"sessionId": @"s 1", @"openedBy": @"s1", @"folder": Place(@"main", code), @"at": @(now)},
                @"self": @{@"sessionId": sid, @"openedBy": sid, @"folder": Place(@"main", code), @"at": @(now)},
                @"folder": @{@"sessionId": sid, @"openedBy": @"s1", @"folder": @"acme-web", @"at": @(now)},
            }[sessionId];
            NSString *name = [sessionId isEqual:@"id"] ? @"s 1.json" : OpenedRecordName(sid);
            NSData *data = bad ? [NSJSONSerialization dataWithJSONObject:bad options:0 error:nil]
                               : [@"{not json" dataUsingEncoding:NSUTF8StringEncoding];
            [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil error:nil];
            [data writeToFile:[folder stringByAppendingPathComponent:name] atomically:YES];
            printf("put %s there\n", name.UTF8String);
        } else if ([verb isEqual:@"relaunch"]) {
            opener = make();
        } else if ([verb isEqual:@"cases"]) {
            PrintCases(code);
        } else if ([verb isEqual:@"log"]) {
            NSString *log = [NSString stringWithContentsOfFile:AppDir(@"panel.log") encoding:NSUTF8StringEncoding
                                                         error:nil] ?: @"";
            BOOL said = NO;
            for (NSString *word in @[@"login loop", @"PAY-142", @"npm test", @"release notes", @"Check it"])
                said = said || [log containsString:word];
            printf("panel.log %s a word of an ask\n", said ? "HAS" : "has none of");
        } else if ([verb isEqual:@"logged"]) {
            NSString *log = [NSString stringWithContentsOfFile:AppDir(@"panel.log") encoding:NSUTF8StringEncoding
                                                         error:nil] ?: @"";
            NSArray<NSString *> *lines = [log componentsSeparatedByString:@"\n"];
            for (NSUInteger i = logRead; i < lines.count; i++) {
                NSRange gap = [lines[i] rangeOfString:@"  "];
                if (gap.location != NSNotFound) PrintLine(Homeless([lines[i] substringFromIndex:NSMaxRange(gap)]));
            }
            logRead = lines.count ? lines.count - 1 : 0;
        } else {
            fprintf(stderr, "--print-open-tab: no step %s\n", verb.UTF8String);
            return 2;
        }
    }
    return 0;
}

NSDictionary<NSString *, PrintMode> *TabOpenerPrintModes(void) {
    return @{@"--print-open-tab": ^int(Core *core, NSArray<NSString *> *arguments) { return PrintOpenTab(core, arguments); }};
}
