// ClaudeDesktop: Claude Desktop, the app that keeps sessions as conversations of its own: its part of the rows, opening
// a conversation, and through its pieces, sending in one (DesktopMessageBox), starting one (DesktopNewConversation) and
// answering "Switch model?" (DesktopSwitchModel); and Claude's page on the panel's back, where you say whether its
// sessions are tracked. Its log and its conversation files are read by DesktopLog and DesktopConversations, and what it
// relies on about Claude Desktop is in ClaudeDesktopFacts.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "ClaudeDesktop.h"
#import "ClaudeDesktopFacts.h"
#import "DesktopConversations.h"
#import "DesktopLog.h"
#import "DesktopMessageBox.h"
#import "DesktopNewConversation.h"
#import "DesktopSwitchModel.h"
#import "Row.h"
#import "Core.h"
#import "PanelWindow.h"
#import "Accessibility.h"
#import "Files.h"
#import "Links.h"
#import "Log.h"
#import "Menus.h"

// Conversations with no running process are listed if active this recently.
static const NSTimeInterval kRecentConversationWindow = 3 * 24 * 3600;
// Whether its sessions are tracked, as its switch on Claude's page on the panel's back sets it; and how often it's
// looked for on this Mac, as you may install it, or take it off, while Whozmove runs.
static NSString *const kTrackDesktop = @"trackClaudeDesktop";
static const NSTimeInterval kLookEvery = 10;

@interface ClaudeDesktop ()
@property (weak) Core *core;
// Whether it's on this Mac, and its sessions tracked: as if it were, and they were, until the app looks (a print run
// never does), so what a print run lists doesn't depend on the Mac it runs on.
@property (atomic) BOOL installed;
@property (atomic) BOOL tracked;
@property NSTimeInterval lookedAt;
// Its conversation files, read on the sessions' queue as the rows are; its log, which both sides read; and its pieces.
@property (strong) DesktopConversations *conversations;
@property (strong) DesktopConversations *kept;  // a reader of its own for keptConversations, on its asker's queue
@property (strong) DesktopLog *log;
@property (strong) DesktopMessageBox *messageBox;
@property (strong) DesktopNewConversation *starts;
@property (copy) NSString *lastFocusTrace;  // what the log last said about the open conversation; on the queue only
@end

// `Whozmove --print-desktop-logs`: how panel.log says what's written in a conversation's message box
// (DesktopWordsLogged), for a slash command and for a message, each holding a made-up token: a slash command keeps its
// first word, anything else is "words"; and what Claude's window shows round it (DesktopScreenLogged), where only
// Claude's own labels are named. The token comes back in none of them. It's made as it starts and never printed.
// modules/claude-desktop/tests/test.sh compares it with a recorded copy.
static int PrintDesktopLogs(void) {
    NSString *token = [@"wz-made-up-" stringByAppendingString:NSUUID.UUID.UUIDString];
    NSArray<NSArray<NSString *> *> *cases = @[
        @[@"A /compact whose focus holds it", [@"/compact keep what we said about " stringByAppendingString:token]],
        @[@"A model pick", @"/model claude-opus-5-5"],
        @[@"A message holding it", [NSString stringWithFormat:@"please use %@ for the test", token]],
        @[@"A message that starts with it", [token stringByAppendingString:@" is the one"]],
        @[@"A message on two lines", [NSString stringWithFormat:@"first\n/compact %@", token]],
        @[@"A message that starts with it after a slash", [NSString stringWithFormat:@"/%@ is the one", token]],
        @[@"A message that starts with a path holding it", [NSString stringWithFormat:@"/projects/shop/%@.txt has it",
                                                                                     token]],
    ];
    for (NSArray<NSString *> *each in cases) {
        NSString *logged = DesktopWordsLogged(each[1]);
        printf("%s, as the log says it: %s\n", each[0].UTF8String,
               [logged containsString:token] ? "the token's in it" : logged.UTF8String);
    }
    NSString *screen = DesktopScreenLogged(@[
        @{@"role": @"AXTextArea", @"name": kClaudeDesktopPromptLabel},
        @{@"role": @"AXStaticText", @"name": [@"please use " stringByAppendingString:token]},
        @{@"role": @"AXButton", @"name": token},
        @{@"role": @"AXButton", @"name": token},
        @{@"role": @"AXButton", @"name": ClaudeDesktopSendLabels().firstObject},
        @{@"role": @"AXButton", @"name": kClaudeDesktopNoFolderLabel},
    ]);
    printf("What Claude's window shows round the message box, the conversation's words holding it, as the log says it: "
           "%s\n", [screen containsString:token] ? "the token's in it" : screen.UTF8String);
    return 0;
}

