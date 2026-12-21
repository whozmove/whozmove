// TerminalApp: macOS's Terminal, a terminal the panel types into: finding a session's tab by its terminal device,
// bringing it forward, typing into it, which tab it shows, and running a command in a new window.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Carbon/Carbon.h>
#import <Cocoa/Cocoa.h>
#import "Module.h"
#import "Host.h"
#import "Core.h"
#import "Focus.h"
#import "Page.h"
#import "Rows.h"
#import "Row.h"
#import "Files.h"
#import "Text.h"
#import "Links.h"
#import "Log.h"
#import "Processes.h"
#import "AppleEvents.h"
#import "AppleScript.h"
#import "Accessibility.h"
#import "TerminalFacts.h"
#import "TerminalTyping.h"

static NSString *const kAccessibilitySettings = @"x-apple.systempreferences:com.apple.preference.security?"
                                                 "Privacy_Accessibility";
static NSString *const kAutomationSettings = @"x-apple.systempreferences:com.apple.preference.security?"
                                              "Privacy_Automation";

// Terminal's process while it's running, else 0.
static pid_t TerminalProcess(void) {
    return [NSRunningApplication runningApplicationsWithBundleIdentifier:kTerminalAppId].firstObject.processIdentifier;
}

// The running Terminals' processes, by pid.
static NSSet<NSNumber *> *TerminalProcesses(void) {
    return [NSSet setWithArray:[[NSRunningApplication runningApplicationsWithBundleIdentifier:kTerminalAppId]
                                   valueForKey:@"processIdentifier"]];
}

// The terminal device of the Terminal tab a process runs in: the one Terminal gave the tab, which the first process it
// started there holds (`login`), so a `claude` on a terminal of its own inside the tab (under `script`, say) is found
// by the tab's. NODEV while the process isn't in its own terminal's foreground, as a `claude` suspended in its shell
// has no tab, which is asked each time, as Ctrl+Z and `fg` change it; and when it isn't in a Terminal tab. The walk up
// to that first process is kept for the process (KeptFirstProcessUnder). `apps` are the running Terminals' processes.
static dev_t SessionDevice(pid_t pid, NSSet<NSNumber *> *apps, BOOL *walked) {
    if (walked) *walked = NO;
    if (ProcessTerminal(pid, YES) == NODEV) return NODEV;
    dev_t device;
    pid_t first = KeptFirstProcessUnder(kTerminalAppId, pid, ^BOOL(pid_t parent) {
        return [apps containsObject:@(parent)];
    }, &device, walked);
    return first > 0 ? device : NODEV;
}

// Whether Terminal is the app you're in, asked of Accessibility at that moment, as NSWorkspace's answer changes only
// between the main thread's turns, and a text's pieces go in within one. Yes when it doesn't say, so keys stop.
static BOOL TerminalInFront(pid_t pid) {
    AXUIElementRef system = AXUIElementCreateSystemWide();
    AXUIElementSetMessagingTimeout(system, 1);
    CFTypeRef app = NULL;
    pid_t front = 0;
    if (AXUIElementCopyAttributeValue(system, kAXFocusedApplicationAttribute, &app) == kAXErrorSuccess && app) {
        AXUIElementGetPid(app, &front);
        CFRelease(app);
    }
    CFRelease(system);
    return front <= 0 || front == pid;
}

// Runs a script made for Terminal (TerminalTyping.h's), only while it's running, so it's never started by one: what
// it says, "" when it says nothing, or nil when it failed (Whozmove may not control Terminal, or it didn't answer).
static NSString *RunInTerminal(NSString *script) {
    if (!script || TerminalProcess() <= 0) return nil;
    return RunAppleScript(script);
}

// Posts a key to Terminal's process alone, pressed and let go, with only its own modifier and its own characters
// (TerminalStroke): from a source of its own, so a key you're holding doesn't change it. NO if it wasn't posted.
static BOOL PostKey(pid_t pid, CGKeyCode code, CGEventFlags flags, NSString *characters) {
    CGEventSourceRef source = CGEventSourceCreate(kCGEventSourceStatePrivate);
    UniChar units[20];
    NSUInteger count = MIN(characters.length, (NSUInteger)20);
    [characters getCharacters:units range:NSMakeRange(0, count)];
    BOOL posted = YES;
    for (int down = 1; down >= 0 && posted; down--) {
        CGEventRef event = CGEventCreateKeyboardEvent(source, code, down);
        if (!event) {
            posted = NO;
            break;
        }
        CGEventSetFlags(event, flags);
        CGEventKeyboardSetUnicodeString(event, count, units);
        posted = PostEventTo(pid, event);
        CFRelease(event);
    }
    if (source) CFRelease(source);
    return posted;
}

// What Terminal and Accessibility said of its keyboard, for the log when keys can't go in: roles, and whether the
// window with the keyboard is its front one by name, never the names themselves, which can hold a session's words.
static NSString *KeyboardSaid(TerminalKeyboard *k) {
    return [NSString stringWithFormat:@"front window %@, keyboard in %@ %@, focus on %@%@",
                                      k.frontIsSession ? @"the session's" : @"another's", k.keyRole ?: @"nothing",
                                      [k.keyTitle isEqualToString:k.frontName] ? @"named as the front one"
                                                                               : @"named otherwise",
                                      k.focusRole ?: @"nothing", k.focusInKeyWindow ? @" in it" : @" elsewhere"];
}

static void PrintTerminalTyping(NSString *tty, NSString *text);

