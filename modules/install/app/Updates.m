// Updates: a newer Whozmove out through Homebrew, said, and restarted into once Homebrew has put it in.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "Updates.h"
#import "HomebrewFacts.h"
#import "Row.h"
#import "Files.h"
#import "Log.h"
#import "Printing.h"

static const NSTimeInterval kLookEvery = 6 * 60 * 60;
static const NSTimeInterval kReceiptEvery = 60;

NSString *const kWhozmoveReleases = @"https://github.com/whozmove/whozmove/releases";

static NSString *UpdatesFile(void) {
    return AppDir(@"updates.json");
}

// What updates.json keeps, {putAway, restartedFor}, changed key by key: a null takes a key out. Whether it was written.
static BOOL Keep(NSDictionary *changes) {
    NSMutableDictionary *all = [AsRecord(ReadJSON(UpdatesFile())) mutableCopy] ?: [NSMutableDictionary dictionary];
    [changes enumerateKeysAndObjectsUsingBlock:^(NSString *key, id value, BOOL *stop) {
        if (value == NSNull.null) [all removeObjectForKey:key];
        else all[key] = value;
    }];
    NSData *json = [NSJSONSerialization dataWithJSONObject:all options:0 error:nil];
    [NSFileManager.defaultManager createDirectoryAtPath:AppDir(nil) withIntermediateDirectories:YES
                                             attributes:@{NSFilePosixPermissions: @0700} error:nil];
    if ([json writeToFile:UpdatesFile() atomically:YES]) return YES;
    LogProblem(@"updates: couldn't keep what it noted");
    return NO;
}

BOOL VersionBefore(NSString *a, NSString *b) {
    return [a compare:b options:NSNumericSearch] == NSOrderedAscending;
}

static NSString *Text(NSString *path) {
    return path ? [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:nil] : nil;
}

NSDictionary *NewerVersion(NSString *prefix, NSString *own, NSString *(^fetch)(NSURL *url), NSString **said) {
    NSDictionary *receipt = AsRecord(ReadJSON(HomebrewReceipt(prefix, kWhozmoveCask)));
    NSString *tap = AsText(AsRecord(receipt[@"source"])[@"tap"]);
    if (!tap || !TapCaskFile(prefix, tap, kWhozmoveCask)) {
        *said = @"not installed by Homebrew, so no new version is looked for";
        return nil;
    }
    // Homebrew has put a newer one in already (from your terminal, its quit of this copy not gone through): this copy
    // is to restart.
    NSString *installed = AsText(AsRecord(receipt[@"source"])[@"version"]);
    if (installed.length && VersionBefore(own, installed)) {
        *said = [NSString stringWithFormat:@"%@ is installed, and this is %@", installed, own];
        return @{@"version": installed, @"tap": tap, @"installed": @YES};
    }
    NSString *here = CaskVersion(Text(TapCaskFile(prefix, tap, kWhozmoveCask)));
    NSURL *url = TapCaskOnGitHub(tap, kWhozmoveCask);
    NSString *there = url && fetch ? CaskVersion(fetch(url)) : nil;
    NSString *newest = !here ? there : !there ? here : VersionBefore(here, there) ? there : here;
    if (!newest) {
        *said = [NSString stringWithFormat:@"no version found in %@'s cask, on this Mac or on GitHub", tap];
        return nil;
    }
    if (!VersionBefore(own, newest)) {
        *said = [NSString stringWithFormat:@"%@ is the newest in %@", own, tap];
        return nil;
    }
    *said = [NSString stringWithFormat:@"%@ is out in %@ (this is %@)", newest, tap, own];
    return @{@"version": newest, @"tap": tap, @"command": BrewUpgradeCommand(tap, kWhozmoveCask)};
}

// Where Homebrew put the app it installed: its Caskroom keeps a link to it, under the version its receipt names. nil
// when that can't be read.
static NSString *HomebrewsCopy(NSString *prefix, NSString *appName) {
    NSDictionary *receipt = AsRecord(ReadJSON(HomebrewReceipt(prefix, kWhozmoveCask)));
    NSString *link = CaskroomApp(prefix, kWhozmoveCask, AsText(AsRecord(receipt[@"source"])[@"version"]), appName);
    NSString *to = link ? [NSFileManager.defaultManager destinationOfSymbolicLinkAtPath:link error:nil] : nil;
    if (!to.length) return nil;
    return to.isAbsolutePath ? to : [link.stringByDeletingLastPathComponent stringByAppendingPathComponent:to];
}

