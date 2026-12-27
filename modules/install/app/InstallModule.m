// InstallModule: the install module's face for the core (contracts/Module.h): Whozmove setting itself up as it opens
// (Install), looked at again while it waits; the sessions running since before the hooks went in, reloaded from the
// panel (Reloads); a newer version out through Homebrew, said and never installed (Updates), and restarted into once
// Homebrew has put it in place of this copy, when nothing waits for it; Open at Login in the pawn menu (LoginItem); the
// line under the header told how it stands, and its presses; the cards on the panel's back, on Git's page and the one
// the agent's settings go on; Whozmove Helper's copy put in place as it opens, and a line when it can't be used; and
// its print modes.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Cocoa/Cocoa.h>
#import <ServiceManagement/ServiceManagement.h>
#import "Module.h"
#import "Notice.h"
#import "Agent.h"
#import "Core.h"
#import "PanelWindow.h"
#import "Row.h"
#import "Allowed.h"
#import "Send.h"
#import "Page.h"
#import "Builds.h"
#import "Files.h"
#import "Links.h"
#import "Log.h"
#import "Processes.h"
#import "Helper.h"
#import "Install.h"
#import "Reloads.h"
#import "Rows.h"
#import "LoginItem.h"
#import "LaunchdFacts.h"
#import "HomebrewFacts.h"
#import "Updates.h"
#import "ToolsFacts.h"

// Whether macOS's installer for Apple's developer tools is open: from its question until they're in, or you close it.
static BOOL InstallerOpen(void) {
    return [NSRunningApplication runningApplicationsWithBundleIdentifier:kToolsInstallerId].count > 0;
}

// Has macOS ask whether to install them, in its own window: it puts them in from there.
static void AskForTools(void) {
    NSDictionary *run = RunBriefly(kToolsInstallCommand, @[kToolsInstallFlag], nil, 10, 4096, YES);
    NSString *said = run ? [[[NSString alloc] initWithData:run[@"out"] encoding:NSUTF8StringEncoding]
                            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet] : nil;
    PanelLog(@"install: asked macOS to install Apple's developer tools -> %@", said.length ? said
             : run ? run[@"status"] : @"didn't start");
}

@interface InstallModule : NSObject <Module, WhozmoveAgain>
@property (weak) Core *core;
@property (strong) Install *install;
@property (strong) Reloads *reloads;
@property (strong) Updates *updates;
// A press that came while a check was under way, judged again once it has ended.
@property (copy) NSString *pressed;
// Open at Login, in the pawn menu; and whether you've turned Whozmove off in System Settings' Login Items, where only
// you can turn it back on, so a press takes you there.
@property (strong) NSMenuItem *loginItem;
@property (assign) BOOL loginOffInSettings;
// Your last press on it, until the check's queue has done it, so its tick follows the press at once.
@property (strong) NSNumber *loginWanted;
@property (weak) id<AgentInstall> agent;
// What a restart into the version Homebrew put in waits for, as RestartWaits last said, for the line.
@property (copy) NSString *restartWaits;
@property (copy) NSArray<NSDictionary *> *switchesOn; // {name, session}: each switch on, which a restart turns off
@end

@implementation InstallModule

+ (NSString *)moduleName {
    return @"install";
}

- (instancetype)initWithCore:(Core *)core {
    if (!(self = [super init])) return nil;
    self.core = core;
    return self;
}