@interface TerminalApp : NSObject <Module, TypingHost, CommandHost>
@property (weak) Core *core;
// Asking which tab Terminal shows (whichShows:done:), on a queue of its own; an answer on its way (main thread only).
@property (strong) dispatch_queue_t queue;
@property (assign) BOOL asking;
// Whether macOS lets Whozmove control Terminal, as last found; a question to you about it that's on its way, what
// a press asked for once it's answered, and the session pressed, whose row says if it's refused.
@property (assign) BOOL allowed;
@property (assign) BOOL askingToControl;
@property (copy) void (^onceAllowed)(void);
@property (copy) NSString *pressedFor;
// Each tab found (Terminal's id for its window): the session's terminal device, the session, and why keys can't go
// in now, as last found; and why no tab was found, when Terminal said.
@property (strong) NSMutableDictionary<NSString *, NSNumber *> *devices;
@property (strong) NSMutableDictionary<NSString *, NSString *> *sessions;
@property (strong) NSMutableDictionary<NSString *, NSString *> *refusals;
@property (copy) NSString *missedWhy;
// The last refusal made right before keys, for each tab, until keys go in there: looking for the tab again, as each
// menu and the way past do, finds only what's known before a press, and the way past is for the refusal you saw.
@property (strong) NSMutableDictionary<NSString *, NSString *> *refusedAtKeys;
// The sessions whose prompt may hold part of a text that stopped as you came to Terminal, which no look for the tab
// clears (TerminalLeftOvers).
@property (strong) TerminalLeftOvers *leftOvers;
@end

@implementation TerminalApp

+ (NSString *)moduleName {
    return @"terminal-app";
}

- (instancetype)initWithCore:(Core *)core {
    if (!(self = [super init])) return nil;
    self.core = core;
    self.queue = dispatch_queue_create("whozmove.terminal", DISPATCH_QUEUE_SERIAL);
    self.devices = [NSMutableDictionary dictionary];
    self.sessions = [NSMutableDictionary dictionary];
    self.refusals = [NSMutableDictionary dictionary];
    self.refusedAtKeys = [NSMutableDictionary dictionary];
    self.leftOvers = [TerminalLeftOvers new];
    return self;
}

- (NSString *)appId {
    return kTerminalAppId;
}

- (NSString *)name {
    return kTerminalName;
}

// Files of commands left from windows that never ran them go as the app opens, once they're a minute old: one for a
// window still opening as the panel restarts is still wanted.
- (void)launch {
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        NSFileManager *manager = NSFileManager.defaultManager;
        NSString *files = AppDir(@"terminal");
        for (NSString *name in [manager contentsOfDirectoryAtPath:files error:nil]) {
            NSString *path = [files stringByAppendingPathComponent:name];
            NSDate *made = [manager attributesOfItemAtPath:path error:nil].fileModificationDate;
            if (made && -made.timeIntervalSinceNow > 60) [manager removeItemAtPath:path error:nil];
        }
    });
    // A press waiting on macOS's question is let go once you've gone to another app, so Terminal doesn't come over it
    // when you answer later.
    __weak typeof(self) weakSelf = self;
    [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceDidActivateApplicationNotification
                                                                object:nil queue:NSOperationQueue.mainQueue
                                                            usingBlock:^(NSNotification *note) {
        NSRunningApplication *app = note.userInfo[NSWorkspaceApplicationKey];
        if (app.activationPolicy == NSApplicationActivationPolicyRegular
            && ![app.bundleIdentifier isEqualToString:kTerminalAppId])
            weakSelf.onceAllowed = nil;
    }];
}

#pragma mark Finding a session's tab

// The window holding the tab on a terminal device, asked quietly (Apple events of Whozmove's own, which never ask you
// anything and wait 2 seconds at most): every window's id, its selected tab's device, whether it's in the Dock, and the
// ids again, so a window opened or closed meanwhile can't shift one list against another (TerminalWindowHolding).
// *answered says whether Terminal answered at all.
- (NSString *)windowOn:(dev_t)device pid:(pid_t)pid inDock:(BOOL *)inDock answered:(BOOL *)answered {
    NSAppleEventDescriptor *windows = AppleEventEvery(kTerminalWindowClass, nil);
    NSArray<NSString *> *ids = AskEvery(pid, kTerminalWindowClass, kTerminalWindowId, nil, 2);
    // A Terminal that doesn't answer the first isn't asked the rest, each of which would wait as long.
    *inDock = NO;
    *answered = NO;
    if (!ids) return nil;
    NSArray<NSString *> *ttys =
        AskList(pid, AppleEventProperty(kTerminalTabTty, AppleEventProperty(kTerminalSelectedTab, windows)), 2);
    NSArray<NSString *> *docked = AskEvery(pid, kTerminalWindowClass, kTerminalWindowMiniaturized, nil, 2);
    NSArray<NSString *> *again = AskEvery(pid, kTerminalWindowClass, kTerminalWindowId, nil, 2);
    *answered = ids != nil && ttys != nil;
    NSString *window = TerminalWindowHolding(ids, ttys, again, ^BOOL(NSString *tty) {
        return TerminalAt(tty) == device;
    });
    NSUInteger at = window ? [ids indexOfObject:window] : NSNotFound;
    *inDock = at != NSNotFound && docked.count == ids.count && [docked[at] isEqualToString:@"true"];
    return window;
}