// Whether `copy` is Whozmove as `app` is: an app of the same name and the same bundle id, so Open It opens Whozmove,
// never whatever else a link was pointed at.
static BOOL SameApp(NSString *copy, NSString *app) {
    if (![copy.pathExtension isEqualToString:@"app"] || ![copy.lastPathComponent isEqualToString:app.lastPathComponent])
        return NO;
    NSString *(^bundleId)(NSString *) = ^NSString *(NSString *path) {
        NSString *info = [path stringByAppendingPathComponent:@"Contents/Info.plist"];
        return AsText([NSDictionary dictionaryWithContentsOfFile:info][@"CFBundleIdentifier"]);
    };
    NSString *ours = bundleId(app);
    return ours.length && [bundleId(copy) isEqualToString:ours];
}

@interface Updates ()
@property (copy) NSString *prefix, *own;
@property (assign) BOOL fromCheckout;
@property (strong) dispatch_queue_t queue;
@property (assign) BOOL looking, lookAgain;
@property (assign) NSTimeInterval lookedAt;
@property (assign) NSTimeInterval receiptReadAt; // when the receipt's date was last read, and what it was then
@property (assign) double receiptAt;
@property (strong) NSDictionary *newer;    // the newer version out, as the last look found it
@property (copy) NSString *away;           // the version you put away
@property (copy) NSString *restartedFor;   // the version this copy last restarted into
@property (copy) NSString *said;           // what the log said last, on the queue
@property (copy) NSString *lastFromGitHub; // GitHub's copy of the cask as it last answered, on the queue
@end

@implementation Updates

- (instancetype)initWithPrefix:(NSString *)prefix version:(NSString *)own fromCheckout:(BOOL)checkout {
    if (!(self = [super init])) return nil;
    self.prefix = prefix;
    self.own = own;
    self.fromCheckout = checkout;
    self.queue = dispatch_queue_create("whozmove.updates", DISPATCH_QUEUE_SERIAL);
    NSDictionary *kept = AsRecord(ReadJSON(UpdatesFile()));
    self.away = AsText(kept[@"putAway"]);
    self.restartedFor = AsText(kept[@"restartedFor"]);
    return self;
}

- (NSDictionary *)found {
    NSString *version = self.newer[@"version"];
    if (!version) return nil;
    if ([self.newer[@"installed"] boolValue]) {
        if (self.newer[@"elsewhere"]) {
            NSMutableDictionary *found = [@{@"version": version, @"installed": @YES,
                                            @"elsewhere": self.newer[@"elsewhere"]} mutableCopy];
            if (self.newer[@"reinstall"]) found[@"reinstall"] = self.newer[@"reinstall"];
            return found;
        }
        if ([version isEqualToString:self.restartedFor])
            return @{@"version": version, @"installed": @YES, @"stillOld": @YES, @"own": self.own};
        return @{@"version": version, @"installed": @YES};
    }
    if ([version isEqualToString:self.away]) return nil;
    return @{@"version": version, @"command": self.newer[@"command"]};
}