// Made here, not in setting up, as a print run never sets itself up: the agent is found once every module is made.
- (void)launch {
    id<AgentInstall> agent = [self.core agentsThat:@protocol(AgentInstall)].firstObject;
    self.agent = agent;
    NSString *hooks = [NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"plugin"];
    Install *install = [[Install alloc] initWithApp:NSBundle.mainBundle.bundlePath builtByAgent:BuiltByAgent()
                                              hooks:hooks];
    install.agentHere = ^BOOL { return agent.onThisMac; };
    install.label = NSBundle.mainBundle.bundleIdentifier;
    install.program = NSBundle.mainBundle.executablePath;
    install.launchctl = ^NSString *(NSArray<NSString *> *arguments) {
        NSDictionary *run = RunBriefly(kLaunchctl, arguments, nil, 10, 65536, NO);
        if (!run || [run[@"status"] intValue] != 0) return nil;
        return [[NSString alloc] initWithData:run[@"out"] encoding:NSUTF8StringEncoding] ?: @"";
    };
    install.tools = ^ToolsAnswer (BOOL now) { return now ? DeveloperToolsLookNow() : DeveloperToolsState(); };
    install.installer = ^BOOL { return InstallerOpen(); };
    install.askTools = ^{ AskForTools(); };
    install.connect = ^NSDictionary *(NSString *answer, BOOL before, NSString *from) {
        return [agent connect:answer before:before from:from];
    };
    install.hooksTake = ^BOOL { return agent.hooksTakePanel; };
    install.stamp = ^NSString * { return agent.hooksStamp; };
    __weak typeof(self) weakSelf = self;
    Reloads *reloads = agent ? [[Reloads alloc] initWithCore:self.core agent:agent] : nil;
    reloads.onChange = ^{ [weakSelf tell]; };
    self.reloads = reloads;
    // Sessions running since before the hooks went in need reloading only while they're in.
    install.onFound = ^(NSDictionary *found) {
        BOOL in = [@[@"ready", @"added", @"updated"] containsObject:AsText(found[@"state"]) ?: @""];
        weakSelf.reloads.hooksAt = in ? AsNumber(found[@"hooksAt"]) : nil;
        // A press waiting for a check goes once nothing is queued any more (Open at Login may be, behind it).
        NSString *pressed = weakSelf.install.working ? nil : weakSelf.pressed;
        if (!weakSelf.install.working) weakSelf.loginWanted = nil;
        if (pressed) {
            weakSelf.pressed = nil;
            [weakSelf act:pressed];
        } else {
            [weakSelf tell];
        }
    };
    self.install = install;
    [install check:nil];
    // Whozmove Helper's copy in Whozmove's folder, put in place now rather than as the first program starts.
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{ PutHelperInPlaceNow(); });
    // A new version out, for a copy Homebrew installed; a build from a checkout (one with a build record,
    // RunningBuild in parts/builds) never looks.
    NSString *own = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"];
    Updates *updates = [[Updates alloc] initWithPrefix:kHomebrewPrefix version:own fromCheckout:RunningBuild() != nil];
    updates.fetch = ^NSString *(NSURL *url) { return FetchText(url); };
    updates.app = NSBundle.mainBundle.bundlePath;
    updates.onFound = ^{ [weakSelf tell]; };
    self.updates = updates;
    [updates look];
}

// GitHub's copy of the cask: a plain request, with no sign-in, cookies or cache, given up after 10 seconds. Only a
// page that answered with it counts. Called off the main thread.
static NSString *FetchText(NSURL *url) {
    NSURLSessionConfiguration *config = NSURLSessionConfiguration.ephemeralSessionConfiguration;
    config.timeoutIntervalForRequest = 10;
    config.timeoutIntervalForResource = 10;
    NSURLSession *session = [NSURLSession sessionWithConfiguration:config];
    dispatch_semaphore_t answered = dispatch_semaphore_create(0);
    __block NSString *text = nil;
    [[session dataTaskWithURL:url completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
        NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode
                                                                             : 0;
        if (!error && status == 200 && data.length < 65536)
            text = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
        dispatch_semaphore_signal(answered);
    }] resume];
    dispatch_semaphore_wait(answered, dispatch_time(DISPATCH_TIME_NOW, (int64_t)(12 * NSEC_PER_SEC)));
    [session finishTasksAndInvalidate];
    return text;
}

- (void)pageLoaded {
    [self tell];
}

// A look that starts by itself tells the line too, so its button waits while it's under way.
- (void)tick {
    BOOL was = self.install.working;
    [self.install tick];
    if (!was && self.install.working) [self tell];
    [self.reloads tick];
    [self.updates tick];
}