// How Terminal's keyboard stands for the tab in `window` (TerminalKeyboard): its front window, by its scripting, and the
// window and element with its keyboard, by Accessibility, each waiting a second or two at most, and none once Terminal
// hasn't answered.
- (TerminalKeyboard *)keyboardOf:(pid_t)pid window:(NSString *)window device:(dev_t)device {
    TerminalKeyboard *keyboard = [TerminalKeyboard new];
    keyboard.accessibility = AXIsProcessTrusted();
    NSAppleEventDescriptor *front = AppleEventElement(kTerminalWindowClass, 1, nil);
    NSString *frontId = AskQuietly(pid, AppleEventProperty(kTerminalWindowId, front), 2).stringValue;
    if (!frontId) return keyboard;
    NSString *frontTty =
        AskQuietly(pid, AppleEventProperty(kTerminalTabTty, AppleEventProperty(kTerminalSelectedTab, front)), 2)
            .stringValue;
    keyboard.frontName = AskQuietly(pid, AppleEventProperty(kTerminalWindowName, front), 2).stringValue;
    keyboard.hidden = [NSRunningApplication runningApplicationWithProcessIdentifier:pid].hidden;
    keyboard.answered = frontId && frontTty && keyboard.frontName;
    keyboard.frontIsSession = [frontId isEqualToString:window] && TerminalAt(frontTty) == device;
    if (!keyboard.accessibility || !keyboard.answered) return keyboard;
    AXUIElementRef app = AXUIElementCreateApplication(pid);
    AXUIElementSetMessagingTimeout(app, 1);
    CFTypeRef keyWindow = NULL, focus = NULL, focusWindow = NULL;
    AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute, &keyWindow);
    AXUIElementCopyAttributeValue(app, kAXFocusedUIElementAttribute, &focus);
    if (focus) AXUIElementCopyAttributeValue(focus, kAXWindowAttribute, &focusWindow);
    if (keyWindow) {
        keyboard.keyRole = ElementText(keyWindow, kAXRoleAttribute);
        keyboard.keyTitle = ElementText(keyWindow, kAXTitleAttribute);
    }
    if (focus) keyboard.focusRole = ElementText(focus, kAXRoleAttribute);
    keyboard.focusInKeyWindow = keyWindow && focusWindow && CFEqual(keyWindow, focusWindow);
    // The window with Terminal's keyboard is told from its front one by its title, which says so only when no other
    // window of Terminal's has it: hidden, Terminal can keep its keyboard in a window that isn't its front one, and a
    // tab can set its own title. Windows Accessibility doesn't list count as sharing it.
    NSUInteger same = 0;
    CFTypeRef windows = NULL;
    if (AXUIElementCopyAttributeValue(app, kAXWindowsAttribute, &windows) == kAXErrorSuccess && windows) {
        for (id each in (__bridge NSArray *)windows)
            if ([ElementText((__bridge AXUIElementRef)each, kAXTitleAttribute) isEqualToString:keyboard.keyTitle])
                same++;
        CFRelease(windows);
    }
    keyboard.keyTitleShared = same != 1;
    if (keyWindow) CFRelease(keyWindow);
    if (focus) CFRelease(focus);
    if (focusWindow) CFRelease(focusWindow);
    CFRelease(app);
    return keyboard;
}

// The session's tab is held by Terminal's id for its window, found by the session's terminal device, which Terminal's
// scripting gives each tab, so it's certainly the session's: unique. What the panel can know before a press is set
// as why keys can't go in now (whyNotTypeIn:), with the tab assumed brought to the front, as the keys bring it: no
// Accessibility, its window in the Dock, or something else in Terminal holding its keyboard. Until macOS has let
// Whozmove control Terminal, no tab is found, and the menu says so: only a press on its row asks you (open:), as a
// menu, and Compact at Breaks looking for a tab with nobody's press, would bring macOS's question up over the app
// you're in.
- (NSString *)tabFor:(Row *)row unique:(BOOL *)unique {
    *unique = YES;
    self.missedWhy = nil;
    pid_t pid = TerminalProcess();
    dev_t device = pid > 0 ? SessionDevice(row.pid, TerminalProcesses(), NULL) : NODEV;
    if (device == NODEV) {
        PanelLog(@"terminal session pid %d -> no Terminal tab on its terminal", row.pid);
        return nil;
    }
    if (!self.allowed) {
        // Whether you've answered already is asked without asking you, which macOS answers at once. Any other answer
        // (Terminal quitting meanwhile) is only a try that didn't reach it.
        OSStatus status = AutomationPermission(pid, NO);
        if (status == noErr) {
            self.allowed = YES;
        } else {
            self.missedWhy = status == errAEEventNotPermitted ? kTerminalNotAllowed
                : status != errAEEventWouldRequireUserConsent ? @"Terminal didn't answer: try again"
                : self.askingToControl
                ? @"macOS is asking whether Whozmove may control Terminal: allow it, then try again"
                : @"macOS will ask whether Whozmove may control Terminal when you press its row";
            return nil;
        }
    }
    BOOL inDock = NO, answered = NO;
    NSString *tab = [self windowOn:device pid:pid inDock:&inDock answered:&answered];
    if (!tab) {
        // No answer may be Whozmove's leave to control Terminal gone: the next look asks macOS again, which says so.
        if (!answered) {
            self.missedWhy = @"Terminal didn't answer: try again";
            self.allowed = NO;
        }
        PanelLog(@"terminal session pid %d -> no Terminal tab on its terminal (%@)", row.pid,
                 answered ? @"none" : @"no answer");
        return nil;
    }
    self.devices[tab] = @(device);
    self.sessions[tab] = row.sessionId ?: @"";
    TerminalKeyboard *keyboard = [self keyboardOf:pid window:tab device:device];
    keyboard.inDock = inDock;
    // Part of a text may still be in its prompt, which a key now would be sent with: refused until you've been there.
    NSString *why = [self leftIn:row] ? kTerminalCameForward : TerminalWhyNotKeys(keyboard);
    self.refusals[tab] = why;
    if (why) PanelLog(@"Terminal window %@ -> no keys now: %@ (%@)", tab, why, KeyboardSaid(keyboard));
    return tab;
}

