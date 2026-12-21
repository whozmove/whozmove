// StartsModule: new conversations' face for the core (Module): the card's messages, the starts still waiting matched to
// the sessions they became, a session's ask for a new tab (`open-tab`, TabOpener) and your press on its card, New
// Conversation in the pawn menu, ⌃⌥N's switch in Settings, and the print modes the tests check.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Cocoa/Cocoa.h>
#import "Module.h"
#import "Core.h"
#import "Focus.h"
#import "Page.h"
#import "PanelWindow.h"
#import "Files.h"
#import "Menus.h"
#import "Printing.h"
#import "Starts.h"
#import "Shortcut.h"
#import "TabOpener.h"
#import "Worktrees.h"

// ⌃⌥N from any app, on until its switch in Settings is turned off.
static NSString *const kNewShortcut = @"newConversationShortcut";

// `Whozmove --print-starts`: what sample starts would run, as JSON, then quit: a terminal start's command, with and
// without words, and the link the app that keeps conversations opens a new one with (Claude Desktop's), with words of
// every kind (quotes, a new line, the characters a link's query gives meaning to) and with words too long for a link,
// which go into its box another way; and the command an ended session is opened again with, for one of the agent's
// ids and for something else (which it never runs).
static int PrintStarts(Core *core) {
    NSString *sid = @"0b6f6b9e-3c0f-4f53-8e2a-6e1f0d8b2c11";
    NSString *file = [AppDir(@"starts") stringByAppendingPathComponent:[sid stringByAppendingPathExtension:@"txt"]];
    NSString *words = @"Fix the \"login\" page's loop: 50% of tickets & = + # it\nthen test it";
    id<ConversationHost> desktop = [core hostsThat:@protocol(ConversationHost)].firstObject;
    id<AgentStarts> agent = [core agentsThat:@protocol(AgentStarts)].firstObject;
    NSString *long_ = [@"" stringByPaddingToLength:desktop.linkWordsMax + 1 withString:@"x" startingAtIndex:0];
    return PrintJSON(@{@"terminal, no words": [agent startCommand:sid wordsFile:nil] ?: NSNull.null,
                       @"terminal, words": [agent startCommand:sid wordsFile:file] ?: NSNull.null,
                       @"desktop, no words": [desktop newConversationLink:@""].absoluteString ?: NSNull.null,
                       @"desktop, words": [desktop newConversationLink:words].absoluteString ?: NSNull.null,
                       @"desktop, words too long for a link":
                           [desktop newConversationLink:long_].absoluteString ?: NSNull.null,
                       @"terminal, an ended session carried on": [agent resumeCommand:sid wordsFile:nil] ?: NSNull.null,
                       @"terminal, an ended session carried on, with words":
                           [agent resumeCommand:sid wordsFile:file] ?: NSNull.null,
                       @"terminal, not a session's id":
                           [agent resumeCommand:@"x; echo hi" wordsFile:nil] ?: NSNull.null});
}

// `Whozmove --print-worktrees [--make] <folder> <target>…`: what the repo the folder is in has (its own folder, its
// worktrees, its branches with no folder), then whether each target can have a worktree, where it would go and what it
// would start from, as JSON, then quit; with --make, each is made in turn. A target is a new branch's name (`name`, or
// `name:base` to start it from another branch than the repo's base) or a branch that's there (`+branch`).
static int PrintWorktrees(Core *core, NSArray<NSString *> *arguments) {
    BOOL make = [arguments.firstObject isEqual:@"--make"];
    NSArray *rest = make ? [arguments subarrayWithRange:NSMakeRange(1, arguments.count - 1)] : arguments;
    if (rest.count < 1) {
        fprintf(stderr, "usage: Whozmove --print-worktrees [--make] <folder> <target>...\n");
        return 2;
    }
    Worktrees *worktrees = [[Worktrees alloc] initWithCore:core];
    NSMutableDictionary *targets = [NSMutableDictionary dictionary];
    for (NSString *spec in [rest subarrayWithRange:NSMakeRange(1, rest.count - 1)]) {
        NSArray *parts = [spec componentsSeparatedByString:@":"];
        NSDictionary *target = [spec hasPrefix:@"+"] ? @{@"kind": @"branch", @"name": [spec substringFromIndex:1]}
            : parts.count > 1 ? @{@"kind": @"new", @"name": parts[0], @"base": parts[1]} : @{@"kind": @"new", @"name": spec};
        targets[spec] = make ? [worktrees make:target in:rest[0]] : [worktrees check:target in:rest[0]];
    }
    return PrintJSON(@{@"has": [worktrees listIn:rest[0]], @"targets": targets});
}