// Once the rows are whole, each session that runs without the hooks is marked, for its row; and a newer version
// Homebrew has put in restarts once nothing waits for it, judged on this read of the rows.
- (void)rows:(NSArray<Row *> *)rows phase:(RowPhase)phase {
    if (phase != RowPhaseListed) return;
    [self.reloads mark:rows];
    NSDictionary *found = self.updates.found;
    if (![found[@"installed"] boolValue]) {
        self.restartWaits = nil;
        self.switchesOn = nil;
        return;
    }
    // Each switch on, by its name and its session's, which any restart turns off: the line names them by each button
    // that restarts.
    Allowed *allowed = self.core.allowed;
    NSMutableArray *switchesOn = [NSMutableArray array];
    for (Row *row in rows)
        for (SessionSwitch *one in allowed.switches)
            if ([allowed isOn:one.key for:row])
                [switchesOn addObject:@{@"name": one.title ?: @"",
                                        @"session": row.name.length ? row.name : row.cwd.lastPathComponent ?: @""}];
    NSString *waits = nil;
    if (!found[@"stillOld"] && !found[@"elsewhere"]) {
        Send *send = self.core.send;
        BOOL busy = [AsNumber(self.reloads.summary[@"waiting"]) integerValue] > 0 || self.install.working;
        waits = RestartWaits(rows, ^BOOL(Row *row) { return [send reachOf:row].changing; }, busy,
                             switchesOn.count > 0, self.core.window.shown, [self.core.window inUseWithin:5]);
        if (!waits) {
            [self restartIntoNewVersion:YES];
            return;
        }
    }
    if (![waits ?: @"" isEqualToString:self.restartWaits ?: @""]
        || ![switchesOn isEqualToArray:self.switchesOn ?: @[]]) {
        self.restartWaits = waits;
        self.switchesOn = switchesOn;
        [self tell];
    }
}

#pragma mark The line, and the presses

// The line under the header, told how things stand each time that changes, as a press sets a check going, and when
// the page loads again: {state, detail, triedAgain, since, busy, reload, update}, busy while a check is under way, when
// the line's button waits, reload how the sessions running since before the hooks went in stand (Reloads' summary), and
// update a newer version out (Updates' found).
- (void)tell {
    NSDictionary *found = self.install.found;
    if (!found || !self.core.page.ready) return;
    NSMutableDictionary *told = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"state", @"detail", @"triedAgain", @"since"])
        if (found[key]) told[key] = found[key];
    told[@"busy"] = @(self.install.working || self.pressed != nil);
    if (self.reloads.summary) told[@"reload"] = self.reloads.summary;
    NSDictionary *update = self.updates.found;
    if ([update[@"installed"] boolValue]) {
        NSMutableDictionary *waiting = [update mutableCopy];
        if ([@[@"request", @"session", @"switches"] containsObject:self.restartWaits ?: @""])
            waiting[@"waits"] = self.restartWaits;
        if (self.switchesOn.count) waiting[@"switches"] = self.switchesOn;
        update = waiting;
    }
    if (update) told[@"update"] = update;
    [self.core.page call:@"setInstall" with:@[told]];
}

- (NSDictionary<NSString *, void (^)(NSDictionary *)> *)messages {
    __weak typeof(self) weakSelf = self;
    return @{@"install": ^(NSDictionary *msg) {
        NSString *action = AsText(msg[@"action"]);
        if ([action isEqualToString:@"copyUpgrade"]) [weakSelf copyUpgrade];
        else if ([action isEqualToString:@"copyReinstall"]) [weakSelf copyReinstall];
        else if ([action isEqualToString:@"restart"]) [weakSelf restartIntoNewVersion:NO];
        else if ([action isEqualToString:@"putAwayUpdate"]) [weakSelf.updates putAway:AsText(msg[@"version"])];
        else if ([action isEqualToString:@"reloadAll"] || [action isEqualToString:@"reload"]) {
            if ([action isEqualToString:@"reloadAll"]) [weakSelf.reloads reloadAll];
            else [weakSelf.reloads reload:AsText(msg[@"sessionId"])];
            // Each row says it waits or reloads, as you press, while nothing works too.
            [weakSelf.core.rows refresh];
        } else [weakSelf act:action];
    }};
}

