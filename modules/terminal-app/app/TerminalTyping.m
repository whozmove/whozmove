// TerminalTyping: how the panel finds a session's Terminal tab, whether Terminal's keyboard is in it, and what goes in
// as keys.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "TerminalTyping.h"
#import "TerminalFacts.h"
#import "Text.h"
#import <Carbon/Carbon.h>

NSString *const kTerminalNeedsAccessibility = @"Whozmove needs Accessibility to type into Terminal";
NSString *const kTerminalKeyboardElsewhere = @"Terminal's Settings, a question or Find has its keyboard";
NSString *const kTerminalWindowInDock = @"Its Terminal window is in the Dock";
NSString *const kTerminalNoAnswer = @"Terminal didn't answer";
NSString *const kTerminalTabNotFront = @"Terminal didn't bring its tab to the front";
NSString *const kTerminalHidden = @"Terminal is hidden";
NSString *const kTerminalTitleShared = @"Another Terminal window has the same title as its tab";
// A key Terminal's process didn't take: posting it failed, as it does while Whozmove may not act on other apps.
NSString *const kTerminalNotTaken = @"Terminal didn't take the keys";
NSString *const kTerminalCameForward =
    @"You came to Terminal while it was typing: part of it may be in its tab, so clear it before you type";
NSString *const kTerminalOpenAccessibilitySettings = @"Open Accessibility Settings";
NSString *const kTerminalTakeMeThere = @"Take Me There";
NSString *const kTerminalNotAllowed =
    @"Whozmove isn't allowed to control Terminal: allow it in System Settings, Privacy & Security, Automation";

NSString *const kTerminalOpenAutomationSettings = @"Open Automation Settings";

NSString *TerminalPressWay(OSStatus answer) {
    return answer == errAEEventNotPermitted ? kTerminalOpenAutomationSettings : nil;
}

NSString *TerminalPressNote(OSStatus answer) {
    if (answer == noErr || answer == errAEEventWouldRequireUserConsent) return nil;
    return answer == errAEEventNotPermitted ? kTerminalNotAllowed
                                            : [kTerminalNoAnswer stringByAppendingString:@": try again"];
}

// Whether text is a whole number, as Terminal's ids for its windows are, which a script may name as it is.
static BOOL IsWindowId(NSString *text) {
    NSCharacterSet *other = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet;
    return text.length && text.length < 12 && [text rangeOfCharacterFromSet:other].location == NSNotFound;
}

NSString *TerminalWindowHolding(NSArray<NSString *> *ids, NSArray<NSString *> *ttys, NSArray<NSString *> *idsAgain,
                                BOOL (^isSession)(NSString *tty)) {
    if (!ids.count || ttys.count != ids.count || ![idsAgain isEqualToArray:ids]) return nil;
    for (NSUInteger i = 0; i < ids.count; i++)
        if (ttys[i].length && isSession(ttys[i])) return IsWindowId(ids[i]) ? ids[i] : nil;
    return nil;
}

@implementation TerminalKeyboard
@end

NSString *TerminalWhyNotKeys(TerminalKeyboard *k) {
    if (!k.accessibility) return kTerminalNeedsAccessibility;
    // Keys that started with Terminal behind the app you're in stop once you come to it: you may be typing there.
    if (k.atKeys && k.startedBehind && k.inFront) return kTerminalCameForward;
    if (!k.answered) return kTerminalNoAnswer;
    if (k.inDock) return kTerminalWindowInDock;
    // A window of its own (Settings), or another element in a window (a sheet's button, Find's field), has the
    // keyboard: a key would act there.
    if (![k.keyRole isEqualToString:kTerminalKeyWindowRole] || ![k.focusRole isEqualToString:kTerminalTabViewRole]
        || !k.focusInKeyWindow)
        return kTerminalKeyboardElsewhere;
    if (!k.atKeys) return nil;
    // A tab has it, but only the front window's (by its name, which is the window's title while it has the keyboard)
    // is the session's. Hidden, Terminal can keep its keyboard in a window other than its front one.
    if (!k.frontIsSession || !k.frontName.length || ![k.keyTitle isEqualToString:k.frontName])
        return k.hidden ? kTerminalHidden : kTerminalTabNotFront;
    // Its keyboard can be in another window with the same title, which no check here can tell apart: hidden, Terminal
    // can keep it in a window that isn't its front one, and a tab can set its own title. A key in another session
    // can't be taken back, so it's refused, with Take Me There.
    if (k.keyTitleShared) return k.hidden ? kTerminalHidden : kTerminalTitleShared;
    return nil;
}

@implementation TerminalLeftOvers {
    NSMutableDictionary<NSString *, NSNumber *> *_stopped;
}

- (instancetype)init {
    if ((self = [super init])) _stopped = [NSMutableDictionary dictionary];
    return self;
}

- (void)stoppedIn:(NSString *)session at:(double)at {
    if (session.length) _stopped[session] = @(at);
}

- (void)cleared:(NSString *)session {
    if (session) [_stopped removeObjectForKey:session];
}

- (BOOL)leftIn:(NSString *)session promptSentAt:(double)sentAt {
    NSNumber *at = session ? _stopped[session] : nil;
    if (!at) return NO;
    // A prompt sent since took the line with it, whatever was left on it.
    if (sentAt > at.doubleValue) {
        [_stopped removeObjectForKey:session];
        return NO;
    }
    return YES;
}
@end