- (BOOL)leftIn:(Row *)row {
    return [self.leftOvers leftIn:row.sessionId promptSentAt:row.lastPromptAt.doubleValue];
}

- (NSString *)whyNotTypeIn:(NSString *)tab {
    return tab ? self.refusals[tab] : self.missedWhy;
}

// The way past a reason keys can't go in (TerminalWayPast): Accessibility's settings, where you allow Whozmove; or the
// session's tab, brought forward, where you can close what holds Terminal's keyboard, clear what went in, or give it a
// title of its own, or which comes out of the Dock.
- (NSString *)wayPastIn:(NSString *)tab {
    return TerminalWayPast(self.refusals[tab] ?: self.refusedAtKeys[tab]);
}

- (void)takeWayPastIn:(NSString *)tab done:(void (^)(NSString *note, BOOL worked))done {
    NSString *why = self.refusals[tab] ?: self.refusedAtKeys[tab];
    if ([why isEqualToString:kTerminalNeedsAccessibility]) {
        OpenLink(kAccessibilitySettings);
        return done(TerminalWayPastNote(why), YES);
    }
    Row *row = self.core.rows.byId[self.sessions[tab] ?: @""];
    if (!row) return done(@"Couldn't find this session's Terminal tab", NO);
    [self.core.focus open:@{@"sessionId": row.sessionId, @"pid": @(row.pid)}];
    done(TerminalWayPastNote(why), YES);
}

#pragma mark Bringing a session forward

- (NSDictionary<NSString *, void (^)(NSDictionary *)> *)messages {
    return @{
        // Open Automation Settings, on a row's note once you've refused Whozmove leave to control Terminal: the pane
        // where you allow it, by your press.
        @"terminalAutomationSettings": ^(NSDictionary *msg) { OpenLink(kAutomationSettings); },
    };
}

// Until macOS has let Whozmove control Terminal, that's asked first, off the main thread, as its question waits for
// your answer: Terminal comes forward at once, and the session once you've allowed it. Its tab is on its terminal
// whatever you answer, so the press is Terminal's (YES), and nothing else is opened for it (a new tab, for a session in
// the background, which a second press while you're asked would open again each time); refused, its row says where to
// allow it. Terminal is in front before the question is, so the app macOS goes back to once you've answered is
// Terminal, not the one you pressed from, which would let the press go as if you'd gone there.
- (BOOL)open:(Row *)row {
    pid_t pid = TerminalProcess();
    dev_t device = pid > 0 ? SessionDevice(row.pid, TerminalProcesses(), NULL) : NODEV;
    if (device == NODEV) {
        PanelLog(@"open terminal session pid %d -> no Terminal tab on its terminal", row.pid);
        return NO;
    }
    if (!self.allowed && AutomationPermission(pid, NO) == noErr) self.allowed = YES;
    if (self.allowed) return [self show:row on:device];
    [[NSRunningApplication runningApplicationWithProcessIdentifier:pid]
        activateWithOptions:NSApplicationActivateAllWindows];
    __weak typeof(self) weakSelf = self;
    [self askToControl:pid for:row.sessionId then:^{ [weakSelf show:row on:device]; }];
    return YES;
}

// The session's window out of the Dock and in front, its tab selected, then Terminal forward (TerminalShowScript). It
// went through only if the script got to its end. A script that failed may have lost Whozmove's leave to control
// Terminal, so the next press asks macOS again.
- (BOOL)show:(Row *)row on:(dev_t)device {
    pid_t pid = TerminalProcess();
    BOOL inDock = NO, answered = NO;
    NSString *window = pid > 0 ? [self windowOn:device pid:pid inDock:&inDock answered:&answered] : nil;
    NSString *done = window ? RunInTerminal(TerminalShowScript(window)) : nil;
    if ((window && !done) || !answered) self.allowed = NO;
    if (![done isEqualToString:@"shown"]) {
        PanelLog(@"open terminal session pid %d -> no Terminal tab brought forward (%@)", row.pid,
                 !answered ? @"no answer" : window ? @"its window went" : @"none on its terminal");
        return NO;
    }
    PanelLog(@"open terminal session pid %d -> brought Terminal window %@ forward", row.pid, window);
    // Your press brought its tab to you, with whatever was left in its prompt to see.
    [self.leftOvers cleared:row.sessionId];
    return YES;
}

// Asks macOS whether Whozmove may control Terminal, asking you if it hasn't yet, for a press on `session`'s row: one
// question at a time, and a press meanwhile only changes what's opened once you've answered (nothing, if you've gone
// to another app). Once you've refused, macOS answers at once, without asking, and the row says so again.
- (void)askToControl:(pid_t)pid for:(NSString *)session then:(void (^)(void))then {
    self.onceAllowed = then;
    self.pressedFor = session;
    if (self.askingToControl) return;
    self.askingToControl = YES;
    dispatch_async(self.queue, ^{
        OSStatus status = AutomationPermission(pid, YES);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (status == noErr) self.allowed = YES;
            else PanelLog(@"Terminal: Whozmove isn't allowed to control it (%d)", (int)status);
            void (^next)(void) = self.onceAllowed;
            NSString *pressed = self.pressedFor, *note = TerminalPressNote(status), *way = TerminalPressWay(status);
            self.onceAllowed = nil;
            self.pressedFor = nil;
            self.askingToControl = NO;
            if (status == noErr && TerminalProcess() == pid && next) next();
            if (note && pressed.length && way)
                [self.core.page stepNote:pressed text:note way:way go:@"terminalAutomation"];
            else if (note && pressed.length)
                [self.core.page stepNote:pressed text:note];
        });
    });
}