// A press on the line or one of the cards on the panel's back, if it still fits how things stand (one made just as they
// changed does nothing; one made while a check is under way waits for it, then is judged by what it found): Install
// has macOS open its installer, unless they're in or it's open; Add Back, Turn On and Try Again go to the agent; each
// on the check's queue, one at a time. Get Claude Code opens its install page in your browser. The line is told how
// things stand after every press, as its button waits from the press until it is.
- (void)act:(NSString *)action {
    if (self.install.working && action) {
        self.pressed = action;
        [self tell];
        return;
    }
    NSDictionary *found = self.install.found;
    NSString *state = found[@"state"];
    NSDictionary<NSString *, NSArray<NSString *> *> *fits = @{@"addBack": @[@"removed"], @"turnOn": @[@"turnedOff"],
                                                              @"retry": @[@"failed", @"notTaken"]};
    BOOL fit = !found ? NO
             : [action isEqualToString:@"tools"] ? [self.toolsNow isEqualToString:@"missing"]
             : [action isEqualToString:@"getAgent"] ? [state isEqualToString:@"noCommand"]
             : action && state && [fits[action] containsObject:state];
    if ([action isEqualToString:@"tools"] && [self.toolsNow isEqualToString:@"tooOld"]) {
        OpenLink(@"x-apple.systempreferences:com.apple.Software-Update-Settings.extension");
    } else if (fit && [action isEqualToString:@"getAgent"]) {
        NSURL *page = self.agent.installPage;
        if (page) OpenLink(page.absoluteString);
    } else if (fit) {
        PanelLog(@"install: %@ pressed", action);
        [self.install check:action];
    }
    [self tell];
}

#pragma mark A new version

// A brew command put on the clipboard for you to paste in a terminal: Whozmove never runs brew itself.
static void CopyCommand(NSString *command) {
    [NSPasteboard.generalPasteboard clearContents];
    [NSPasteboard.generalPasteboard setString:command forType:NSPasteboardTypeString];
    PanelLog(@"updates: copied \"%@\"", command);
}

// The command that updates it.
- (void)copyUpgrade {
    NSString *command = self.updates.found[@"command"];
    if (command) CopyCommand(command);
}

// The command that puts Homebrew's copy in again, for a copy Homebrew didn't replace when Whozmove isn't where
// Homebrew's link leads.
- (void)copyReinstall {
    NSString *command = self.updates.found[@"reinstall"];
    if (command) CopyCommand(command);
}

#pragma mark Getting it again (WhozmoveAgain)

// The command that installs this copy again, for one Homebrew installed (its receipt names the tap it came from), read
// as a print run reads the Mac's files; nil for one it didn't.
- (NSString *)reinstallCommand {
    NSDictionary *receipt = AsRecord(ReadJSON(MachineFile(HomebrewReceipt(kHomebrewPrefix, kWhozmoveCask))));
    NSString *tap = AsText(AsRecord(receipt[@"source"])[@"tap"]);
    return tap.length ? BrewReinstallCommand(tap, kWhozmoveCask) : nil;
}

- (NSDictionary *)wayToGetWhozmoveAgain {
    NSString *command = [self reinstallCommand];
    return command ? @{@"title": @"Copy Command",
                       @"says": [NSString stringWithFormat:@"Copy Command puts %@ on the clipboard, for your terminal",
                                 command]}
                   : @{@"title": @"Download Whozmove", @"says": @"Download Whozmove opens the page it comes from"};
}

- (void)getWhozmoveAgain {
    NSString *command = [self reinstallCommand];
    if (command) CopyCommand(command);
    else OpenLink(kWhozmoveReleases);
}

// Which way forward the helper's line offers: none (it works, or a new version in place waits for a restart), getting
// Whozmove again (the copy it carries is missing or broken), or Try Again (anything else). Decided apart from the line,
// so --print-helper-notice checks it.
typedef NS_ENUM(NSInteger, HelperWay) { HelperWayNone, HelperWayGetWhozmoveAgain, HelperWayTryAgain };
static HelperWay HelperNoticeWay(NSString *problem, BOOL awaitsRestart, BOOL needsWhozmoveAgain) {
    if (!problem || awaitsRestart) return HelperWayNone;
    return needsWhozmoveAgain ? HelperWayGetWhozmoveAgain : HelperWayTryAgain;
}

// `Whozmove --print-helper-notice`: the way forward the helper's line offers in each case. The install module's tests
// check it.
static int PrintHelperNotice(void) {
    const char *ways[] = {"no line", "get Whozmove again", "Try Again"};
    printf("works: %s\n", ways[HelperNoticeWay(nil, NO, NO)]);
    printf("its copy couldn't be put in place: %s\n", ways[HelperNoticeWay(@"a copy", NO, NO)]);
    printf("this copy of Whozmove carries none, or a broken one: %s\n", ways[HelperNoticeWay(@"carried", NO, YES)]);
    printf("a new version in place waits for a restart: %s\n", ways[HelperNoticeWay(@"restart", YES, NO)]);
    return 0;
}