// A build from a checkout updates with git, so it never looks. Each outcome is said in the log once, until it changes.
- (void)look {
    if (self.fromCheckout || !self.own.length) return;
    if (self.looking) {
        self.lookAgain = YES;
        return;
    }
    self.looking = YES;
    self.lookedAt = NSDate.date.timeIntervalSince1970;
    // A look GitHub doesn't answer (no network, too slow) goes by its last answer, so a version found there doesn't
    // fold away while you're offline.
    NSString *(^fetch)(NSURL *) = self.fetch;
    NSString *app = self.app;
    NSString *(^fromGitHub)(NSURL *) = fetch ? ^NSString *(NSURL *url) {
        NSString *answer = fetch(url);
        if (answer) self.lastFromGitHub = answer;
        return answer ?: self.lastFromGitHub;
    } : nil;
    dispatch_async(self.queue, ^{
        NSString *said = nil;
        NSDictionary *newer = NewerVersion(self.prefix, self.own, fromGitHub, &said);
        // A version installed restarts this copy only when it's the one Homebrew replaced. Any other copy is told
        // where Homebrew's is, when that's Whozmove; when it isn't, or can't be found (""), the command that puts
        // Homebrew's copy in again (`reinstall`).
        if ([newer[@"installed"] boolValue] && app.length) {
            NSString *copy = HomebrewsCopy(self.prefix, app.lastPathComponent);
            if (!(copy && [RealPath(copy) isEqualToString:RealPath(app)])) {
                NSMutableDictionary *found = [newer mutableCopy];
                found[@"elsewhere"] = copy && SameApp(copy, app) ? copy : @"";
                NSString *reinstall = BrewReinstallCommand(newer[@"tap"], kWhozmoveCask);
                if (![found[@"elsewhere"] length] && reinstall) found[@"reinstall"] = reinstall;
                newer = found;
            }
        }
        if (![said isEqualToString:self.said]) {
            self.said = said;
            PanelLog(@"updates: %@", said);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            self.looking = NO;
            NSDictionary *before = self.found;
            self.newer = newer;
            if (![self.found isEqual:before] && (self.found || before) && self.onFound) self.onFound();
            if (self.lookAgain) {
                self.lookAgain = NO;
                [self look];
            }
        });
    });
}

- (BOOL)working {
    return self.looking;
}

- (void)tick {
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    if (now - self.lookedAt >= kLookEvery) [self look];
    // Homebrew writes its receipt last as it puts a version in, from your terminal too (HomebrewFacts.h): its date,
    // read once a minute, has the next look come at once rather than hours later.
    if (!self.fromCheckout && now - self.receiptReadAt >= kReceiptEvery) {
        self.receiptReadAt = now;
        double at = FileModifiedAt(HomebrewReceipt(self.prefix, kWhozmoveCask));
        if (self.receiptAt && at != self.receiptAt) [self look];
        self.receiptAt = at;
    }
}

// Only a version out is put away: one installed is to restart, whatever was put away before.
- (void)putAway:(NSString *)version {
    NSDictionary *found = self.found;
    if (!version.length || !found[@"command"] || ![version isEqualToString:found[@"version"]]) return;
    self.away = version;
    Keep(@{@"putAway": version});
    PanelLog(@"updates: %@ put away until a newer one", version);
    if (self.onFound) self.onFound();
}

- (BOOL)restartingFor:(NSString *)version {
    if (!version.length) return NO;
    self.restartedFor = version;
    return Keep(@{@"restartedFor": version});
}

@end

NSString *RestartWaits(NSArray<Row *> *rows, BOOL (^changing)(Row *row), BOOL busy, BOOL switchesOn, BOOL panelShown,
                       BOOL panelInUse) {
    for (Row *row in rows)
        if ((row.ask && ![row.ask[@"legacy"] boolValue]) || row.switchAsk) return @"request";
    for (Row *row in rows)
        if (changing && changing(row)) return @"session";
    if (busy) return @"session";
    if (switchesOn) return @"switches";
    if (!panelShown) return @"hidden";
    if (panelInUse) return @"panel";
    return nil;
}

#pragma mark Print mode