// `Whozmove --print-desktop-started-by`: for made-up conversation files, the conversation each says it was started from
// (ClaudeDesktopStartedFrom) and the row it goes under (DesktopStartedBy), among made-up conversations Claude Desktop
// keeps: one with a Claude Code session, one with none yet, and one started from the first. Only what the file proves
// counts: nothing that names itself, a conversation Claude Desktop doesn't keep, or anything that isn't one's own id.
// modules/claude-desktop/tests/test.sh compares it with a recorded copy.
static int PrintDesktopStartedBy(void) {
    NSDictionary *kept = @{
        @"local_main": @{@"sessionId": @"local_main", @"cliSessionId": @"s-main"},
        @"local_new": @{@"sessionId": @"local_new"},
        @"local_helper": @{@"sessionId": @"local_helper", @"cliSessionId": @"s-helper", @"startedFrom": @"local_main"},
    };
    NSDictionary *fromMain = @{@"sessionId": @"local_main", @"title": @"Plan the release", @"taskId": @"task-1"};
    NSArray<NSArray *> *cases = @[
        @[@"started from a conversation with a session", @{@"sessionId": @"local_x", @"cliSessionId": @"s-x",
            @"spawnedFrom": fromMain, @"startChain": @{@"firstSessionId": @"local_main", @"depth": @1}}],
        @[@"started from one with no session yet", @{@"sessionId": @"local_x",
            @"spawnedFrom": @{@"sessionId": @"local_new"}}],
        @[@"started from a helper: the one it came from, not the chain's first", @{@"sessionId": @"local_x",
            @"spawnedFrom": @{@"sessionId": @"local_helper"},
            @"startChain": @{@"firstSessionId": @"local_main", @"depth": @2}}],
        @[@"only its chain names it", @{@"sessionId": @"local_x",
            @"startChain": @{@"firstSessionId": @"local_main", @"depth": @1}}],
        @[@"started by nothing", @{@"sessionId": @"local_x", @"cliSessionId": @"s-x"}],
        @[@"names itself", @{@"sessionId": @"local_x", @"spawnedFrom": @{@"sessionId": @"local_x"}}],
        @[@"its own session is the starter's", @{@"sessionId": @"local_x", @"cliSessionId": @"s-main",
            @"spawnedFrom": fromMain}],
        @[@"names one Claude Desktop doesn't keep", @{@"sessionId": @"local_x",
            @"spawnedFrom": @{@"sessionId": @"local_gone"}}],
        @[@"names a session's id, not a conversation's", @{@"sessionId": @"local_x",
            @"spawnedFrom": @{@"sessionId": @"s-main"}}],
        @[@"its spawnedFrom isn't a record", @{@"sessionId": @"local_x", @"spawnedFrom": @"local_main"}],
        @[@"its id isn't text", @{@"sessionId": @"local_x", @"spawnedFrom": @{@"sessionId": @7}}],
    ];
    for (NSArray *each in cases) {
        NSString *from = ClaudeDesktopStartedFrom(each[1]);
        NSMutableDictionary *fields = [each[1] mutableCopy];
        fields[@"startedFrom"] = from;
        NSString *by = DesktopStartedBy(fields, kept);
        printf("%s: from %s, under %s\n", [each[0] UTF8String], from ? from.UTF8String : "none",
               by ? by.UTF8String : "none");
    }
    return 0;
}

@implementation ClaudeDesktop

+ (NSString *)moduleName {
    return @"claude-desktop";
}

+ (NSDictionary<NSString *, PrintMode> *)printModes {
    return @{@"--print-desktop-logs": ^(Core *core, NSArray *a) { return PrintDesktopLogs(); },
             @"--print-desktop-started-by": ^(Core *core, NSArray *a) { return PrintDesktopStartedBy(); }};
}

- (instancetype)initWithCore:(Core *)core {
    if (!(self = [super init])) return nil;
    self.core = core;
    self.conversations = [DesktopConversations new];
    self.kept = [DesktopConversations new];
    self.log = [DesktopLog new];
    self.messageBox = [[DesktopMessageBox alloc] initWithLog:self.log];
    self.starts = [[DesktopNewConversation alloc] initWithCore:core log:self.log messageBox:self.messageBox];
    self.installed = self.tracked = YES;
    [NSUserDefaults.standardUserDefaults registerDefaults:@{kTrackDesktop: @YES}];
    return self;
}

- (void)launch {
    [self lookAgain];
}