#pragma mark Typing

// Whether Terminal's keyboard is in the session's tab right now, which every key waits on: its window is brought to the
// front of Terminal's own first if it isn't there, with Terminal left behind the app you're in, as keys go to
// Terminal's front window. A refusal is kept (whyNotTypeIn:) and refuses everything after it in that tab until the tab
// is looked for again (tabFor:), so no key of a command goes in after one is refused. A text can still stop part-way,
// between its pieces, with the pieces before in the prompt, which the reason says. Keys that started with Terminal
// behind the app you're in (`behind`) stop once you come to it, and what may be left in its prompt then keeps every key
// out of that session, a fresh look for its tab too, until you've been there (TerminalLeftOvers).
- (BOOL)keysMayGoInto:(NSString *)tab pid:(pid_t)pid behind:(BOOL)behind {
    if (self.refusals[tab]) return NO;
    // By the tab's session whether or not its row is listed now (between reads, or while its record is rewritten): a
    // missing row has no prompt known sent, so the keys are held back.
    NSString *session = self.sessions[tab];
    Row *row = self.core.rows.byId[session ?: @""];
    if ([self.leftOvers leftIn:session promptSentAt:row.lastPromptAt.doubleValue]) {
        self.refusals[tab] = self.refusedAtKeys[tab] = kTerminalCameForward;
        return NO;
    }
    NSNumber *device = self.devices[tab];
    if (pid <= 0 || !device) {
        self.refusals[tab] = self.refusedAtKeys[tab] = kTerminalNoAnswer;
        return NO;
    }
    dev_t on = (dev_t)device.intValue;
    TerminalKeyboard *keyboard = [self keyboardOf:pid window:tab device:on];
    if (keyboard.accessibility && keyboard.answered && !keyboard.frontIsSession) {
        NSString *raised = RunInTerminal(TerminalRaiseScript(tab));
        if ([raised isEqualToString:@"raised"]) keyboard = [self keyboardOf:pid window:tab device:on];
        else if ([raised isEqualToString:@"in dock"]) keyboard.inDock = YES;
        else if (!raised) keyboard.answered = NO;
    }
    keyboard.atKeys = YES;
    keyboard.startedBehind = behind;
    keyboard.inFront = behind && TerminalInFront(pid);
    NSString *why = TerminalWhyNotKeys(keyboard);
    if (why) {
        self.refusals[tab] = self.refusedAtKeys[tab] = why;
        if ([why isEqualToString:kTerminalCameForward])
            [self.leftOvers stoppedIn:self.sessions[tab] at:NSDate.date.timeIntervalSince1970 * 1000];
        PanelLog(@"Terminal window %@ -> no keys: %@ (%@)", tab, why, KeyboardSaid(keyboard));
        return NO;
    }
    [self.refusedAtKeys removeObjectForKey:tab];
    return YES;
}

// Text goes in as key events carrying their characters, at most 20 each (TerminalTextPieces), each only once Terminal's
// keyboard is found in the tab again, as you may have moved it meanwhile. The panel asks before each call whether keys
// going in by themselves still may (Send's stillAway:, Compact at Breaks' stillMay), and the pieces of one call are
// asked here: with Terminal behind the app you're in as they start, none goes in once you've come to it.
- (void)type:(NSString *)text inTab:(NSString *)tab {
    pid_t pid = TerminalProcess();
    BOOL behind = NSWorkspace.sharedWorkspace.frontmostApplication.processIdentifier != pid;
    for (NSString *piece in TerminalTextPieces(text)) {
        if (![self keysMayGoInto:tab pid:pid behind:behind]) return;
        if (!PostKey(pid, kVK_ANSI_A, 0, piece)) {
            self.refusals[tab] = kTerminalNotTaken;
            return;
        }
    }
}

// A key pressed several times (Shift+Tab, for a mode) is checked once, then all its presses go in, 0.05s apart, as part
// of a count would land in another mode.
- (void)press:(TerminalKey)key times:(NSInteger)times inTab:(NSString *)tab {
    pid_t pid = TerminalProcess();
    if (![self keysMayGoInto:tab pid:pid behind:NO]) return;
    TerminalStroke stroke = TerminalStrokeFor(key);
    NSString *character = [NSString stringWithCharacters:&stroke.character length:1];
    for (NSInteger i = 0; i < times; i++) {
        if (i) [NSThread sleepForTimeInterval:0.05];
        if (!PostKey(pid, stroke.code, stroke.flags, character)) {
            self.refusals[tab] = kTerminalNotTaken;
            return;
        }
    }
}

#pragma mark Which tab it shows

// The panel asks this on each read while Terminal is in front, so the answer is waited for on a queue of Terminal's
// own: the terminal device of its front window's selected tab, compared as numbers with each session's, found once for
// each and kept (SessionDevice). That's one Apple event a read, and none while Terminal is behind. No answer (no
// window, or Whozmove not allowed yet) leaves it untold.
- (void)whichShows:(NSArray<Row *> *)rows done:(void (^)(Row *row))done {
    pid_t pid = TerminalProcess();
    if (pid <= 0 || self.asking) return;
    NSSet<NSNumber *> *apps = TerminalProcesses();
    NSMutableArray<NSNumber *> *pids = [NSMutableArray array];
    for (Row *row in rows) [pids addObject:@(row.pid)];
    self.asking = YES;
    dispatch_async(self.queue, ^{
        NSMutableDictionary<NSNumber *, NSNumber *> *sessionOn = [NSMutableDictionary dictionary];
        for (NSUInteger i = 0; i < pids.count; i++) {
            dev_t device = SessionDevice(pids[i].intValue, apps, NULL);
            if (device != NODEV) sessionOn[@(device)] = @(i);
        }
        NSAppleEventDescriptor *front = AppleEventElement(kTerminalWindowClass, 1, nil);
        NSString *tty =
            AskQuietly(pid, AppleEventProperty(kTerminalTabTty, AppleEventProperty(kTerminalSelectedTab, front)), 1)
                .stringValue;
        NSNumber *at = tty.length ? sessionOn[@(TerminalAt(tty))] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            self.asking = NO;
            if (!tty.length) return;
            self.allowed = YES;
            done(at ? rows[at.unsignedIntegerValue] : nil);
        });
    });
}