// While Whozmove Helper can't be used (Helper.h), every program starts as its own with no permissions, so git and
// your Deploy command are refused in Documents, Desktop and Downloads without a word from macOS: one line says so,
// with Try Again, or the way to get Whozmove again when the copy it carries is what's wrong. None while a new version
// in place waits for a restart: the update's own line says to restart, and a build put in place restarts by itself.
- (NSArray<Notice *> *)notices {
    NSString *problem = HelperProblem();
    HelperWay way = HelperNoticeWay(problem, HelperAwaitsRestart(), HelperNeedsWhozmoveAgain());
    if (way == HelperWayNone) return @[];
    Notice *notice = [Notice noticeWithKey:@"helper" level:NoticeSoon
                                      text:[NSString stringWithFormat:@"Whozmove Helper isn't working (%@), so git and "
                                            @"your Deploy command can't open projects in Documents, Desktop or "
                                            @"Downloads.%@", problem, StartedProgramsMayAskForApps()
                                            ? @" Meanwhile, if macOS asks whether a program may control another app, "
                                              @"choose Don't Allow: an Allow there holds for every project's programs."
                                            : @""]];
    notice.title = @"Whozmove Helper";
    notice.since = problem;
    __weak typeof(self) weakSelf = self;
    if (way == HelperWayGetWhozmoveAgain) {
        notice.button = [self wayToGetWhozmoveAgain][@"title"];
        notice.press = ^{ [weakSelf getWhozmoveAgain]; };
    } else {
        notice.button = @"Try Again";
        notice.press = ^{
            dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{ HelperTryAgain(); });
        };
    }
    return @[notice];
}

// Homebrew put the new version in place of this one, which still runs: it's opened again from where it is (or, for a
// copy Homebrew didn't replace, Homebrew's own copy is opened) once this copy has ended, as a copy opened sooner would
// bow out to it; should this copy still run after 10 seconds, nothing is opened, and it carries on. By a shell of its
// own with a clean environment, and in the background (`open -g`), so the app you're typing in keeps the keyboard. The
// version is noted first, so a copy that comes up still old says so rather than restarting again; by itself
// (`byItself`), it doesn't restart when that note couldn't be kept.
- (void)restartIntoNewVersion:(BOOL)byItself {
    NSDictionary *found = self.updates.found;
    if (![found[@"installed"] boolValue]) return;
    NSString *app = found[@"elsewhere"] ?: NSBundle.mainBundle.bundlePath;
    if (!app.length) return;
    if (![self.updates restartingFor:found[@"version"]] && byItself) {
        LogProblem(@"updates: couldn't note the restart, so it doesn't restart by itself");
        [self tell];
        return;
    }
    PanelLog(@"updates: restarting into %@", found[@"version"]);
    NSString *wait = @"i=0; while kill -0 \"$1\" 2>/dev/null; do [ $i -ge 100 ] && exit 0; sleep 0.1; i=$((i+1)); "
                     @"done; /usr/bin/open -g \"$0\"";
    pid_t pid = SpawnDetached(@"/bin/sh", @[@"-c", wait, app, [NSString stringWithFormat:@"%d", getpid()]],
                              @{@"PATH": @"/usr/bin:/bin"}, nil, nil);
    if (pid <= 0) {
        [self tell];
        LogProblem(@"updates: couldn't start Whozmove again, so it's left running");
        return;
    }
    // Stopped as a Deploy stops it (the app catches SIGTERM and ends as a restart), not by terminate:, which counts as
    // a Quit: a Quit forgets what a session had ticked, and this restart should leave it all for one press to bring back.
    kill(getpid(), SIGTERM);
}

#pragma mark Open at Login