- (void)tick {
    if (NSDate.timeIntervalSinceReferenceDate - self.lookedAt >= kLookEvery) [self lookAgain];
}

- (void)track {
    SetSwitch(kTrackDesktop, YES);
    [self lookAgain];
}

- (NSURL *)downloadPage {
    return [NSURL URLWithString:kClaudeDesktopDownloadPage];
}

// Its sessions are tracked while it's on this Mac and its switch is on; the log says when that changes.
- (void)lookAgain {
    self.lookedAt = NSDate.timeIntervalSinceReferenceDate;
    self.installed = [self.core hasApp:self];
    BOOL tracked = self.installed && SwitchedOn(kTrackDesktop);
    if (tracked == self.tracked) return;
    self.tracked = tracked;
    PanelLog(@"Claude Desktop's sessions: %@", tracked ? @"tracked"
             : self.installed ? @"not tracked, as its switch is off" : @"not tracked, as it isn't on this Mac");
}

- (NSString *)appId {
    return kClaudeDesktopAppId;
}

- (NSString *)name {
    return @"Claude";
}

- (NSString *)fullName {
    return @"Claude Desktop";
}

- (BOOL)holds:(Row *)row {
    return [row.entrypoint isEqualToString:kClaudeDesktopEntrypoint];
}

#pragma mark The rows

// Claude Desktop's own file for each conversation, while its sessions are tracked: one changes as a conversation does,
// or as you pick it there.
- (NSArray<NSString *> *)foldersReadFrom {
    return self.tracked ? @[[Home() stringByAppendingPathComponent:kClaudeDesktopConversations]] : @[];
}

// What Claude Desktop's own record of a conversation adds to its row: when it last did something and was last looked at
// (the registry's statusUpdatedAt moves whenever a process merely starts), the record itself, for its model, effort
// and mode, and the session it was started from where Claude Code's own records prove none (DesktopStartedBy). Running
// sessions are read here, as rows, on the sessions' queue.
- (NSArray<Row *> *)readRows:(NSArray<Row *> *)running {
    NSArray<NSDictionary *> *conversations = [self.conversations all];
    NSMutableDictionary<NSString *, NSDictionary *> *conversationById = [NSMutableDictionary dictionary];
    for (NSDictionary *c in conversations) if (c[@"sessionId"]) conversationById[c[@"sessionId"]] = c;
    NSMutableSet *runningIds = [NSMutableSet set];
    for (Row *row in running) {
        if (row.sessionId) [runningIds addObject:row.sessionId];
        NSDictionary *c = row.hostSessionId ? conversationById[row.hostSessionId] : nil;
        if (c) {
            [runningIds addObject:row.hostSessionId];
            [self take:c into:row];
            if (!row.startedBy) row.startedBy = DesktopStartedBy(c, conversationById);
        }
    }

    // The conversation open in Claude Desktop right now. Claude stamps lastFocusedAt on a conversation when it's
    // switched to, but saves the file a couple of seconds later, while its log has the switch at once. Whichever
    // is newer wins (the log's clock only has whole seconds).
    NSString *openId = nil;
    double latestFocus = 0;
    for (NSDictionary *c in conversations)
        if ([c[@"lastFocusedAt"] doubleValue] > latestFocus) {
            latestFocus = [c[@"lastFocusedAt"] doubleValue];
            openId = c[@"sessionId"];
        }
    [self.log catchUp];
    if (self.log.loggedFocusAt > 0 && self.log.loggedFocusAt >= latestFocus - 1000)
        openId = self.log.loggedFocusId;  // nil: nothing open
    BOOL claudeRunning =
        [NSRunningApplication runningApplicationsWithBundleIdentifier:kClaudeDesktopAppId].count > 0;
    if (!claudeRunning) openId = nil;

    NSArray<Row *> *stopped = [self stoppedConversations:conversations running:runningIds open:openId
                                                    byId:conversationById];

    BOOL marked = NO;
    for (Row *row in [running arrayByAddingObjectsFromArray:stopped])
        if (openId && [row.hostSessionId isEqual:openId]) { row.focused = YES; marked = YES; }
    NSString *trace = [NSString stringWithFormat:@"%@ %@", openId ?: @"none", marked ? @"marked" : @"no row"];
    if (![trace isEqualToString:self.lastFocusTrace]) {
        PanelLog(@"open in Claude: %@ (log %@, files %@)", trace, self.log.loggedFocusId ?: @"-",
                 @(latestFocus));
        self.lastFocusTrace = trace;
    }
    return stopped;
}