#pragma mark New windows

// Terminal opens a file of commands (.command) as a new window running them, so no Apple Events are sent for it. The
// file is named for what it runs, which Terminal shows, made one line: a line break in a session's name would end the
// comment the name is in, and run the rest. Each file is in a folder of its own, in one only you may read, so two
// opened at once never write over each other; it takes itself away as it starts, and leaves your shell in the window
// once the command ends (TerminalCommandFile).
- (void)newTabIn:(NSString *)folder running:(NSString *)command named:(NSString *)name forward:(BOOL)forward
            done:(void (^)(NSString *why))done {
    NSString *dir = [AppDir(@"terminal") stringByAppendingPathComponent:NSUUID.UUID.UUIDString];
    [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES
                                             attributes:@{NSFilePosixPermissions: @0700} error:nil];
    // At most 60 characters, so its file name fits in the 255 bytes macOS allows, whatever it's written in.
    NSString *title = [[OneLine(name.length ? name : @"Whozmove", 60) stringByReplacingOccurrencesOfString:@"/"
                                                                                                withString:@"-"]
                       stringByReplacingOccurrencesOfString:@":" withString:@"-"];
    NSString *file = [dir stringByAppendingPathComponent:[title stringByAppendingPathExtension:@"command"]];
    NSString *script = TerminalCommandFile(title, dir, folder, command);
    void (^finish)(NSString *) = ^(NSString *why) {
        if (why) [NSFileManager.defaultManager removeItemAtPath:dir error:nil];
        done(why);
    };
    if (![script writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil])
        return finish(@"Couldn't write what Terminal would run");
    [NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions: @0700} ofItemAtPath:file error:nil];
    NSURL *url = [NSURL fileURLWithPath:file];
    if (forward) return finish(OpenInOtherApp(url) ? nil : @"Terminal didn't open it");
    NSWorkspaceOpenConfiguration *behind = [NSWorkspaceOpenConfiguration configuration];
    behind.activates = NO;
    NSURL *app = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:kTerminalAppId];
    if (!app) return finish(@"Terminal isn't on this Mac");
    OpenInOtherAppWith(@[url], app, behind, ^(NSRunningApplication *opened, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{ finish(opened ? nil : @"Terminal didn't open it"); });
    });
}

#pragma mark On the panel's back

// Terminal on the panel's back: what Whozmove does with it, macOS's Automation, which finding its tabs needs, and a card
// for Accessibility, which typing there needs too, as Terminal's scripting can't press a key without a Return after it.
- (NSArray<AppEntry *> *)appEntries {
    AppEntry *terminal = [AppEntry appWithId:kTerminalAppId name:self.name
                                        does:@"Lists the Claude Code sessions in its tabs and opens them, types the "
                                             @"panel's commands while a session waits at its prompt, and starts new "
                                             @"conversations in a new window. On a Mac without Ghostty or iTerm2, it "
                                             @"runs Sign in, and carries on a conversation that has ended, in a new "
                                             @"window too."
                                       order:40];
    terminal.permission = AppPermissionAutomation;
    terminal.permissionFor = @"Finds each session's tab, and types into it";
    AppStatus *keys = [AppStatus statusWithKey:@"accessibility" title:@"Accessibility"
                                           now:^NSDictionary * {
                                               BOOL allowed = AXIsProcessTrusted();
                                               NSMutableDictionary *now = [@{
                                                   @"said": allowed ? @"Allowed" : @"Not allowed",
                                                   @"note": @"Lets Whozmove type into a session's Terminal tab",
                                                   @"ok": @(allowed),
                                               } mutableCopy];
                                               if (!allowed) now[@"button"] = kTerminalOpenAccessibilitySettings;
                                               return now;
                                           }
                                         press:^{ OpenLink(kAccessibilitySettings); }];
    terminal.statuses = @[keys];
    return @[terminal];
}

#pragma mark Print runs

