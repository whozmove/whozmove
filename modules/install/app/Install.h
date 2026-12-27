// Install: Whozmove setting itself up each time it opens, as an install from Homebrew only copies the app. From an
// Applications folder only, it notes where it runs from (the hooks record only while that app is there), looks for the
// agent, waits for Apple's developer tools, which only the agent's sessions need, and puts its hooks into the agent or
// brings them up to date there (AgentInstall), unless an agent built it; and it keeps Whozmove opening at login, as
// you set it (LoginItem). One thing at a time, on a queue of its own, your presses on the line and in the menu
// included.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import "Processes.h"

// Puts the hooks in the folder `hooks` into the agent, as AgentInstall's connect:before:from: does.
typedef NSDictionary *(^ConnectHooks)(NSString *answer, BOOL before, NSString *hooks);

@interface Install : NSObject
// What it goes by, given as it is: where this app runs from, whether an agent built it, and the hooks this app carries.
- (instancetype)initWithApp:(NSString *)app builtByAgent:(BOOL)agentBuild hooks:(NSString *)hooks;
// What it asks, each answered by a stand-in in its print mode: whether the agent is on this Mac; how Apple's
// developer tools stand (found, none, or not known yet while macOS couldn't be asked), asked of macOS again `now`, or
// as last asked (every 5 minutes once macOS has answered, sooner after an ask that couldn't reach it,
// DeveloperToolsState);
// whether macOS's installer for them is open, and asking macOS to open it; and the agent's part.
@property (copy) BOOL (^agentHere)(void);
@property (copy) ToolsAnswer (^tools)(BOOL now);
@property (copy) BOOL (^installer)(void);
@property (copy) void (^askTools)(void);
@property (copy) ConnectHooks connect;
// AgentInstall's hooksTakePanel: whether the hooks in place take this Whozmove.
@property (copy) BOOL (^hooksTake)(void);
// AgentInstall's hooksStamp: once the agent has said how its hooks stand, they're looked at again when it changes.
@property (copy) NSString *(^stamp)(void);
// Open at Login: the login item's label (the app's bundle id) and this app's program, to open at login; and asking
// launchctl, its arguments in, what it printed out (nil when it failed), a stand-in in the print mode.
@property (copy) NSString *label, *program;
@property (copy) NSString *(^launchctl)(NSArray<NSString *> *arguments);
// Your press on Open at Login in the pawn menu, on the check's queue: on writes the login item, off takes it out.
- (void)openAtLogin:(BOOL)on;
// Goes through it all, after any check still under way, with your press on the line or the panel's back as `answer`:
// tools (Install: macOS's installer opened), addBack, turnOn or retry; else nil.
- (void)check:(NSString *)answer;
// Each tick: while it waits for the agent or for the developer tools, it looks again every 10 seconds. Once the agent
// has said how its hooks stand, as you may turn them off there meanwhile: when its stamp changes, and every hour for
// what only its command says (a hook it couldn't load); every 5 minutes when it has no stamp.
- (void)tick;
// Whether a check is queued or under way: its print mode waits until none is, and a press waits meanwhile.
@property (readonly) BOOL working;
// What the last check found, on the main thread: {state, detail, triedAgain, since, tools, hooksAt, login}. state is
// notInApplications, checking (macOS couldn't be asked about the developer tools yet), noTools, installing (macOS's
// installer for them is open), agentBuild, agentNotTaken (a build an agent made, which the hooks in place don't take),
// notTaken (they're in, as far as the agent says, and don't take this Whozmove; triedAgain once Try Again was pressed
// and they still didn't), or the agent's (AgentInstall); since when it has been so, in ms since 1970, kept across
// launches (a × on the line holds until it changes); tools how the developer tools stand: in, checking, missing or
// installing; and hooksAt when the hooks last went into the agent from here, in ms (missing while they never have, as
// when they were found already in); login whether Whozmove opens at login (missing outside an Applications folder,
// where it isn't set up). `onFound` hears of each.
@property (readonly) NSDictionary *found;
@property (copy) void (^onFound)(NSDictionary *found);
@end

// Whether an app at this path runs from an Applications folder, /Applications or ~/Applications, at any depth: never
// from a disk image, a download, a build's folder, or the copy of one macOS runs it from instead (App Translocation).
BOOL InApplications(NSString *app);
// What the panel's back says of it, on Git's page (the developer tools, as `tools` stands) and on the agent's (its
// hooks, as `found` stands, or nil before the first check has ended): {said, note, ok, button, action, busy}, where
// action is what its button's press asks, as the line's does (InstallModule). `busy` while a press is under way.
NSDictionary *ToolsCard(NSString *tools, BOOL busy);
NSDictionary *PluginCard(NSDictionary *found, BOOL busy);
// The print modes, for the module's tests: `--print-install <case>…`, and `--print-install-cards`, every card the
// panel's back can show.
int PrintInstall(NSArray<NSString *> *cases);
int PrintInstallCards(void);