@interface StartsModule : NSObject <Module, NewConversations>
@property (weak) Core *core;
@property (strong) Starts *starts;      // made as the app starts: it clears the words left from earlier starts
@property (strong) TabOpener *opener;   // and the tabs sessions ask for, which open through it
@property (strong) Shortcut *shortcut;
@property BOOL toldDesktop;  // whether the card was last told Claude Desktop's sessions are tracked
@end

@implementation StartsModule

+ (NSString *)moduleName {
    return @"starts";
}

- (instancetype)initWithCore:(Core *)core {
    if (!(self = [super init])) return nil;
    self.core = core;
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kNewShortcut: @YES}];
    return self;
}

+ (NSDictionary<NSString *, PrintMode> *)printModes {
    NSMutableDictionary<NSString *, PrintMode> *modes = [TabOpenerPrintModes() mutableCopy];
    modes[@"--print-starts"] = ^(Core *core, NSArray *a) { return PrintStarts(core); };
    modes[@"--print-worktrees"] = ^(Core *core, NSArray *a) { return PrintWorktrees(core, a); };
    return modes;
}

- (void)launch {
    self.starts = [[Starts alloc] initWithCore:self.core];
    self.opener = [[TabOpener alloc] initWithCore:self.core starts:self.starts];
    [self.opener keepIn:AppDir(@"opened")];
    // A conversation started in a terminal tab that comes forward is opened from here: an answer about the tab before
    // it, already on its way, isn't taken, and the new session is the one you're on once it's listed.
    __weak Core *core = self.core;
    self.starts.onTabForward = ^(id<Host> terminal, NSString *sessionId) {
        [core.focus tabCameForward:terminal session:sessionId];
    };
    __weak typeof(self) weakSelf = self;
    self.shortcut = [[Shortcut alloc] initWithAction:^{ [weakSelf openStart]; }];
    self.shortcut.on = SwitchedOn(kNewShortcut);
}

- (void)pageLoaded {
    [self tellOptions];
}

// The card is told again once Claude Desktop's sessions are tracked or not, as you turn them on or off on Claude's
// page, or Claude Desktop comes or goes.
- (void)tick {
    id<ConversationHost> desktop = [self.core hostsThat:@protocol(ConversationHost)].firstObject;
    if (self.starts && desktop.tracked != self.toldDesktop) [self tellOptions];
}

- (void)tellOptions {
    if (!self.starts) return;
    NSDictionary *options = self.starts.options;
    self.toldDesktop = [options[@"desktop"] boolValue];
    [self.core.page call:@"setStartOptions" with:@[options]];
}

- (NSDictionary<NSString *, void (^)(NSDictionary *)> *)messages {
    __weak typeof(self) weakSelf = self;
    return @{
        @"start": ^(NSDictionary *msg) { [weakSelf.starts start:msg]; },
        @"checkFolder": ^(NSDictionary *msg) { [weakSelf.starts checkFolder:msg]; },
        @"checkWorktreeName": ^(NSDictionary *msg) { [weakSelf.starts checkWorktreeName:msg]; },
        @"listBranches": ^(NSDictionary *msg) { [weakSelf.starts listBranches:msg]; },
        @"startMenu": ^(NSDictionary *msg) { [weakSelf.starts menu:msg]; },
        @"startWay": ^(NSDictionary *msg) { [weakSelf.starts way:msg]; },
        // Open (or Trust Folder and Open) or Not Now on a session's ask for a tab, for the ask that card showed.
        @"tabAnswer": ^(NSDictionary *msg) {
            [weakSelf.opener answer:AsText(msg[@"act"]) for:AsText(msg[@"sessionId"]) at:AsNumber(msg[@"at"])];
        },
    };
}

// A session's ask for a new tab, shown on its row for your Open: it opens nothing in the session's name, so it needs
// no switch, at any level of session. It logs who asked and where itself, never a word of what it asked.
- (NSDictionary<NSString *, SessionAsk *> *)sessionAsks {
    __weak typeof(self) weakSelf = self;
    SessionAsk *open = [SessionAsk askShowing:^NSString *(Row *row, pid_t process, NSDictionary *asked) {
        TabOpener *opener = weakSelf.opener;
        return opener ? [opener ask:asked from:row] : @"refused: Whozmove is starting up: ask again in a moment";
    }];
    open.logsItself = YES;
    return @{@"open-tab": open};
}