// `Whozmove --print-terminal-typing <tty> <text>`: how Terminal's answers would be read to find the window holding the
// tab on that terminal device; whether keys may go in, for how Terminal's keyboard can stand; each key and the text as
// they'd be posted; and the scripts that would bring a window forward. `Whozmove --print-terminal-walk <app pid> <first
// pid> <pid> <file>`: how a process's tab is found, with the app pid taken for Terminal's and the first pid for its
// tab's first process: walked, then kept, then the file made (so the first process can end), then, once it has ended
// (waited for, 10 seconds at most), walked again and found in none, which is kept. Nothing is sent to Terminal, and
// nothing is written but that file.
+ (NSDictionary<NSString *, PrintMode> *)printModes {
    return @{@"--print-terminal-typing": ^(Core *core, NSArray<NSString *> *a) {
        if (a.count != 2) {
            fprintf(stderr, "usage: Whozmove --print-terminal-typing <tty> <text>\n");
            return 2;
        }
        PrintTerminalTyping(a[0], a[1]);
        return 0;
    }, @"--print-terminal-walk": ^(Core *core, NSArray<NSString *> *a) {
        if (a.count != 4) {
            fprintf(stderr, "usage: Whozmove --print-terminal-walk <app pid> <first pid> <pid> <file>\n");
            return 2;
        }
        NSSet<NSNumber *> *apps = [NSSet setWithObject:@(a[0].intValue)];
        pid_t first = a[1].intValue, pid = a[2].intValue;
        void (^look)(const char *) = ^(const char *when) {
            dev_t device;
            BOOL walked;
            pid_t found = KeptFirstProcessUnder(kTerminalAppId, pid, ^BOOL(pid_t parent) {
                return [apps containsObject:@(parent)];
            }, &device, &walked);
            printf("-- %s: %s, %s\n", when, walked ? "walked up its parents" : "kept",
                   found != first ? (found ? "in another's tab" : "in no tab")
                   : device == ProcessTerminal(first, NO) ? "in the tab of its first process, on its terminal"
                                                          : "in the tab of its first process, on another terminal");
        };
        look("looked for");
        look("looked for again");
        [NSData.data writeToFile:a[3] atomically:NO];
        long long firstStarted = ProcessStartedAt(first);
        for (int i = 0; i < 100 && ProcessStillRunning(first, firstStarted); i++) [NSThread sleepForTimeInterval:0.1];
        look("once its first process has ended");
        look("looked for again");
        return 0;
    }};
}