// Each case: Homebrew's receipt (its tap, or none), the cask in Homebrew's copy of the tap and GitHub's (a version, a
// garbled file, or none: no answer), and this copy's version.
static NSDictionary<NSString *, NSDictionary *> *UpdateCases(void) {
    NSString *(^cask)(NSString *) = ^NSString *(NSString *version) {
        return [NSString stringWithFormat:@"cask \"whozmove\" do\n  version \"%@\"\n  sha256 \"0\"\nend\n", version];
    };
    return @{
        @"newer": @{@"tap": @"whozmove/tap", @"here": cask(@"0.2.1"), @"there": cask(@"0.2.1"), @"own": @"0.2.0"},
        @"same": @{@"tap": @"whozmove/tap", @"here": cask(@"0.2.0"), @"there": cask(@"0.2.0"), @"own": @"0.2.0"},
        @"older": @{@"tap": @"whozmove/tap", @"here": cask(@"0.1.9"), @"own": @"0.2.0"},
        @"newer-by-a-part": @{@"tap": @"whozmove/tap", @"here": cask(@"0.2.10"), @"own": @"0.2.9"},
        @"github-ahead": @{@"tap": @"whozmove/tap", @"here": cask(@"0.2.0"), @"there": cask(@"0.2.2"),
                           @"own": @"0.2.0"},
        @"github-behind": @{@"tap": @"whozmove/tap", @"here": cask(@"0.2.3"), @"there": cask(@"0.2.1"),
                            @"own": @"0.2.0"},
        @"no-network": @{@"tap": @"whozmove/tap", @"here": cask(@"0.2.1"), @"own": @"0.2.0"},
        @"tap-not-published": @{@"tap": @"whozmove/tap", @"own": @"0.2.0"},
        @"garbled-cask": @{@"tap": @"whozmove/tap", @"here": @"cask \"whozmove\" do\n  version :latest\nend\n",
                           @"there": @"<html>Not Found</html>", @"own": @"0.2.0"},
        @"another-tap": @{@"tap": @"someone/casks", @"here": cask(@"0.3.0"), @"own": @"0.2.0"},
        @"not-homebrew": @{@"own": @"0.2.0", @"there": cask(@"0.2.1")},
        @"strange-tap": @{@"tap": @"../../etc", @"here": cask(@"9.9.9"), @"own": @"0.2.0"},
        @"dash-tap": @{@"tap": @"-x/tap", @"here": cask(@"9.9.9"), @"own": @"0.2.0"},
        @"installed-not-restarted": @{@"tap": @"whozmove/tap", @"installed": @"0.2.1", @"here": cask(@"0.2.1"),
                                      @"own": @"0.2.0"},
        @"test-tap": @{@"tap": @"whozmove/test", @"here": cask(@"0.2.1"), @"own": @"0.2.0"},
        // Updates itself, look by look: what GitHub's copy says before each (null: no answer), your × and the panel
        // opening again.
        @"checkout-never-looks": @{@"tap": @"whozmove/tap", @"own": @"0.2.0", @"checkout": @YES,
                                   @"steps": @[@{@"there": cask(@"0.2.1")}, @"look"]},
        @"put-away-stays-away": @{@"tap": @"whozmove/tap", @"own": @"0.2.0",
                                  @"steps": @[@{@"there": cask(@"0.2.1")}, @"look", @"putAway", @"reopen", @"look"]},
        @"newer-after-put-away": @{@"tap": @"whozmove/tap", @"own": @"0.2.0",
                                   @"steps": @[@{@"there": cask(@"0.2.1")}, @"look", @"putAway",
                                               @{@"there": cask(@"0.2.2")}, @"look"]},
        @"offline-keeps-what-github-said": @{@"tap": @"whozmove/tap", @"here": cask(@"0.2.0"), @"own": @"0.2.0",
                                             @"steps": @[@{@"there": cask(@"0.2.1")}, @"look",
                                                         @{@"there": NSNull.null}, @"look"]},
        // Installed from the terminal, this copy the one Homebrew replaced (its Caskroom links to it) or another: your
        // × doesn't hide it; restarted once, a copy that comes up old says so.
        @"installed-put-away": @{@"tap": @"whozmove/tap", @"installed": @"0.3.1", @"own": @"0.3.0",
                                 @"copy": @"homebrew", @"steps": @[@"look", @"putAway", @"look"]},
        @"restarted-came-up-old": @{@"tap": @"whozmove/tap", @"installed": @"0.3.1", @"own": @"0.3.0",
                                    @"copy": @"homebrew", @"steps": @[@"look", @"restarting", @"reopen", @"look"]},
        @"installed-from-terminal": @{@"tap": @"whozmove/tap", @"here": cask(@"0.3.1"), @"own": @"0.3.0",
                                      @"copy": @"homebrew", @"steps": @[@"look", @"minute", @"terminal", @"minute"]},
        @"installed-elsewhere": @{@"tap": @"whozmove/tap", @"installed": @"0.3.1", @"own": @"0.3.0",
                                  @"copy": @"elsewhere", @"steps": @[@"look"]},
        @"installed-no-link": @{@"tap": @"whozmove/tap", @"installed": @"0.3.1", @"own": @"0.3.0",
                                @"copy": @"unlinked", @"steps": @[@"look"]},
        @"installed-link-not-whozmove": @{@"tap": @"whozmove/tap", @"installed": @"0.3.1", @"own": @"0.3.0",
                                          @"copy": @"notWhozmove", @"steps": @[@"look"]},
        // Whozmove's folder can't be written: the restart can't be noted, so it isn't counted as done.
        @"restart-not-noted": @{@"tap": @"whozmove/tap", @"installed": @"0.3.1", @"own": @"0.3.0",
                                @"copy": @"homebrew", @"steps": @[@"look", @"unwritable", @"restarting", @"reopen",
                                                                  @"look", @"restarting"]},
    };
}