// Each session's work: the starts still waiting are matched to the sessions they became, or given up on. Once the rows
// are whole: each session's ask for a tab, on its row, and who asked for each tab that opened.
- (void)rows:(NSArray<Row *> *)rows phase:(RowPhase)phase {
    if (phase == RowPhaseWork) [self.starts watch:rows];
    if (phase == RowPhaseListed) [self.opener rows:rows];
}

#pragma mark New Conversation

// New Conversation (with ⌃⌥N shown beside it) at the top of the pawn menu.
- (NSArray<MenuEntry *> *)menuEntries {
    NSMenuItem *start = [[NSMenuItem alloc] initWithTitle:@"New Conversation" action:@selector(openStart)
                                            keyEquivalent:@"n"];
    start.keyEquivalentModifierMask = NSEventModifierFlagControl | NSEventModifierFlagOption;
    start.target = self;
    return @[[MenuEntry entryIn:MenuSectionTop order:10 item:start]];
}

// Whether ⌃⌥N works from any app, a switch in Settings on the panel's back.
- (NSArray<SettingEntry *> *)settingEntries {
    __weak typeof(self) weakSelf = self;
    SettingEntry *shortcut = [SettingEntry switchWithKey:@"newConversationShortcut"
        title:@"New Conversation with ⌃⌥N" glyph:@"keys"
        on:^BOOL { return SwitchedOn(kNewShortcut); }
        set:^(BOOL on) {
            SetSwitch(kNewShortcut, on);
            weakSelf.shortcut.on = on;
        }];
    shortcut.foot = @"⌃⌥N opens the new conversation card from any app.";
    shortcut.group = 20;
    shortcut.order = 10;
    return @[shortcut];
}

// New Conversation in the pawn menu, or ⌃⌥N from any app: the panel comes up (if it was hidden), turned back to its
// list if it was turned over, with the keyboard, and opens its box for a new conversation. You give the keyboard back
// as you start it or close the box.
- (void)openStart {
    if (!self.core.page.ready) return;
    [self.core.window bringUp];
    __weak typeof(self) weakSelf = self;
    [self.core.window turnOver:NO then:^{
        [weakSelf.core.window takeKeyboard:YES];
        [weakSelf.core.page call:@"openStart" with:@[NSNull.null, NSNull.null]];
    }];
}

// The card opened in a folder, for a press elsewhere whose way forward is a conversation there (contracts/Module.h's
// NewConversations): as New Conversation, but in that folder.
- (void)openStartIn:(NSString *)folder {
    if (!self.core.page.ready || !folder.isAbsolutePath) return;
    [self.core.window bringUp];
    __weak typeof(self) weakSelf = self;
    [self.core.window turnOver:NO then:^{
        [weakSelf.core.window takeKeyboard:YES];
        [weakSelf.core.page call:@"openStart" with:@[folder, NSNull.null]];
    }];
}

#pragma mark On the panel's back

// "Open new conversations here" on each terminal's page on the panel's back: where a start in a terminal opens, as
// New Conversation's menu picks it. One terminal at a time; with only one, it's that one.
- (NSArray<AppEntry *> *)appEntries {
    __weak typeof(self) weakSelf = self;
    NSMutableArray<AppEntry *> *entries = [NSMutableArray array];
    for (id<CommandHost> terminal in self.core.startTerminals) {
        NSString *appId = terminal.appId;
        AppSwitch *here = [AppSwitch switchWithKey:@"startHere" title:@"Open new conversations here"
                                              help:@"From the new conversation card"
                                                on:^BOOL { return [weakSelf.core.startTerminal.appId isEqual:appId]; }
                                               set:^(BOOL on) { if (on) [weakSelf startIn:appId]; }];
        here.group = @"startTerminal";
        here.enabled = ^BOOL { return weakSelf.core.startTerminals.count > 1; };
        [entries addObject:[AppEntry switches:@[here] forApp:appId]];
    }
    return entries;
}

// The terminal starts open in from now on; the page is told its name, for the card.
- (void)startIn:(NSString *)appId {
    [self.core pickStartTerminal:appId];
    [self tellOptions];
}

@end