static void PrintTerminalTyping(NSString *tty, NSString *text) {
    BOOL (^isSession)(NSString *) = ^BOOL(NSString *each) { return [each isEqualToString:tty]; };
    printf("== Finding the window holding the tab on %s\n", tty.UTF8String);
    struct { const char *what; NSArray *ids, *ttys, *again; } finds[] = {
        {"in the second window", @[@"48", @"47"], @[@"/dev/ttys001", tty], @[@"48", @"47"]},
        {"in none", @[@"48"], @[@"/dev/ttys001"], @[@"48"]},
        {"a window opened as it was asked", @[@"48", @"47"], @[@"/dev/ttys001", tty], @[@"49", @"48", @"47"]},
        {"lists that don't line up", @[@"48", @"47"], @[tty], @[@"48", @"47"]},
        {"no answer", @[], @[], @[]},
        {"an id that isn't a plain number", @[@"48\"; quit"], @[tty], @[@"48\"; quit"]},
    };
    for (size_t i = 0; i < sizeof finds / sizeof *finds; i++) {
        NSString *window = TerminalWindowHolding(finds[i].ids, finds[i].ttys, finds[i].again, isSession);
        printf("%s: %s\n", finds[i].what, window ? [@"window " stringByAppendingString:window].UTF8String : "none");
    }

    printf("\n== Whether keys may go in\n");
    TerminalKeyboard *(^stands)(void) = ^{
        TerminalKeyboard *k = [TerminalKeyboard new];
        k.accessibility = k.answered = k.frontIsSession = k.focusInKeyWindow = k.atKeys = YES;
        k.frontName = @"you — claude — 80×24";
        k.keyRole = @"AXWindow";
        k.keyTitle = k.frontName;
        k.focusRole = @"AXTextArea";
        return k;
    };
    NSArray *cases = @[
        @[@"its tab has the keyboard", ^(TerminalKeyboard *k) {}],
        @[@"no Accessibility", ^(TerminalKeyboard *k) { k.accessibility = NO; }],
        @[@"no answer from Terminal", ^(TerminalKeyboard *k) { k.answered = NO; }],
        @[@"its window in the Dock", ^(TerminalKeyboard *k) { k.inDock = YES; }],
        @[@"Settings in front", ^(TerminalKeyboard *k) {
            k.keyTitle = @"General";
            k.focusRole = @"AXRadioButton";
        }],
        @[@"a question in a sheet", ^(TerminalKeyboard *k) { k.focusRole = @"AXButton"; }],
        @[@"Find's field", ^(TerminalKeyboard *k) { k.focusRole = @"AXTextField"; }],
        @[@"the keyboard in another window with the same text area", ^(TerminalKeyboard *k) {
            k.keyTitle = @"you — zsh — 80×24";
        }],
        @[@"the focus outside the window with the keyboard", ^(TerminalKeyboard *k) { k.focusInKeyWindow = NO; }],
        @[@"another tab in front", ^(TerminalKeyboard *k) { k.frontIsSession = NO; }],
        @[@"Terminal hidden, its keyboard in another of its windows", ^(TerminalKeyboard *k) {
            k.hidden = YES;
            k.keyTitle = @"you — zsh — 80×24";
        }],
        @[@"Terminal hidden, its keyboard in the session's tab", ^(TerminalKeyboard *k) { k.hidden = YES; }],
        @[@"Terminal hidden, its keyboard in a tab whose title another window has too", ^(TerminalKeyboard *k) {
            k.hidden = k.keyTitleShared = YES;
        }],
        @[@"Terminal in front, its keyboard in a tab whose title another window has too", ^(TerminalKeyboard *k) {
            k.keyTitleShared = YES;
        }],
        @[@"started with Terminal behind, and you've come to it since", ^(TerminalKeyboard *k) {
            k.startedBehind = k.inFront = YES;
        }],
        @[@"started with Terminal behind, and it's behind still", ^(TerminalKeyboard *k) { k.startedBehind = YES; }],
        @[@"started with Terminal in front, and in front still", ^(TerminalKeyboard *k) { k.inFront = YES; }],
        @[@"before a press, another tab with the keyboard", ^(TerminalKeyboard *k) {
            k.atKeys = k.frontIsSession = NO;
            k.keyTitle = @"you — zsh — 80×24";
        }],
        @[@"before a press, Settings in front", ^(TerminalKeyboard *k) {
            k.atKeys = NO;
            k.keyTitle = @"General";
            k.focusRole = @"AXRadioButton";
        }],
        @[@"nothing said by Accessibility", ^(TerminalKeyboard *k) {
            k.keyRole = k.keyTitle = k.focusRole = nil;
            k.focusInKeyWindow = NO;
        }],
    ];
    for (NSArray *each in cases) {
        TerminalKeyboard *k = stands();
        ((void (^)(TerminalKeyboard *))each[1])(k);
        NSString *why = TerminalWhyNotKeys(k);
        printf("%s: %s\n", [each[0] UTF8String], why ? why.UTF8String : "keys go in");
    }

    printf("\n== The way past each reason, and what it says once pressed\n");
    for (NSString *why in @[kTerminalNeedsAccessibility, kTerminalKeyboardElsewhere, kTerminalWindowInDock,
                            kTerminalNoAnswer, kTerminalTabNotFront, kTerminalHidden, kTerminalTitleShared,
                            kTerminalCameForward, kTerminalNotTaken]) {
        NSString *way = TerminalWayPast(why);
        printf("%s: %s\n", why.UTF8String,
               way ? [NSString stringWithFormat:@"%@ (%@)", way, TerminalWayPastNote(why)].UTF8String : "none");
    }

    printf("\n== A press made before Whozmove may control Terminal: the note on its row, by macOS's answer, and its "
           "button\n   (the press is Terminal's whatever it is, so nothing else is opened for it)\n");
    struct { const char *what; OSStatus answer; } answers[] = {
        {"still asking you", errAEEventWouldRequireUserConsent}, {"allowed", noErr},
        {"refused", errAEEventNotPermitted}, {"Terminal quit meanwhile", procNotFound}};
    for (size_t i = 0; i < sizeof answers / sizeof *answers; i++) {
        NSString *note = TerminalPressNote(answers[i].answer), *way = TerminalPressWay(answers[i].answer);
        printf("%s: %s%s\n", answers[i].what, note ? note.UTF8String : "none",
               way ? [NSString stringWithFormat:@" [%@]", way].UTF8String : "");
    }

    printf("\n== What's left in a prompt when you came to Terminal while it was typing\n");
    TerminalKeyboard *clean = stands();
    clean.atKeys = NO;
    TerminalLeftOvers *left = [TerminalLeftOvers new];
    NSString *(^look)(NSString *, double) = ^NSString *(NSString *session, double sentAt) {
        NSString *why = [left leftIn:session promptSentAt:sentAt] ? kTerminalCameForward : TerminalWhyNotKeys(clean);
        return why ?: @"keys go in";
    };
    printf("before it stopped: %s\n", look(@"s-one", 0).UTF8String);
    [left stoppedIn:@"s-one" at:5000];
    printf("stopped, then a fresh look for its tab, nobody's press: %s\n", look(@"s-one", 0).UTF8String);
    printf("then a text going in by itself: %s\n", look(@"s-one", 0).UTF8String);
    printf("another session meanwhile: %s\n", look(@"s-two", 0).UTF8String);
    printf("a prompt its hooks saw sent before it stopped: %s\n", look(@"s-one", 4000).UTF8String);
    printf("a prompt its hooks saw sent after it stopped: %s\n", look(@"s-one", 6000).UTF8String);
    printf("and the next look after that: %s\n", look(@"s-one", 0).UTF8String);
    [left stoppedIn:@"s-one" at:7000];
    printf("stopped again: %s\n", look(@"s-one", 6000).UTF8String);
    printf("and its row missing as the keys go in, so no prompt known sent: %s\n", look(@"s-one", 0).UTF8String);
    [left cleared:@"s-one"];
    printf("once you've pressed its row or Take Me There: %s\n", look(@"s-one", 6000).UTF8String);

    printf("\n== Each key, as it's posted\n");
    const char *names[] = {"Return", "Backspace", "Shift+Tab", "Ctrl+S"};
    TerminalKey keys[] = {TerminalKeyReturn, TerminalKeyBackspace, TerminalKeyShiftTab, TerminalKeyControlS};
    for (int i = 0; i < 4; i++) {
        TerminalStroke s = TerminalStrokeFor(keys[i]);
        printf("%s: key code %d, %s, character %02x\n", names[i], s.code,
               s.flags == kCGEventFlagMaskShift ? "with Shift" : s.flags == kCGEventFlagMaskControl ? "with Control"
                                                                                                    : "alone",
               s.character);
    }

    printf("\n== The text, as the pieces it's posted in\n");
    for (NSString *piece in TerminalTextPieces(text)) printf("[%s] (%lu)\n", piece.UTF8String, piece.length);

    printf("\n== Bringing window 48 forward, among Terminal's own\n%s\n", TerminalRaiseScript(@"48").UTF8String);
    printf("\n== Bringing it forward on a press\n%s\n", TerminalShowScript(@"48").UTF8String);
    printf("\n== A new window's file of commands, in a folder whose name needs quoting: the command as it's given, "
           "then\n   your shell, which stays\n%s",
           TerminalCommandFile(@"Sessions in the background",
                               @"/private/tmp/whozmove-sample/terminal/A1",
                               @"/Volumes/Work/sample's project", @"claude agents").UTF8String);
    printf("\n== A window named by something that isn't a plain number: %s\n",
           TerminalRaiseScript(@"48 then quit") ? "told" : "not told");
}

@end