NSString *TerminalWayPast(NSString *why) {
    if ([why isEqualToString:kTerminalNeedsAccessibility]) return kTerminalOpenAccessibilitySettings;
    NSArray<NSString *> *there = @[kTerminalKeyboardElsewhere, kTerminalWindowInDock, kTerminalHidden,
                                   kTerminalTabNotFront, kTerminalNoAnswer, kTerminalTitleShared, kTerminalCameForward,
                                   kTerminalNotTaken];
    return why && [there containsObject:why] ? kTerminalTakeMeThere : nil;
}

NSString *TerminalWayPastNote(NSString *why) {
    if ([why isEqualToString:kTerminalNeedsAccessibility]) return @"Allow Whozmove in Accessibility, then try again";
    if ([why isEqualToString:kTerminalKeyboardElsewhere]) return @"Close what has Terminal's keyboard, then try again";
    // Trying again from the panel is refused for as long as another window has its title, so the note says the two
    // ways that work. A title set with Shell ▸ Edit Title doesn't last: it's the one a program in the tab sets, as
    // Claude Code does while it works. Each tab's terminal name in the title does, and sets every one apart.
    if ([why isEqualToString:kTerminalTitleShared])
        return @"Bringing its tab forward: type it there, or tick TTY name in the profile your tabs use (Terminal's "
               @"Settings, Profiles, Window), and try again";
    if ([why isEqualToString:kTerminalCameForward])
        return @"Bringing its tab forward: clear what went in there before you type";
    return @"Bringing its tab forward: try again once it's there";
}

TerminalStroke TerminalStrokeFor(TerminalKey key) {
    switch (key) {
        case TerminalKeyReturn: return (TerminalStroke){kVK_Return, 0, '\r'};
        case TerminalKeyBackspace: return (TerminalStroke){kVK_Delete, 0, 0x7f};
        case TerminalKeyShiftTab: return (TerminalStroke){kVK_Tab, kCGEventFlagMaskShift, '\t'};
        case TerminalKeyControlS: return (TerminalStroke){kVK_ANSI_S, kCGEventFlagMaskControl, 0x13};
    }
    return (TerminalStroke){kVK_Return, 0, '\r'};
}

NSArray<NSString *> *TerminalTextPieces(NSString *text) {
    NSMutableString *plain = [NSMutableString stringWithCapacity:text.length];
    NSCharacterSet *control = NSCharacterSet.controlCharacterSet;
    for (NSUInteger i = 0; i < text.length; i++) {
        unichar c = [text characterAtIndex:i];
        [plain appendString:[control characterIsMember:c] ? @" " : [NSString stringWithCharacters:&c length:1]];
    }
    NSMutableArray<NSString *> *pieces = [NSMutableArray array];
    NSMutableString *piece = [NSMutableString string];
    for (NSUInteger at = 0; at < plain.length;) {
        NSRange one = [plain rangeOfComposedCharacterSequenceAtIndex:at];
        at = NSMaxRange(one);
        NSString *character = [plain substringWithRange:one];
        if (piece.length + character.length > 20 && piece.length) {
            [pieces addObject:[piece copy]];
            [piece setString:@""];
        }
        // A character longer than an event carries (a long run of joined emoji) is cut between its UTF-16 pairs.
        while (character.length > 20) {
            NSUInteger cut = CFStringIsSurrogateHighCharacter([character characterAtIndex:19]) ? 19 : 20;
            [pieces addObject:[character substringToIndex:cut]];
            character = [character substringFromIndex:cut];
        }
        [piece appendString:character];
    }
    if (piece.length) [pieces addObject:piece];
    return pieces;
}

// The window is named by Terminal's id for it, a plain number (IsWindowId), never by its place, as bringing a window
// forward reorders them. It's found among Terminal's windows, so one closed meanwhile is nothing, not an error.
static NSString *WindowScript(NSString *window, NSString *steps) {
    if (!IsWindowId(window)) return nil;
    return [NSString stringWithFormat:@"with timeout of 2 seconds\n"
                                      @"  if application id \"%@\" is running then\n"
                                      @"    tell application id \"%@\"\n"
                                      @"      set found to windows whose id is %@\n"
                                      @"      if (count of found) is 0 then return \"\"\n"
                                      @"      set w to item 1 of found\n"
                                      @"%@"
                                      @"    end tell\n"
                                      @"  end if\n"
                                      @"end timeout\n"
                                      @"return \"\"", kTerminalAppId, kTerminalAppId, window, steps];
}

// Its tab is selected as its window comes to the front of Terminal's own, so the window shows it; Terminal itself
// stays where it is, behind the app you're in, and its keyboard goes to that window. One in the Dock is left there.
NSString *TerminalRaiseScript(NSString *window) {
    return WindowScript(window, @"      if miniaturized of w then return \"in dock\"\n"
                                @"      set index of w to 1\n"
                                @"      set selected of tab 1 of w to true\n"
                                @"      return \"raised\"\n");
}

// A press on the session's row: its window out of the Dock, in front of Terminal's own, its tab selected, then Terminal
// forward.
NSString *TerminalShowScript(NSString *window) {
    return WindowScript(window, @"      if miniaturized of w then set miniaturized of w to false\n"
                                @"      set index of w to 1\n"
                                @"      set selected of tab 1 of w to true\n"
                                @"      activate\n"
                                @"      return \"shown\"\n");
}

NSString *TerminalCommandFile(NSString *title, NSString *dir, NSString *folder, NSString *command) {
    return [NSString stringWithFormat:@"#!/bin/sh\n# Opened by Whozmove: %@.\nrm -rf -- %@\ncd -- %@ || exit\n%@\n"
                                      @"exec \"$SHELL\" -l\n", title, ShellWord(dir), ShellWord(folder), command];
}
