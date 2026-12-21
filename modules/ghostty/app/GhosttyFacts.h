// GhosttyFacts: what Whozmove relies on about Ghostty that Ghostty could change. When it does, the fix goes here. The
// version these were last checked with is in docs/using/install.md ("What it's tested with").
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// Its app id, and its name as the panel says it.
static NSString *const kGhosttyAppId = @"com.mitchellh.ghostty";
static NSString *const kGhosttyName = @"Ghostty";

// What the panel asks Ghostty while it's in front, as the codes Ghostty's scripting dictionary (Ghostty.sdef, in its app)
// gives the terms: its front window, that window's selected tab, the terminals in it and the one of them with the
// keyboard, and each terminal's id, folder and title. Everything else is told it in AppleScript, by the same
// dictionary's words (Ghostty.m).
enum : FourCharCode {
    kGhosttyFrontWindow = 'GFWn', kGhosttySelectedTab = 'GWsT', kGhosttyFocusedTerminal = 'GTfT',
    kGhosttyTerminalClass = 'Gtrm', kGhosttyTerminalId = 'ID  ', kGhosttyWorkingDirectory = 'Gwdr', kGhosttyTitle = 'pnam',
};

// Ghostty's shell integration titles a tab with the command running in it, as typed, while that command gives the tab
// no title of its own (seen on a test Mac with `claude attach <job>`, which gives none). So whether a tab's title (its
// bare title) is that of a process started with `arguments`: their words joined by spaces, the first cut to its file
// name; or, typed under another name, any first word followed by two or more of the last of them, so `claude attach
// <job>` is the title of `node …/cli.js attach <job>`.
static inline BOOL GhosttyTitledWith(NSString *title, NSArray<NSString *> *arguments) {
    if (!title.length || !arguments.count) return NO;
    NSMutableArray<NSString *> *words = [arguments mutableCopy];
    words[0] = words[0].lastPathComponent;
    if ([title isEqualToString:[words componentsJoinedByString:@" "]]) return YES;
    NSArray<NSString *> *typed = [title componentsSeparatedByString:@" "];
    // At least two words after the first, so a title that only ends with the last one (a job's id) isn't taken.
    if (typed.count < 3 || typed.count > arguments.count) return NO;
    NSUInteger rest = typed.count - 1;
    return [[typed subarrayWithRange:NSMakeRange(1, rest)]
        isEqualToArray:[arguments subarrayWithRange:NSMakeRange(arguments.count - rest, rest)]];
}
