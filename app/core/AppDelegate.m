// AppDelegate: the app itself: the page, the panel's window, the pawn and the core, made and started.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "AppDelegate.h"
#import "Log.h"
#import "Files.h"
#import "OwnFiles.h"
#import "Sealed.h"
#import "Page.h"
#import "PanelWindow.h"
#import "MenuBar.h"
#import "Settings.h"
#import "Builds.h"
#import "SessionAsks.h"
#import "Core.h"
#import "Modules.h"
#import "Rows.h"
#import "Focus.h"
#import "Allowed.h"

NSArray<NSString *> *FilesChangedWords(BOOL gone) {
    return gone ? @[@"Whozmove isn't where it was opened from.",
                    @"Open it again from where it is now, or install it again."]
                : @[@"This copy of Whozmove was changed after it was made.", @"Install it again to use it."];
}

BOOL OpenedFromIsGone(void) {
    return ![NSFileManager.defaultManager fileExistsAtPath:NSBundle.mainBundle.bundlePath];
}

@interface AppDelegate ()
@property (strong) Page *page;
@property (strong) PanelWindow *window;
@property (strong) MenuBar *menuBar;
@property (strong) Settings *settings;
@property (strong) Core *core;  // the core's services, and the modules
@property (strong) dispatch_source_t stopping;  // a restart stopping this copy (SIGTERM)
@property (assign) BOOL restarting;  // stopped by a restart, not a Quit: what you had ticked stays for the next copy
@end

@implementation AppDelegate

- (void)applicationDidFinishLaunching:(NSNotification *)note {
    // Whozmove's folder holds the prompts, Claude's replies, and the sockets sessions and their hooks ask the panel
    // through, so only its owner may read it, as with Claude Code's own files. The hooks make it too,
    // but the panel may start first.
    NSString *home = AppDir(nil);
    [NSFileManager.defaultManager createDirectoryAtPath:home withIntermediateDirectories:YES
                                             attributes:@{NSFilePosixPermissions: @0700} error:nil];
    [NSFileManager.defaultManager setAttributes:@{NSFilePosixPermissions: @0700} ofItemAtPath:home error:nil];
    // Only Whozmove as it was signed speaks for you. One whose files were changed since goes no further than saying so:
    // it shows no page and listens to no session, whose hooks then ask in its own tab. Its pages look again each time
    // they load (LoadOwnPage).
    NSString *changed = WhyOwnFilesChanged();
    if (changed) {
        LogProblem([@"Whozmove's own files aren't as they were signed, so it doesn't start: "
                       stringByAppendingString:changed]);
        [self sayFilesChanged];
        return;
    }
    // The permission hook asks here only while the panel runs; this tells it the panel does.
    [[NSString stringWithFormat:@"%d", getpid()] writeToFile:AppDir(@"panel.pid") atomically:YES
                                                 encoding:NSUTF8StringEncoding error:nil];
    // What you've allowed is checked against the key in your login keychain, read once here, quietly: only the app's
    // own run uses it (app/shared/Sealed.h).
    SealedUseTheKeychain();
    self.page = [Page new];
    self.window = [[PanelWindow alloc] initWithPage:self.page];
    self.settings = [[Settings alloc] initWithWindow:self.window page:self.page];
    self.menuBar = [[MenuBar alloc] initWithWindow:self.window page:self.page];
    [self.settings start];
    self.core = [[Core alloc] initWithPage:self.page window:self.window menuBar:self.menuBar settings:self.settings];
    __weak typeof(self) weakSelf = self;
    [self.core.focus start];
    [self.core.modules launch];
    [self.core.asks listenAt:AppDir(@"ask.sock")];
    // What you had ticked, as the copy before this one left it, waits for your press at the foot of each session's mode
    // menu: nothing is turned on from here. Only this copy, the one that stays, keeps the file.
    [self.core.allowed keepTickedAt:AppDir(@"ticked.json")];
    // A restart (a build put in place, the login item loaded again) stops the panel with SIGTERM and leaves
    // ticked.json, which is what tells it from a Quit, as a crash leaves it too.
    signal(SIGTERM, SIG_IGN);
    self.stopping = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGTERM, 0, dispatch_get_main_queue());
    dispatch_source_set_event_handler(self.stopping, ^{
        weakSelf.restarting = YES;
        [NSApp terminate:nil];
    });
    dispatch_resume(self.stopping);
    [self.menuBar addEntries:self.core.modules.menuEntries];
    self.page.onLoad = ^{ [weakSelf pageLoaded]; };
    // Each of the page's messages to the core or the one module that answers it (Modules).
    self.page.onMessage = ^(NSString *type, NSDictionary *msg) {
        if (![weakSelf.core.modules route:type message:msg])
            LogProblem([@"a message nothing answers: " stringByAppendingString:type]);
    };
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(ownFilesChanged:) name:OwnFilesChanged
                                             object:nil];
    [self.page load];
    [self.window show];
    [self.core.rows start];
}

// Its files were changed while it ran: it stops listening to sessions, as each module does by itself, and puts its panel
// away. It says so after this turn of the run loop, so every one of them has stopped before the alert waits for you.
- (void)ownFilesChanged:(NSNotification *)note {
    [self.core.asks stop];
    [self.window putAway];
    [self performSelector:@selector(sayFilesChanged) withObject:nil afterDelay:0];
}

// In front of every window, the panel's too, but never taking the keyboard from the app you're typing in. Quitting it
// another way (Homebrew's quit, a log out, a restart) works while it's up.
- (void)sayFilesChanged {
    NSAlert *alert = [NSAlert new];
    NSArray<NSString *> *words = FilesChangedWords(OpenedFromIsGone());
    alert.messageText = words[0];
    alert.informativeText = words[1];
    [alert addButtonWithTitle:@"Quit"];
    alert.window.level = NSModalPanelWindowLevel;
    alert.window.preventsApplicationTerminationWhenModal = NO;
    [alert runModal];
    [NSApp terminate:nil];
}

- (void)applicationWillTerminate:(NSNotification *)note {
    [self.core.asks stop];
    [self.core.allowed endRun:self.restarting];
    NSString *pidFile = AppDir(@"panel.pid");
    if ([[NSString stringWithContentsOfFile:pidFile encoding:NSUTF8StringEncoding error:nil] intValue] == getpid())
        [NSFileManager.defaultManager removeItemAtPath:pidFile error:nil];
}

// A freshly loaded page (at the start, or after a reload) learns how tall it can grow, whether rows show the
// conversation, the panel's switches and look, and the build running, and gets each module's part and its
// rows at once.
- (void)pageLoaded {
    [self.window resendRoom];
    [self.settings applySavedConversation];
    [self.menuBar applySavedSwitches];
    [self.page setRunningBuild:RunningBuild()];
    [self.core.modules pageLoaded];
    [self.core.rows pageLoaded];
    [self.core.rows refresh];
}

@end
