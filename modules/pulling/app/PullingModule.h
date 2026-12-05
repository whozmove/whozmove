// PullingModule: starting tickets for you (PullingModule.m says how). Its face for the core is Module's; what's here is
// for its print run (PullingPrints.m), which drives it as the core and the page would, with stand-ins of its own.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import "Module.h"
#import "Tracker.h"

@interface PullingModule : NSObject <Module, ProjectSettings, TicketMarks>
@property (weak) Core *core;
// Stand-ins a print run gives in place of what the core would find: the levels, the trackers, the usage module's gear,
// where tickets go, and macOS's model identifier; and what each answer for the card is handed to.
@property (strong) id<ProjectLevels> givenLevels;
@property (copy) NSArray<id<Tracker>> *givenTrackers;
@property (strong) id<GearFacts> givenUsage;
@property (strong) id<TicketRoutes> givenRoutes;
@property (copy) NSString *givenModel;
@property (copy) void (^answered)(NSDictionary *answer);
// What's kept is in this file (AppDir/pulling/pulling.json as it launches), read once, as it's given.
- (void)keepIn:(NSString *)path;
// Now on a project's page, and the card's asks, as the page would send them.
- (NSDictionary *)nowFor:(NSString *)project;
- (void)giveAsk:(NSDictionary *)msg;
- (void)press:(NSDictionary *)msg;
// The rows as last listed.
- (void)rows:(NSArray<Row *> *)rows phase:(RowPhase)phase;
@end

// Its print modes, for the tests (PullingPrints.m).
NSDictionary<NSString *, PrintMode> *PullingPrintModes(void);