// Runs the main run loop until `updates` has no look under way, 10 seconds at most.
static void SettleUpdates(Updates *updates) {
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:10];
    while (updates.working && until.timeIntervalSinceNow > 0)
        [NSRunLoop.currentRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.01]];
}

// What the line hears, in words: the version, and how it stands.
static NSString *Described(NSDictionary *found) {
    if (!found) return @"none";
    NSString *version = found[@"version"];
    if ([found[@"installed"] boolValue])
        return [NSString stringWithFormat:@"%@ installed%@", version,
                found[@"elsewhere"] ? ([found[@"elsewhere"] length] ? @", Homebrew's copy elsewhere"
                    : [NSString stringWithFormat:@", no Whozmove where Homebrew put it: %@",
                                                 found[@"reinstall"] ?: @"no command"])
                : [found[@"stillOld"] boolValue] ? @", this copy still old" : @""];
    return [NSString stringWithFormat:@"%@ out", version];
}

static void LinkHomebrewsCopy(NSString *prefix, NSString *version, NSString *app);

// A case's steps, through Updates itself: what the line hears after each, and how often GitHub was asked.
static NSDictionary *RunSteps(NSDictionary *setup, NSString *prefix, NSString *app) {
    __block NSString *there = nil;
    __block NSInteger asked = 0;
    NSString *own = setup[@"own"];
    BOOL checkout = [setup[@"checkout"] boolValue];
    Updates *(^opening)(void) = ^Updates * {
        Updates *updates = [[Updates alloc] initWithPrefix:prefix version:own fromCheckout:checkout];
        updates.app = app;
        updates.fetch = ^NSString *(NSURL *url) {
            @synchronized (setup) { asked++; return there; }
        };
        return updates;
    };
    Updates *updates = opening();
    NSMutableArray *looks = [NSMutableArray array];
    for (id step in setup[@"steps"]) {
        NSString *label = step;
        if ([step isKindOfClass:NSDictionary.class]) {
            id answer = step[@"there"];
            @synchronized (setup) { there = [answer isKindOfClass:NSString.class] ? answer : nil; }
            continue;
        }
        if ([step isEqual:@"look"]) {
            [updates look];
            SettleUpdates(updates);
        } else if ([step isEqual:@"putAway"]) {
            [updates putAway:updates.found[@"version"]];
        } else if ([step isEqual:@"reopen"]) {
            updates = opening();
        } else if ([step isEqual:@"restarting"]) {
            BOOL noted = [updates restartingFor:updates.found[@"version"]];
            label = [NSString stringWithFormat:@"restarting, noted: %@", noted ? @"yes" : @"no"];
        } else if ([step isEqual:@"unwritable"]) {
            // updates.json can't be written: a folder holds its place.
            NSString *inTheWay = [UpdatesFile() stringByAppendingPathComponent:@"in-the-way"];
            [NSFileManager.defaultManager createDirectoryAtPath:inTheWay withIntermediateDirectories:YES attributes:nil
                                                          error:nil];
        } else if ([step isEqual:@"terminal"]) {
            // `brew upgrade` in your terminal: the receipt names the new version, written a little later.
            NSString *receipt = HomebrewReceipt(prefix, kWhozmoveCask);
            NSString *version = CaskVersion(setup[@"here"]);
            NSDictionary *record = @{@"source": @{@"tap": setup[@"tap"], @"version": version}};
            [[NSJSONSerialization dataWithJSONObject:record options:0 error:nil] writeToFile:receipt atomically:YES];
            LinkHomebrewsCopy(prefix, version, app);
            NSDate *later = [NSDate dateWithTimeIntervalSinceNow:5];
            [NSFileManager.defaultManager setAttributes:@{NSFileModificationDate: later} ofItemAtPath:receipt
                                                  error:nil];
        } else if ([step isEqual:@"minute"]) {
            // A minute on: the tick reads the receipt's date again.
            updates.receiptReadAt = 0;
            [updates tick];
            SettleUpdates(updates);
        }
        [looks addObject:[NSString stringWithFormat:@"%@: %@", label, Described(updates.found)]];
    }
    return @{@"steps": looks, @"asked GitHub": @(asked)};
}

