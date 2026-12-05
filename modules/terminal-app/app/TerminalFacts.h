// TerminalFacts: what Whozmove relies on about macOS's Terminal that Terminal could change. When it does, the fix goes
// here. The version these were last checked with is in docs/using/install.md ("What it's tested with").
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// Its app id, which macOS gives it on every Mac, and its name as the panel says it.
static NSString *const kTerminalAppId = @"com.apple.Terminal";
static NSString *const kTerminalName = @"Terminal";

// What the panel asks Terminal, as the codes its scripting dictionary (Terminal.sdef, in its app) gives the terms: its
// windows (the first in front), each tab in a window's tab bar being a window of its own there; a window's id, name and
// whether it's in the Dock; its selected tab; and a tab's terminal device. Everything it's told is in AppleScript, by
// the same dictionary's words (TerminalTyping.m).
enum : FourCharCode {
    kTerminalWindowClass = 'cwin', kTerminalWindowId = 'ID  ', kTerminalWindowName = 'pnam',
    kTerminalWindowMiniaturized = 'pmnd', kTerminalSelectedTab = 'tcnt', kTerminalTabTty = 'ttty',
};

// What Accessibility says of Terminal's window that has its keyboard while a tab has it: a window (whose title is the
// window's name to the scripting), and in it a text area, the tab's own view. Its Settings window is a dialog, with a
// button or a field holding the keyboard, as is a question it asks in a sheet, or its Find bar.
static NSString *const kTerminalKeyWindowRole = @"AXWindow";
static NSString *const kTerminalTabViewRole = @"AXTextArea";
