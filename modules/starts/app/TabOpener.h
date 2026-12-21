// TabOpener: a session's ask for a new tab (ask-panel.sh open-tab), shown on its row for your Open, opened through
// Starts at your press only, and the record of which session asked for which, read back onto the new session's row as
// `openedBy`. TabOpener.m says how; StartsModule.m is its face for the core, and TabOpenerPrints.m drives it for the
// tests.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import "Host.h"
#import "Agent.h"
#import "Module.h"

@class Core, Row, Starts;

@interface TabOpener : NSObject
// Tabs open through `starts`, in the core's terminals, with its agent's command.
- (instancetype)initWithCore:(Core *)core starts:(Starts *)starts;
// What a print run gives in place of the app's own: the time now (ms since 1970); whether a session's process still
// runs; the host a session runs in, the terminals Whozmove opens tabs in and the one picked for new conversations; the
// agent; and the id a new session is given. Each nil for the app's own.
@property (copy) double (^clock)(void);
@property (copy) BOOL (^givenRuns)(Row *row);
@property (copy) id<Host> (^givenHost)(Row *row);
@property (copy) NSArray<id<CommandHost>> *(^givenTerminals)(void);
@property (copy) id<CommandHost> (^givenPicked)(void);
@property (strong) id<AgentStarts> givenAgent;
@property (copy) NSString *(^givenId)(void);
// Records are kept in this folder (AppDir/opened as the app launches), and what's there is read.
- (void)keepIn:(NSString *)folder;
// The session's ask (`open-tab`, {words64, folder}), from its row: what to answer it, in one line. Shows a card on its
// row in place of any of its own waiting there, or refuses, saying why.
- (NSString *)ask:(NSDictionary *)asked from:(Row *)row;
// Your press on its card (`open`, `trust` for Trust Folder and Open, or `notNow`), for the ask that card showed, by when
// it was asked. Open and Trust Folder and Open check the folder again first, and trust and open nothing if it's no
// longer the one the card showed; Not Now works while it opens too, and gives that tab up.
- (void)answer:(NSString *)act for:(NSString *)sessionId at:(NSNumber *)at;
// Its part of the rows, each read: each asking row's `tabAsk`, and each new session's `openedBy`.
- (void)rows:(NSArray<Row *> *)rows;
// Whether something it set going is still under way off the main thread (a folder's trust checked, a tab opening, a
// record written): a print run waits until nothing is.
@property (readonly) BOOL busy;
@end

// Its print mode, for the tests (TabOpenerPrints.m).
NSDictionary<NSString *, PrintMode> *TabOpenerPrintModes(void);