// What a restart into a new version waits for, with sample rows: a request the panel answers, one only its terminal
// does, a "Switch model?" question, a pick going in, words Send is typing in, sessions waiting to reload, a session's
// switch on, the panel hidden, and in use.
static NSArray *RestartWaitCases(void) {
    Row *(^row)(NSDictionary *) = ^Row *(NSDictionary *fields) {
        Row *made = [[Row alloc] initWithFields:@{@"sessionId": @"s1", @"cwd": @"/tmp/project"}];
        made.ask = fields[@"ask"];
        made.goingIn = fields[@"goingIn"];
        made.switchAsk = fields[@"switchAsk"];
        return made;
    };
    // Going in, as Send has it: a pick or a question on its way, or words it's typing (here, any row so marked).
    BOOL (^changing)(Row *) = ^BOOL(Row *one) {
        return one.goingIn.count > 0 || one.switchAsk.count > 0 || [one.cwd isEqualToString:@"/tmp/typing"];
    };
    Row *typing = [[Row alloc] initWithFields:@{@"sessionId": @"s2", @"cwd": @"/tmp/typing"}];
    NSArray *idle = @[row(@{})];
    // Each: its rows, then busy, a switch on, the panel shown, in use.
    NSArray *cases = @[
        @[@"nothing waits", idle, @NO, @NO, @YES, @NO],
        @[@"a request the panel answers", @[row(@{@"ask": @{@"tool": @"Bash"}})], @NO, @NO, @YES, @NO],
        @[@"a request only its terminal answers", @[row(@{@"ask": @{@"tool": @"Bash", @"legacy": @YES}})], @NO, @NO,
          @YES, @NO],
        @[@"a model switch asked", @[row(@{@"switchAsk": @{@"to": @"opus"}})], @NO, @NO, @YES, @NO],
        @[@"a pick going into a session", @[row(@{@"goingIn": @{@"field": @"model"}})], @NO, @NO, @YES, @NO],
        @[@"words the panel is typing in", @[typing], @NO, @NO, @YES, @NO],
        @[@"sessions waiting to reload, or the hooks being checked", idle, @YES, @NO, @YES, @NO],
        @[@"a session's switch on", idle, @NO, @YES, @YES, @NO],
        @[@"the panel hidden", idle, @NO, @NO, @NO, @NO],
        @[@"you on the panel", idle, @NO, @NO, @YES, @YES],
        @[@"a request, while you're on the panel", @[row(@{@"ask": @{@"tool": @"Bash"}})], @NO, @NO, @YES, @YES],
    ];
    NSMutableArray *printed = [NSMutableArray array];
    for (NSArray *one in cases)
        [printed addObject:@{@"case": one[0],
                             @"waits for": RestartWaits(one[1], changing, [one[2] boolValue], [one[3] boolValue],
                                                        [one[4] boolValue], [one[5] boolValue])
                                           ?: @"nothing: it restarts"}];
    return printed;
}

// This copy, in the case's Applications, and Homebrew's link to the copy it put in, for `version`: to this one, to
// another (`elsewhere`), to an app of the same name that isn't Whozmove (`notWhozmove`), or none (`unlinked`).
static void LinkHomebrewsCopy(NSString *prefix, NSString *version, NSString *app) {
    NSString *link = CaskroomApp(prefix, kWhozmoveCask, version, app.lastPathComponent);
    if (!link) return;
    [NSFileManager.defaultManager createDirectoryAtPath:link.stringByDeletingLastPathComponent
                            withIntermediateDirectories:YES attributes:nil error:nil];
    [NSFileManager.defaultManager removeItemAtPath:link error:nil];
    [NSFileManager.defaultManager createSymbolicLinkAtPath:link withDestinationPath:app error:nil];
}

