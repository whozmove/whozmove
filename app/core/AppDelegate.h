// AppDelegate: the app itself. It makes the page, the panel's window, the pawn and the core with its modules, wires
// them together, and starts them.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Cocoa/Cocoa.h>

// What Whozmove says over a Quit button when its own files aren't as they were signed (OwnFiles), its title and the line
// under it: that they were changed, or, with `gone`, that nothing is where it was opened from any more (it was moved, or
// taken away, while it ran).
NSArray<NSString *> *FilesChangedWords(BOOL gone);
// Whether nothing is there now.
BOOL OpenedFromIsGone(void);

@interface AppDelegate : NSObject <NSApplicationDelegate>
@end
