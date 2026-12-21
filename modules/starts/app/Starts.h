// Starts: new conversations started from the panel's card, in Claude Desktop or a terminal. The folder's trust is
// checked first (and recorded once you've said yes on the card), the session is opened with your words, and it's
// watched for until it's listed, when the page's pending row becomes its row.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Cocoa/Cocoa.h>
#import "Host.h"

@class Core, Row;
@protocol AgentStarts;

// A new session's first message as a start takes it: trimmed, and clipped to the most a start carries; empty for
// anything that isn't text. The card's words and a session's ask for a tab (TabOpener) are clipped alike.
NSString *StartWords(id words);

@interface Starts : NSObject
// Starts open in the core's hosts: a terminal the panel types into, or the app that keeps conversations of its own.
- (instancetype)initWithCore:(Core *)core;
// The page's messages: whether Claude may work in a folder (checkFolder), what a folder's repo has for the card's #
// list (listBranches), whether a new worktree can be made (checkWorktreeName), the card's small menus (startMenu), and
// a start (start), in a worktree when it says so, made first when it's new.
- (void)checkFolder:(NSDictionary *)msg;
- (void)listBranches:(NSDictionary *)msg;
- (void)checkWorktreeName:(NSDictionary *)msg;
- (void)menu:(NSDictionary *)msg;
- (void)start:(NSDictionary *)msg;
// A new session in a new tab of `terminal`, in `folder`, for a session's ask that your press opens (TabOpener): run by
// `agent`'s command with the session id given, `words` its first message, kept in a file only you can read until the
// session is listed, as a terminal start from the card is, and watched for the same way. The page isn't told of it:
// its row comes as any other does. `opened` gets, on the main thread, nil once the tab has opened, or why it couldn't,
// in plain words, once. `folder` is a real path the caller has just checked, which is used as it is.
- (void)openTab:(NSString *)sessionId in:(NSString *)folder words:(NSString *)words terminal:(id<CommandHost>)terminal
          agent:(id<AgentStarts>)agent opened:(void (^)(NSString *why))opened;
// Gives up a tab `openTab:` is opening (your Not Now while it opens), by the new session's id: its `opened` is told why
// and nothing it does later counts.
- (void)giveUpTab:(NSString *)sessionId;
// Each tick, with the rows: the starts still waiting are matched to the sessions they became, or given up on.
- (void)watch:(NSArray<Row *> *)rows;
// What the page needs to offer starts: the terminal one can open in (null when there's none), whether Claude
// Desktop's sessions are tracked, without which nothing starts in it, whether it's on this Mac at all, and whether
// Start's menu has another app to pick.
- (NSDictionary *)options;
// The card's way past having nowhere to start (`startWay`, {kind}): `track` or `getDesktop`.
- (void)way:(NSDictionary *)msg;
// A terminal start that brings its tab forward, with the session that tab will hold: its tab is the one you're on
// from then, as when a session is opened from the panel.
@property (copy) void (^onTabForward)(id<Host> terminal, NSString *sessionId);
@end