int PrintUpdates(NSArray<NSString *> *cases) {
    if (HomeIsYourOwn()) {
        fprintf(stderr, "--print-updates writes into Whozmove's folder in $HOME: run it with a throwaway HOME, as "
                        "modules/install/tests/test.sh does\n");
        return 2;
    }
    NSDictionary *setups = UpdateCases();
    NSMutableArray *printed = [NSMutableArray array];
    for (NSString *name in cases) {
        if ([name isEqualToString:@"restart-waits"]) {
            [printed addObjectsFromArray:RestartWaitCases()];
            continue;
        }
        NSDictionary *setup = setups[name];
        if (!setup) {
            fprintf(stderr, "no case named %s\n", name.UTF8String);
            return 2;
        }
        NSFileManager *files = NSFileManager.defaultManager;
        NSString *prefix = [NSTemporaryDirectory() stringByAppendingPathComponent:
                            [@"whozmove-updates-" stringByAppendingString:NSUUID.UUID.UUIDString]];
        NSString *tap = setup[@"tap"];
        NSString *installed = setup[@"installed"] ?: setup[@"own"];
        NSString *receipt = HomebrewReceipt(prefix, kWhozmoveCask);
        if (tap) {
            [files createDirectoryAtPath:receipt.stringByDeletingLastPathComponent withIntermediateDirectories:YES
                              attributes:nil error:nil];
            NSDictionary *record = @{@"source": @{@"tap": tap, @"version": installed}};
            [[NSJSONSerialization dataWithJSONObject:record options:0 error:nil] writeToFile:receipt atomically:YES];
            NSString *file = TapCaskFile(prefix, tap, kWhozmoveCask);
            if (file && setup[@"here"]) {
                [files createDirectoryAtPath:file.stringByDeletingLastPathComponent withIntermediateDirectories:YES
                                  attributes:nil error:nil];
                [setup[@"here"] writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
            }
        }
        NSString *app = nil;
        if (setup[@"copy"]) {
            // Each sample app with its bundle id, made up: Whozmove's, or another app's.
            void (^sample)(NSString *, NSString *) = ^(NSString *path, NSString *bundleId) {
                NSString *contents = [path stringByAppendingPathComponent:@"Contents"];
                [files createDirectoryAtPath:contents withIntermediateDirectories:YES attributes:nil error:nil];
                [@{@"CFBundleIdentifier": bundleId} writeToFile:[contents stringByAppendingPathComponent:@"Info.plist"]
                                                     atomically:YES];
            };
            app = [prefix stringByAppendingPathComponent:@"Applications/Whozmove.app"];
            sample(app, @"com.example.whozmove");
            NSString *other = [prefix stringByAppendingPathComponent:@"Other/Whozmove.app"];
            sample(other, @"com.example.whozmove");
            NSString *notWhozmove = [prefix stringByAppendingPathComponent:@"Elsewhere/Whozmove.app"];
            sample(notWhozmove, @"com.example.notes");
            if ([setup[@"copy"] isEqual:@"homebrew"]) LinkHomebrewsCopy(prefix, installed, app);
            if ([setup[@"copy"] isEqual:@"elsewhere"]) LinkHomebrewsCopy(prefix, installed, other);
            if ([setup[@"copy"] isEqual:@"notWhozmove"]) LinkHomebrewsCopy(prefix, installed, notWhozmove);
        }
        [files removeItemAtPath:UpdatesFile() error:nil];
        if (setup[@"steps"]) {
            NSMutableDictionary *run = [RunSteps(setup, prefix, app) mutableCopy];
            run[@"case"] = name;
            [printed addObject:run];
            [files removeItemAtPath:prefix error:nil];
            continue;
        }
        __block NSString *asked = nil;
        NSString *said = nil;
        NSDictionary *newer = NewerVersion(prefix, setup[@"own"], ^NSString *(NSURL *url) {
            asked = url.absoluteString;
            return setup[@"there"];
        }, &said);
        [printed addObject:@{@"case": name, @"found": newer ?: NSNull.null, @"said": said ?: NSNull.null,
                             @"asked GitHub": asked ?: NSNull.null}];
        [files removeItemAtPath:prefix error:nil];
    }
    return PrintJSON(printed);
}
