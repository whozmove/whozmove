// TerminalTyping: how the panel finds a session's tab in macOS's Terminal, whether Terminal's keyboard is in it, and
// what goes in as keys, decided in plain functions, without the screen, so the tests can check them.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import "Host.h"

// What the panel says when keys can't go into a session's Terminal tab, as plain statements: the panel adds what to do
// ("change it there") for a tab it found.
extern NSString *const kTerminalNeedsAccessibility;
extern NSString *const kTerminalKeyboardElsewhere;
extern NSString *const kTerminalWindowInDock;
extern NSString *const kTerminalNoAnswer;
extern NSString *const kTerminalTabNotFront;
extern NSString *const kTerminalHidden;
extern NSString *const kTerminalTitleShared;
extern NSString *const kTerminalCameForward;
extern NSString *const kTerminalNotTaken;

// The window holding the tab on the session's terminal device (`isSession` takes its path), from Terminal's answers to
// its windows' ids, their tabs' terminal devices, and the ids again: Terminal's id for it, or nil when there's none, when
// the lists don't line up (a window opened or closed while they were asked), or when its id isn't a plain number, as
// every one Terminal gives is, and as a script may name.
NSString *TerminalWindowHolding(NSArray<NSString *> *ids, NSArray<NSString *> *ttys, NSArray<NSString *> *idsAgain,
                                BOOL (^isSession)(NSString *tty));

// How Terminal's keyboard stands, as the panel looks right before keys go in: what Terminal's scripting says of its
// front window, and what Accessibility says of the window and the element that have its keyboard.
@interface TerminalKeyboard : NSObject
@property BOOL accessibility;         // Whozmove may use Accessibility
@property BOOL answered;              // Terminal said which window is in front
@property BOOL frontIsSession;        // its front window's tab is the session's
@property BOOL inDock;                // the session's window is in the Dock
@property BOOL hidden;                // Terminal is hidden
@property BOOL keyTitleShared;        // another of its windows has the key window's title, or it can't be told
@property BOOL atKeys;                // asked right before keys, its tab brought to the front: else, before a press
@property BOOL startedBehind;         // the keys started with Terminal behind the app you're in
@property BOOL inFront;               // Terminal is the app you're in now
@property (copy) NSString *frontName; // its front window's name, to its scripting
@property (copy) NSString *keyRole;   // Accessibility: the window with its keyboard, and its title
@property (copy) NSString *keyTitle;
@property (copy) NSString *focusRole; // the element with its keyboard, and whether it's in that window
@property BOOL focusInKeyWindow;
@end

// Why keys can't go into the session's tab now, or nil: only while a tab's own view holds Terminal's keyboard, never its
// Settings, a question it asks in a sheet, or its Find bar, which hold it in a window or an element of their own, where
// a key would act on them instead; and right before keys (`atKeys`), only while that tab is the front window's, the
// session's, while no other window of Terminal's has its title, and while Terminal stays behind the app you're in if
// it was there as they started. Before a press, its tab isn't brought forward yet, so which tab has the keyboard
// doesn't count.
NSString *TerminalWhyNotKeys(TerminalKeyboard *keyboard);

// The sessions whose prompt may still hold part of a text Whozmove was typing when you came to Terminal
// (kTerminalCameForward), each with when it stopped, in ms since 1970. Until you press that session's row or Take Me
// There (`cleared:`), or its hooks report a prompt sent after it, every key the panel would put there is refused with
// that reason, a menu's as much as one going in by itself (Compact at Breaks, held words), as it would go in after what
// was left and be sent with it. Looking for the tab again doesn't clear it. Whozmove never clears the prompt itself:
// you may be typing there.
@interface TerminalLeftOvers : NSObject
- (void)stoppedIn:(NSString *)session at:(double)at;
- (void)cleared:(NSString *)session;
// Whether `session`'s prompt may hold what was left, given when its hooks last reported a prompt sent (0 for none).
- (BOOL)leftIn:(NSString *)session promptSentAt:(double)sentAt;
@end

// The button past a reason keys can't go in, or nil: Accessibility's settings, where you allow Whozmove, or the
// session's tab, brought forward (Take Me There), for every other reason of Terminal's own, so none leaves you stuck.
// And the note once it's pressed, saying what to do there: for a shared title, the ways that work (typing there, or the
// profile's TTY name in every title), as trying again from the panel is refused while it's shared; after you came to
// Terminal while it was typing, to clear what went in.
extern NSString *const kTerminalOpenAccessibilitySettings;
extern NSString *const kTerminalTakeMeThere;
NSString *TerminalWayPast(NSString *why);
NSString *TerminalWayPastNote(NSString *why);

// Why no tab is found or brought forward while macOS says Whozmove may not control Terminal, and where to allow it.
extern NSString *const kTerminalNotAllowed;
// The note on a session's row after a press made before Whozmove may control Terminal, by macOS's answer to whether it
// may (AutomationPermission, asked for that press), or nil: none while you're asked, as macOS's own question is on the
// screen, nor once you've allowed it, as the tab comes forward then; refused, where to allow it; and with no answer
// (Terminal quitting meanwhile), to try again. Its tab is there whatever the answer, so the press stays Terminal's and
// nothing else is opened for it (a new tab, for a session in the background).
NSString *TerminalPressNote(OSStatus answer);
// The button on that note, or nil: once you've refused, Open Automation Settings, which opens the pane where you allow
// it (the page's way for it is this module's, page/terminal.js); none for the rest, which need nothing from you there.
extern NSString *const kTerminalOpenAutomationSettings;
NSString *TerminalPressWay(OSStatus answer);

// The file of commands (.command) a new window runs, named `title` in Terminal's title bar: it takes its own folder
// `dir` away as it starts, goes to `folder` and runs `command` there, then hands the window to your login shell, so
// what the command showed stays and you go on typing there, as a new tab in iTerm2 or Ghostty does; Terminal ends the
// window when that shell ends. It runs in sh (its first line), where SHELL is always set, by the login that started
// the window.
NSString *TerminalCommandFile(NSString *title, NSString *dir, NSString *folder, NSString *command);

// A key as it's posted to Terminal: macOS's code for it, the only modifier it's pressed with, and the character it
// makes, set on the event itself, so neither the keyboard layout nor a key you're holding changes what goes in.
typedef struct {
    CGKeyCode code;
    CGEventFlags flags;
    UniChar character;
} TerminalStroke;
TerminalStroke TerminalStrokeFor(TerminalKey key);

// Text as the pieces it's posted in, each at most 20 UTF-16 units (what one key event carries), never splitting a
// character; a control character goes in as a space, so nothing in the text is pressed as a key.
NSArray<NSString *> *TerminalTextPieces(NSString *text);

// The scripts that tell Terminal to bring the window with Terminal's id `window` forward: among its own windows only,
// leaving the app you're in in front (raise), or Terminal itself forward with it, out of the Dock (show). Each runs
// only while Terminal is running and waits 2 seconds at most, and says how it went: "raised" or "shown", "in dock"
// when it was left in the Dock, or nothing when the window is gone.
NSString *TerminalRaiseScript(NSString *window);
NSString *TerminalShowScript(NSString *window);