// Ticked while Whozmove opens at login, as the last check found; outside an Applications folder, where nothing is set
// up, it isn't there. macOS also says whether you've turned Whozmove off in its Login Items: then it's unticked, and a
// press opens Login Items, as only you can turn it on there.
- (NSArray<MenuEntry *> *)menuEntries {
    self.loginItem = [[NSMenuItem alloc] initWithTitle:@"Open at Login" action:@selector(pressLogin)
                                         keyEquivalent:@""];
    self.loginItem.target = self;
    MenuEntry *entry = [MenuEntry entryIn:MenuSectionApp order:10 item:self.loginItem];
    __weak typeof(self) weakSelf = self;
    entry.willOpen = ^{ [weakSelf showLogin]; };
    [self showLogin];
    return @[entry];
}

- (void)showLogin {
    NSNumber *login = self.loginWanted ?: AsNumber(self.install.found[@"login"]);
    self.loginItem.hidden = login == nil;
    BOOL on = login.boolValue;
    self.loginOffInSettings = NO;
    if (on && self.install.label) {
        NSURL *file = [NSURL fileURLWithPath:LoginItemPath(self.install.label)];
        self.loginOffInSettings = [SMAppService statusForLegacyURL:file] == SMAppServiceStatusRequiresApproval;
    }
    self.loginItem.state = on && !self.loginOffInSettings ? NSControlStateValueOn : NSControlStateValueOff;
}

- (void)pressLogin {
    if (self.loginOffInSettings) {
        [SMAppService openSystemSettingsLoginItems];
        return;
    }
    BOOL on = self.loginItem.state != NSControlStateValueOn;
    self.loginWanted = @(on);
    self.loginItem.state = on ? NSControlStateValueOn : NSControlStateValueOff;
    [self.install openAtLogin:on];
}

#pragma mark On the panel's back

// How the developer tools stand, for Git's page: while macOS's installer for them is open, as the last check found;
// otherwise as they are now, checking while macOS couldn't be asked yet, as the line waits then too.
- (NSString *)toolsNow {
    if ([self.install.found[@"tools"] isEqualToString:@"installing"]) return @"installing";
    ToolsAnswer stand = DeveloperToolsState();
    return stand == ToolsAnswerFound ? @"in" : stand == ToolsAnswerNotAsked ? @"checking"
         : stand == ToolsAnswerTooOld ? @"tooOld" : @"missing";
}

// What the line asks stays on the panel's back, with its button, so what you put away with its × can be done later:
// Apple's developer tools on Git's page, which git needs whatever else is set up, and Whozmove's plugin on the page the
// agent's settings go on (Claude Code's are on Claude's), under the agent's name.
- (NSArray<AppEntry *> *)appEntries {
    __weak typeof(self) weakSelf = self;
    AppStatus *tools = [AppStatus statusWithKey:@"tools" title:@"Apple's command line developer tools"
                                            now:^NSDictionary * {
                                                return ToolsCard(weakSelf.toolsNow, weakSelf.install.working);
                                            }
                                          press:^{ [weakSelf act:@"tools"]; }];
    tools.section = @"Developer tools";
    NSMutableArray<AppEntry *> *entries = [NSMutableArray arrayWithObject:[AppEntry statuses:@[tools] forApp:@"git"]];
    id<AgentInstall> agent = self.agent ?: [self.core agentsThat:@protocol(AgentInstall)].firstObject;
    if (agent.appId) {
        AppStatus *plugin = [AppStatus statusWithKey:@"plugin" title:@"Whozmove's plugin"
                                                 now:^NSDictionary * {
                                                     return PluginCard(weakSelf.install.found, weakSelf.install.working);
                                                 }
                                               press:^{
                                                   [weakSelf act:PluginCard(weakSelf.install.found, NO)[@"action"]];
                                               }];
        plugin.section = agent.name;
        [entries addObject:[AppEntry statuses:@[plugin] forApp:agent.appId]];
    }
    return entries;
}

+ (NSDictionary<NSString *, PrintMode> *)printModes {
    return @{
        @"--print-install": ^(Core *core, NSArray<NSString *> *arguments) { return PrintInstall(arguments); },
        @"--print-install-cards": ^(Core *core, NSArray<NSString *> *arguments) { return PrintInstallCards(); },
        @"--print-updates": ^(Core *core, NSArray<NSString *> *arguments) { return PrintUpdates(arguments); },
        @"--print-helper-notice": ^(Core *core, NSArray<NSString *> *arguments) { return PrintHelperNotice(); },
    };
}

@end