// Recent conversations with no running process, as rows with status "closed" (none are running once Claude Desktop
// quits). The one open in Claude is listed however old it is, because it has no process for a moment after it's
// switched to. Each keeps the session it was started from (DesktopStartedBy, `byId` being every conversation by its own
// id), so an ended one stays under it.
- (NSArray<Row *> *)stoppedConversations:(NSArray<NSDictionary *> *)conversations running:(NSSet *)running
                                    open:(NSString *)openId byId:(NSDictionary<NSString *, NSDictionary *> *)byId {
    NSMutableArray *out = [NSMutableArray array];
    double cutoff = (NSDate.date.timeIntervalSince1970 - kRecentConversationWindow) * 1000;
    for (NSDictionary *c in conversations) {
        if (![c[@"sessionId"] isKindOfClass:NSString.class]) continue;
        // `running` holds the running sessions' ids and their Claude Desktop ids. A conversation that's running,
        // in Claude or resumed in a terminal (the same session id), is listed once, as that session.
        if ([c[@"isArchived"] boolValue] || [running containsObject:c[@"sessionId"]]
            || [running containsObject:c[@"cliSessionId"] ?: @""])
            continue;
        if ([c[@"lastActivityAt"] doubleValue] < cutoff && ![c[@"sessionId"] isEqual:openId]) continue;
        NSString *cwd = c[@"cwd"];
        if (![cwd isKindOfClass:NSString.class] || ![NSFileManager.defaultManager fileExistsAtPath:cwd])
            cwd = c[@"originCwd"];  // e.g. a removed worktree
        if (![cwd isKindOfClass:NSString.class]) continue;
        Row *row = [Row new];
        row.sessionId = [c[@"cliSessionId"] isKindOfClass:NSString.class] ? c[@"cliSessionId"] : c[@"sessionId"];
        row.hostSessionId = c[@"sessionId"];
        row.name = [c[@"title"] isKindOfClass:NSString.class] ? c[@"title"] : @"Untitled";
        row.cwd = cwd;
        row.entrypoint = kClaudeDesktopEntrypoint;
        row.status = @"closed";
        // A new conversation has no activity yet.
        row.statusUpdatedAt = [c[@"lastActivityAt"] isKindOfClass:NSNumber.class] ? c[@"lastActivityAt"] : @0;
        row.activityAt = row.statusUpdatedAt;
        [self take:c into:row];
        row.startedBy = DesktopStartedBy(c, byId);
        [out addObject:row];
    }
    return out;
}

- (void)take:(NSDictionary *)c into:(Row *)row {
    if ([c[@"lastActivityAt"] isKindOfClass:NSNumber.class]) row.activityAt = c[@"lastActivityAt"];
    if ([c[@"lastFocusedAt"] isKindOfClass:NSNumber.class]) row.lastFocusedAt = c[@"lastFocusedAt"];
    // Its model, effort and permission mode, for the details line, and when Claude last saved them.
    NSMutableDictionary *details = [NSMutableDictionary dictionary];
    for (NSArray<NSString *> *key in @[@[@"model", @"model"], @[@"effort", @"effort"], @[@"permissionMode", @"mode"],
                                       @[@"savedAt", @"at"]])
        if (c[key[0]]) details[key[1]] = c[key[0]];
    row.hostDetails = details;
}

- (NSDictionary<NSString *, NSString *> *)keptConversations {
    NSMutableDictionary<NSString *, NSString *> *kept = [NSMutableDictionary dictionary];
    @synchronized (self.kept) {
        for (NSDictionary *c in [self.kept all]) {
            NSString *own = AsText(c[@"sessionId"]), *agents = AsText(c[@"cliSessionId"]) ?: own;
            if (own && agents) kept[agents] = own;
        }
    }
    return kept;
}

- (BOOL)isOwnId:(NSString *)sessionId {
    return [sessionId hasPrefix:kClaudeDesktopConversationPrefix];
}

- (NSString *)startedWithoutFolder:(NSString *)folder asked:(NSString *)asked {
    NSString *scratch = RealPath([Home() stringByAppendingPathComponent:kClaudeDesktopScratchFolders]);
    return [folder hasPrefix:[scratch stringByAppendingString:@"/"]]
        ? [NSString stringWithFormat:@"Claude started it with \"%@\", not in %@", kClaudeDesktopNoFolderLabel, asked] : nil;
}

#pragma mark Conversations

- (BOOL)open:(Row *)row {
    // Claude Desktop's handler only accepts its own sidebar id (local_…), not the CLI session id.
    NSString *hostId = row.hostSessionId;
    NSURLComponents *url = [NSURLComponents componentsWithString:kClaudeDesktopOpenLink];
    url.queryItems = @[[NSURLQueryItem queryItemWithName:@"session"
                                                   value:[hostId hasPrefix:kClaudeDesktopConversationPrefix]
                                                             ? hostId : @"last"]];
    // When a text box in the panel had the keyboard, it goes to Claude.
    if ([self.core.window releaseKeyboard]) ActivateClaudeDesktop();
    BOOL opened = OpenInOtherApp(url.URL);
    PanelLog(@"open desktop session %@ -> %@", hostId, opened ? @"sent" : @"failed");
    if (opened && [hostId hasPrefix:kClaudeDesktopConversationPrefix]) [self.messageBox focusBoxFor:hostId tries:0];
    return opened;
}

- (void)show:(Row *)row {
    [self.log catchUp];
    if (!ClaudeDesktopPid() || ![self.log.loggedFocusId isEqual:row.hostSessionId]) [self open:row];
    // Claude shows its page to the Accessibility API only while it's the active app, and the panel's menu has just
    // taken that away, so Claude comes forward, as it does when the row is clicked.
    else ActivateClaudeDesktop();
}

#pragma mark A new conversation

- (void)startConversationIn:(NSString *)folder words:(NSString *)words trusted:(BOOL)trusted
                       done:(void (^)(NSString *why))done {
    [self.starts startIn:folder words:words trusted:trusted done:done];
}

- (NSArray<NSDictionary *> *)startedConversations {
    [self.log catchUp];
    return self.log.loggedStarts ?: @[];
}

- (NSURL *)newConversationLink:(NSString *)words {
    return NewConversationLink(words);
}

- (NSUInteger)linkWordsMax {
    return kClaudeDesktopLinkWordsMax;
}

#pragma mark Sending a command

- (BOOL)mayControl {
    return MayUseAccessibility();
}

- (void)send:(NSString *)command toConversation:(NSString *)hostId done:(void (^)(NSString *why))done {
    [self.messageBox send:command toConversation:hostId done:done];
}

#pragma mark "Switch model?"

- (BOOL)mayAskToSwitch:(Row *)row {
    return ClaudeMayAskToSwitch(row);
}

- (void)stopAskingToSwitch {
    StopClaudeAskingToSwitch();
}

- (BOOL)showsSwitchBox {
    return ClaudeShowsSwitchBox();
}

- (BOOL)answerSwitchBox:(BOOL)switchModel dontAskAgain:(BOOL)dontAskAgain {
    return AnswerClaudeSwitchBox(switchModel, dontAskAgain);
}

#pragma mark On the panel's back

// Claude on the panel's back, listed on every Mac, as the page for Claude as a whole: Claude Code's settings go on it
// too (the install module's card for Whozmove's plugin). With Claude Desktop on this Mac, its switch says whether its
// sessions are tracked, and while they are, macOS's Accessibility shows, which its message box needs; without it, a
// card offers to get it.
- (NSArray<AppEntry *> *)appEntries {
    __weak typeof(self) weakSelf = self;
    AppEntry *claude = [AppEntry appWithId:self.appId name:self.name
                                      does:@"Claude Code runs your sessions, in a terminal or in Claude Desktop. "
                                           @"Whozmove's plugin in it says what each one is doing and last said, and "
                                           @"brings its requests to the panel."
                                     order:10];
    claude.present = ^BOOL { return YES; };
    AppSwitch *track = [AppSwitch switchWithKey:@"track" title:@"Track Claude Desktop app sessions"
                                           help:@"Lists its conversations and opens them, puts your words in its "
                                                @"message box, and starts new ones in it"
                                             on:^BOOL { return SwitchedOn(kTrackDesktop); }
                                            set:^(BOOL on) {
                                                SetSwitch(kTrackDesktop, on);
                                                [weakSelf lookAgain];
                                            }];
    track.shown = ^BOOL { return weakSelf.installed; };
    claude.switches = @[track];
    AppStatus *get = [AppStatus statusWithKey:@"desktop" title:@"Claude Desktop"
                                          now:^NSDictionary * {
                                              return weakSelf.installed ? nil
                                                  : @{@"said": @"Not installed",
                                                      @"note": @"Install it if you'd like Whozmove to track its sessions "
                                                               @"too.",
                                                      @"button": @"Get Claude Desktop"};
                                          }
                                        press:^{ OpenLink(kClaudeDesktopDownloadPage); }];
    claude.statuses = @[get];
    if (self.tracked) {
        claude.permission = AppPermissionAccessibility;
        claude.permissionFor = @"Puts your words in its message box, and presses its buttons";
    }
    return @[claude];
}

@end
