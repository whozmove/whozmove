// PullingModule: starting tickets for you, its face for the core (contracts/Module.h). It says what would start, and
// starts nothing: each project's group on its page in Settings ▸ Tickets (Tickets from, a Jira project picked after
// its before and after; Status; Now, the first reason nothing would start with its way forward, else what would start
// next), reading from its tracker only while that page is the one open (its group's `seen`); Give to Whozmove on the
// new conversation card (page/pulling.js asks, and this labels the ticket through its tracker); and what a new ticket
// a conversation makes is given (TicketMarks: assigned to you and labelled). All of it only while a module that keeps
// each project's level is found, as nothing may start without one. Kept in AppDir/pulling/pulling.json, only you able
// to read it.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Cocoa/Cocoa.h>
#include <sys/sysctl.h>
#import "PullingModule.h"
#import "Pulling.h"
#import "Agent.h"
#import "Core.h"
#import "Files.h"
#import "Git.h"
#import "Links.h"
#import "Log.h"
#import "Notice.h"
#import "Focus.h"
#import "PanelWindow.h"
#import "Page.h"
#import "Row.h"
#import "Rows.h"
#import "Work.h"

// How long what's read for the page is kept before it's read again: your Jira projects and their statuses, and the
// labelled tickets Now looks at; and how many pages of those one look reads.
static const NSTimeInterval kGroupsKept = 10 * 60, kNextKept = 5 * 60;
static const NSInteger kPagesMost = 10;

static NSDictionary *Merged(NSDictionary *one, NSDictionary *two) {
    NSMutableDictionary *both = [one mutableCopy];
    [both addEntriesFromDictionary:two];
    return both;
}

@interface PullingModule ()
@property (copy) NSString *keptPath;
@property (strong) NSMutableDictionary *kept;
@property (copy) NSArray<Row *> *rowsSeen;
// "tracker site" → {groups, answer, at, reading}: your projects on a site; "tracker site group" → {states, answer, at,
// reading}: a project's statuses; project → {next, more, unread, at, reading}: what Now would start.
@property (strong) NSMutableDictionary<NSString *, NSMutableDictionary *> *groupsRead, *statesRead, *nexts;
// What a Give to Whozmove did, said once on the line under the header as the card closes: {key, text, at}.
@property (strong) NSMutableArray<NSDictionary *> *givenSaid;
@end

@implementation PullingModule

+ (NSString *)moduleName {
    return @"pulling";
}

+ (NSDictionary<NSString *, PrintMode> *)printModes {
    return PullingPrintModes();
}

- (instancetype)initWithCore:(Core *)core {
    if (!(self = [super init])) return nil;
    self.core = core;
    self.kept = [@{@"projects": @{}} mutableCopy];
    self.groupsRead = [NSMutableDictionary dictionary];
    self.statesRead = [NSMutableDictionary dictionary];
    self.nexts = [NSMutableDictionary dictionary];
    self.givenSaid = [NSMutableArray array];
    return self;
}

- (void)launch {
    [self keepIn:[AppDir(@"pulling") stringByAppendingPathComponent:@"pulling.json"]];
}

// Read once, as Whozmove starts, never while it runs.
- (void)keepIn:(NSString *)path {
    self.keptPath = path;
    self.kept = [PullingRead(path) mutableCopy];
}

- (void)keep {
    if (self.keptPath && !PullingWrite(self.keptPath, self.kept)) PanelLog(@"Pulling: couldn't keep what was picked");
}

- (NSDictionary *)projectKept:(NSString *)project {
    return AsRecord(AsRecord(self.kept[@"projects"])[project]);
}

- (void)setProject:(NSString *)project to:(NSDictionary *)picked {
    NSMutableDictionary *projects = [AsRecord(self.kept[@"projects"]) mutableCopy] ?: [NSMutableDictionary dictionary];
    if (picked) projects[project] = picked;
    else [projects removeObjectForKey:project];
    self.kept[@"projects"] = projects;
    [self.nexts removeObjectForKey:project];
    [self keep];
    PanelLog(@"Pulling: %@ %@", project.lastPathComponent, picked ? @"takes tickets from a project picked" : @"takes none");
}

// This Mac's mark: its kind and its id, the id made the first time it's named (only ever on a project's page, with a
// module that keeps each project's level found) and kept.
- (NSString *)markName {
    if (!self.kept[@"mac"]) {
        self.kept[@"mac"] = @{@"id": PullingNewMacId()};
        [self keep];
    }
    NSString *model = self.givenModel;
    if (!model) {
        char buffer[128] = {0};
        size_t size = sizeof(buffer) - 1;
        model = sysctlbyname("hw.model", buffer, &size, NULL, 0) == 0 ? @(buffer) : nil;
    }
    return PullingMarkName(PullingMacKind(model), AsText(AsRecord(self.kept[@"mac"])[@"id"]));
}

#pragma mark What it reads from the others

- (id<ProjectLevels>)levels {
    return self.givenLevels ?: [self.core moduleThat:@protocol(ProjectLevels)];
}

// Asked only of a project the app chose (a project's page, a session's process's folder), never one a session names.
- (BOOL)trusted:(NSString *)project {
    return [self.levels trustedAt:project] != nil;
}

- (NSArray<id<Tracker>> *)trackers {
    return self.givenTrackers ?: [self.core modulesThat:@protocol(Tracker)] ?: @[];
}

- (id<Tracker>)tracker:(NSString *)name {
    for (id<Tracker> tracker in self.trackers) if ([tracker.trackerName isEqualToString:name]) return tracker;
    return nil;
}

// The trackers that can say what's needed here (projects, statuses, your labelled tickets, a label).
- (NSArray<id<Tracker>> *)pullingTrackers {
    NSMutableArray *out = [NSMutableArray array];
    for (id<Tracker> tracker in self.trackers)
        if ([tracker respondsToSelector:@selector(groupsOn:done:)] && [tracker respondsToSelector:@selector(statesIn:site:done:)]
            && [tracker respondsToSelector:@selector(yours:label:state:site:after:done:)]
            && [tracker respondsToSelector:@selector(label:site:with:assignToYou:done:)]
            && [tracker respondsToSelector:@selector(yourIdOn:done:)])
            [out addObject:tracker];
    return out;
}

- (id<TicketRoutes>)routes {
    return self.givenRoutes ?: [self.core moduleThat:@protocol(TicketRoutes)];
}

- (id<GearFacts>)usage {
    return self.givenUsage ?: [self.core moduleThat:@protocol(GearFacts)];
}

- (void)rows:(NSArray<Row *> *)rows phase:(RowPhase)phase {
    if (phase == RowPhaseListed) self.rowsSeen = rows;
}

#pragma mark TicketMarks

// It starts by itself only where the draft goes into the Jira project this project takes tickets from.
- (NSDictionary *)marksForNewTicketIn:(NSString *)project tracker:(NSString *)tracker site:(NSString *)site
                                group:(NSString *)group {
    if (!self.levels) return nil;
    NSDictionary *mine = [self projectKept:project];
    BOOL there = mine && [mine[@"tracker"] isEqual:tracker] && [mine[@"group"] isEqual:group]
                 && (!site.length || [mine[@"site"] isEqual:site]);
    return PullingMarks(there && [self trusted:project]);
}

#pragma mark Settings ▸ Tickets, a project's page (ProjectSettings)

- (NSArray<NSString *> *)projectsWithSettings {
    if (!self.levels) return @[];
    return [AsRecord(self.kept[@"projects"]).allKeys sortedArrayUsingSelector:@selector(compare:)];
}

- (NSArray<AppGroup *> *)settingsForProject:(NSString *)project {
    if (!self.levels) return @[];
    __weak typeof(self) weakSelf = self;
    NSString *name = project.lastPathComponent;
    AppChoice *from = [AppChoice choiceWithKey:[@"pulling-from:" stringByAppendingString:project] title:@"Tickets from"
                                       choices:^NSArray * { return [weakSelf fromChoicesFor:project]; }
                                        picked:^NSString * { return [weakSelf fromPickedFor:project]; }
                                          pick:^(NSString *choice) { [weakSelf pickFrom:choice for:project]; }];
    from.fixed = [self fromFixedFor:project];
    from.confirm = ^NSDictionary *(NSString *choice) {
        NSDictionary *was = [weakSelf projectKept:project];
        NSArray *parts = [choice componentsSeparatedByString:@"|"];
        return PullingFromBeforeAfter(name, AsText(was[@"group"]), parts.count == 3 ? parts[2] : nil,
                                      weakSelf.markName);
    };
    AppChoice *status = [AppChoice choiceWithKey:[@"pulling-status:" stringByAppendingString:project] title:@"Status"
                                         choices:^NSArray * { return [weakSelf statusChoicesFor:project]; }
                                          picked:^NSString * {
        return AsText(AsRecord([weakSelf projectKept:project][@"status"])[@"id"]) ?: @"any";
    } pick:^(NSString *choice) { [weakSelf pickStatus:choice for:project]; }];
    status.fixed = @{@"name": @"Status", @"help": @"Only your labelled tickets in the one picked start by themselves"};
    status.shown = ^BOOL { return [weakSelf projectKept:project] != nil; };
    AppStatus *now = [AppStatus statusWithKey:[@"pulling-now:" stringByAppendingString:project] title:@"Now"
                                          now:^NSDictionary * { return [weakSelf nowFor:project]; }
                                        press:^{ [weakSelf act:project]; }];
    NSString *foot = [NSString stringWithFormat:@"While %@ is Trusted and this Mac is awake, Whozmove starts each ticket "
                      @"assigned to you and labelled %@, in the folder its Workspace says, as soon as it's free and "
                      @"your gear has room. This Mac marks the tickets it starts as \"%@\". It never stops a "
                      @"conversation it started.", name, kPullingLabel, self.markName];
    AppGroup *group = [AppGroup groupWithTitle:@"Starting tickets for you" rows:@[from, status, now] foot:foot order:40];
    // Its tracker is read only while this page is the one open.
    group.seen = ^{ [weakSelf readFor:project]; };
    return @[group];
}

// What the page says, read again where it's due: your projects on each site, the picked one's statuses, and, once
// everything before them would let a ticket start, your labelled tickets.
- (void)readFor:(NSString *)project {
    for (id<Tracker> tracker in self.pullingTrackers) {
        if (tracker.signInState != TrackerSignedIn) continue;
        for (NSString *site in tracker.sites) [self groupsOf:tracker site:site read:YES];
    }
    NSDictionary *mine = [self projectKept:project];
    id<Tracker> tracker = mine ? [self tracker:mine[@"tracker"]] : nil;
    if (tracker) [self statesOf:tracker site:mine[@"site"] group:mine[@"group"] read:YES];
    if ([[self saidNowFor:project][@"tickets"] isEqual:@YES]) [self nextFor:project read:YES];
}

// Your Jira projects on each site you're signed in to, read as the page asks (kept ten minutes), each once: one another
// project here takes tickets from already can't be picked, and says which; and None.
- (NSArray *)fromChoicesFor:(NSString *)project {
    NSMutableArray *choices = [NSMutableArray array];
    NSDictionary *mine = [self projectKept:project];
    NSSet *givenHere = [self groupsGivenIn:project];
    for (id<Tracker> tracker in self.pullingTrackers) {
        if (tracker.signInState != TrackerSignedIn) continue;
        for (NSString *site in tracker.sites) {
            NSDictionary *read = [self groupsOf:tracker site:site read:NO];
            for (TicketGroup *group in read[@"groups"] ?: @[]) {
                NSString *choice = [@[tracker.trackerName, site, group.groupId] componentsJoinedByString:@"|"];
                NSString *takenBy = [self projectTaking:group.groupId tracker:tracker.trackerName site:site
                                                besides:project];
                NSMutableDictionary *each = [@{@"id": choice,
                    @"name": [NSString stringWithFormat:@"%@, %@", group.groupId, group.name ?: group.groupId],
                    @"help": takenBy ? [NSString stringWithFormat:@"%@ takes tickets from %@ already",
                                        takenBy.lastPathComponent, group.groupId]
                           : tracker.sites.count > 1 ? site : @""} mutableCopy];
                if (takenBy) each[@"enabled"] = @NO;
                each[@"here"] = @([givenHere containsObject:group.groupId]);
                [choices addObject:each];
            }
        }
    }
    // Those whose tickets conversations here work come first, then the rest, each as its tracker gave them.
    [choices sortWithOptions:NSSortStable usingComparator:^NSComparisonResult(NSDictionary *a, NSDictionary *b) {
        return [b[@"here"] compare:a[@"here"]];
    }];
    for (NSMutableDictionary *each in choices) [each removeObjectForKey:@"here"];
    // The one picked, kept, whether or not it's read now (signed out, or gone from the list): said as kept.
    NSString *picked = [self fromPickedFor:project];
    if (mine && ![[choices valueForKey:@"id"] containsObject:picked])
        [choices insertObject:@{@"id": picked, @"name": [NSString stringWithFormat:@"%@, %@", mine[@"group"],
                                                        mine[@"groupName"]],
                                @"help": @"Picked; not among your projects as last read"} atIndex:0];
    [choices addObject:@{@"id": @"none", @"name": @"None", @"help": @"Whozmove starts no ticket by itself here"}];
    return choices;
}

- (NSString *)fromPickedFor:(NSString *)project {
    NSDictionary *mine = [self projectKept:project];
    return mine ? [@[mine[@"tracker"], mine[@"site"], mine[@"group"]] componentsJoinedByString:@"|"] : @"none";
}

// The Jira projects of the tickets conversations in a project work on, by the rows (their tickets' first group).
- (NSSet<NSString *> *)groupsGivenIn:(NSString *)project {
    NSMutableSet *groups = [NSMutableSet set];
    for (Row *row in self.rowsSeen) {
        NSString *root = AsText(row.git[@"mainRoot"]) ?: AsText(row.git[@"root"]);
        if (!root || ![RealPath(root) isEqual:project]) continue;
        NSString *group = AsText(AsRecord(AsList(AsRecord(row.ticket[@"bound"])[@"groups"]).firstObject)[@"id"]);
        if (group) [groups addObject:group];
    }
    return groups;
}

// The row above the choices while there's something to say about the list: being read, not read (why), not signed in,
// none to see, or more than were read.
- (NSDictionary *)fromFixedFor:(NSString *)project {
    NSArray *trackers = self.pullingTrackers;
    BOOL signedIn = NO, reading = NO, any = NO, more = NO;
    NSString *why = nil;
    for (id<Tracker> tracker in trackers) {
        if (tracker.signInState != TrackerSignedIn) continue;
        signedIn = YES;
        for (NSString *site in tracker.sites) {
            NSDictionary *read = [self groupsOf:tracker site:site read:NO];
            // Not read yet, as the page has only just opened: being read.
            if (!read[@"at"] && !read[@"groups"]) reading = YES;
            if ([read[@"groups"] count]) any = YES;
            TrackerAnswer *answer = read[@"answer"];
            if (answer && !answer.ok) why = answer.why;
            if (answer.more) more = YES;
        }
    }
    NSString *tracker = [trackers.firstObject trackerName] ?: @"your tracker";
    NSString *help = !trackers.count ? @"No tracker here can start tickets by themselves"
        : !signedIn ? [NSString stringWithFormat:@"Sign in to %@ to see your projects: Now has Sign In", tracker]
        : reading ? [NSString stringWithFormat:@"Reading your %@ projects…", tracker]
        : why && !any ? [NSString stringWithFormat:@"Couldn't read your %@ projects: %@. Now has Try Again", tracker, why]
        : !any ? [NSString stringWithFormat:@"No %@ projects you can see", tracker]
        : more ? [NSString stringWithFormat:@"More of your %@ projects than one read lists: these are the first, as %@ "
                                            @"lists them", tracker, tracker] : nil;
    return help ? @{@"name": @"Tickets from", @"help": help} : nil;
}

// What's read of your projects on a site, read again where it's due when `read` says so (only while the page is open).
- (NSDictionary *)groupsOf:(id<Tracker>)tracker site:(NSString *)site read:(BOOL)again {
    NSString *key = [NSString stringWithFormat:@"%@ %@", tracker.trackerName, site];
    NSMutableDictionary *read = self.groupsRead[key];
    if (!again || read[@"reading"] || (read[@"at"] && [read[@"at"] timeIntervalSinceNow] > -kGroupsKept)) return read;
    read = read ?: [NSMutableDictionary dictionary];
    read[@"reading"] = @YES;
    self.groupsRead[key] = read;
    [tracker groupsOn:site done:^(NSArray<TicketGroup *> *groups, TrackerAnswer *answer) {
        [read removeObjectForKey:@"reading"];
        read[@"answer"] = answer;
        // One that didn't answer is asked again a minute on, as the page next asks.
        read[@"at"] = answer.ok ? NSDate.date : [NSDate dateWithTimeIntervalSinceNow:60 - kGroupsKept];
        if (answer.ok) read[@"groups"] = groups;
    }];
    return read;
}

- (NSString *)projectTaking:(NSString *)group tracker:(NSString *)tracker site:(NSString *)site besides:(NSString *)project {
    NSDictionary *projects = AsRecord(self.kept[@"projects"]);
    for (NSString *other in projects) {
        NSDictionary *p = projects[other];
        if (![other isEqual:project] && [p[@"group"] isEqual:group] && [p[@"tracker"] isEqual:tracker]
            && [p[@"site"] isEqual:site])
            return other;
    }
    return nil;
}

// Your press, after its before and after: the Jira project the project's tickets come from, or None.
- (void)pickFrom:(NSString *)choice for:(NSString *)project {
    NSArray *parts = [choice componentsSeparatedByString:@"|"];
    if ([choice isEqual:@"none"]) return [self setProject:project to:nil];
    if (parts.count != 3) return;
    id<Tracker> tracker = [self tracker:parts[0]];
    if (!tracker || [self projectTaking:parts[2] tracker:parts[0] site:parts[1] besides:project]) return;
    NSString *name = parts[2];
    for (TicketGroup *group in [self groupsOf:tracker site:parts[1] read:NO][@"groups"] ?: @[])
        if ([group.groupId isEqual:parts[2]]) name = group.name ?: name;
    [self setProject:project to:@{@"tracker": parts[0], @"site": parts[1], @"group": parts[2], @"groupName": name}];
}

- (NSArray *)statusChoicesFor:(NSString *)project {
    NSDictionary *mine = [self projectKept:project];
    NSMutableArray *choices = [@[@{@"id": @"any", @"name": @"Any that isn't done"}] mutableCopy];
    id<Tracker> tracker = mine ? [self tracker:mine[@"tracker"]] : nil;
    NSDictionary *read = tracker ? [self statesOf:tracker site:mine[@"site"] group:mine[@"group"] read:NO] : nil;
    for (NSDictionary *state in read[@"states"] ?: @[])
        [choices addObject:@{@"id": state[@"id"], @"name": state[@"name"]}];
    // The one picked, as kept, while it isn't read: said as kept.
    NSDictionary *picked = AsRecord(mine[@"status"]);
    if (picked && ![[choices valueForKey:@"id"] containsObject:picked[@"id"]])
        [choices addObject:@{@"id": picked[@"id"], @"name": picked[@"name"]}];
    return choices;
}

- (NSDictionary *)statesOf:(id<Tracker>)tracker site:(NSString *)site group:(NSString *)group read:(BOOL)again {
    NSString *key = [NSString stringWithFormat:@"%@ %@ %@", tracker.trackerName, site, group];
    NSMutableDictionary *read = self.statesRead[key];
    if (!again || read[@"reading"] || (read[@"at"] && [read[@"at"] timeIntervalSinceNow] > -kGroupsKept)) return read;
    read = read ?: [NSMutableDictionary dictionary];
    read[@"reading"] = @YES;
    self.statesRead[key] = read;
    [tracker statesIn:group site:site done:^(NSArray<NSDictionary *> *states, TrackerAnswer *answer) {
        [read removeObjectForKey:@"reading"];
        read[@"at"] = answer.ok ? NSDate.date : [NSDate dateWithTimeIntervalSinceNow:60 - kGroupsKept];
        if (answer.ok) read[@"states"] = states;
    }];
    return read;
}

- (void)pickStatus:(NSString *)choice for:(NSString *)project {
    NSMutableDictionary *mine = [[self projectKept:project] mutableCopy];
    if (!mine) return;
    if ([choice isEqual:@"any"]) [mine removeObjectForKey:@"status"];
    else {
        NSDictionary *found = nil;
        for (NSDictionary *each in [self statusChoicesFor:project]) if ([each[@"id"] isEqual:choice]) found = each;
        if (!found) return;
        mine[@"status"] = found;
    }
    [self setProject:project to:mine];
}

#pragma mark Now

// The facts Now says from: the sign-in, the level, the pick, the gear, who waits on you, and, once those would let a
// ticket start, what's read of your tickets (read at most every five minutes, only while the page is open).
- (NSDictionary *)saidNowFor:(NSString *)project {
    NSDictionary *mine = [self projectKept:project];
    id<Tracker> tracker = mine ? [self tracker:mine[@"tracker"]] : self.pullingTrackers.firstObject;
    NSMutableDictionary *facts = [@{@"name": project.lastPathComponent, @"trusted": @([self trusted:project]),
                                    @"picked": @(mine != nil), @"tracker": tracker.trackerName ?: NSNull.null,
                                    @"signedIn": @(tracker.signInState == TrackerSignedIn)} mutableCopy];
    for (NSString *site in tracker.sites) {
        TrackerAnswer *answer = [self groupsOf:tracker site:site read:NO][@"answer"];
        if (answer && !answer.ok) facts[@"projectsUnread"] = answer.why ?: @"it didn't answer";
    }
    NSDictionary *gear = self.usage.gear;
    if (!gear) facts[self.usage.gearSwitchedOn ? @"unmeasured" : @"gearOff"] = @YES;
    else if (gear[@"gear"] == NSNull.null) facts[@"noGear"] = @YES;
    else {
        if (AsNumber(gear[@"room"])) facts[@"room"] = gear[@"room"];
        if ([gear[@"limit"] isEqual:@YES]) facts[@"limit"] = @YES;
    }
    NSInteger waiting = 0;
    for (Row *row in self.rowsSeen) if (AgentAsksYou(row)) waiting++;
    facts[@"waitingOnYou"] = @(waiting);
    NSDictionary *next = [self nextFor:project read:NO];
    if (!next[@"at"]) facts[@"reading"] = @YES;
    if (next[@"unread"]) facts[@"unread"] = next[@"unread"];
    if (next[@"next"]) facts[@"next"] = next[@"next"];
    if ([next[@"more"] isEqual:@YES]) facts[@"more"] = @YES;
    return PullingNow(facts);
}

// Turn On Usage Gear opens Settings, where its switch is, for your press there (AppStatus's `opens`).
- (NSDictionary *)nowFor:(NSString *)project {
    NSDictionary *said = [self saidNowFor:project];
    return @{@"said": said[@"said"], @"ok": said[@"ok"] ?: @NO, @"button": said[@"button"] ?: NSNull.null,
             @"opens": [said[@"act"] isEqual:@"gearOn"] ? @"settings" : NSNull.null};
}

- (NSDictionary *)nextFor:(NSString *)project read:(BOOL)again {
    NSMutableDictionary *next = self.nexts[project];
    if (!again || next[@"reading"] || (next[@"at"] && [next[@"at"] timeIntervalSinceNow] > -kNextKept)) return next;
    next = [NSMutableDictionary dictionaryWithDictionary:next ?: @{}];
    next[@"reading"] = @YES;
    self.nexts[project] = next;
    [self readNextFor:project into:next];
    return next;
}

// The tickets conversations here have, running or closed, so one never gets two.
- (NSSet<NSString *> *)ticketsHere {
    NSMutableSet *keys = [NSMutableSet set];
    for (Row *row in self.rowsSeen)
        for (NSString *kind in @[@"bound", @"offer"]) {
            NSString *key = AsText(AsRecord(row.ticket[kind])[@"key"]);
            if (key) [keys addObject:key];
        }
    return keys;
}

// Your labelled tickets in its Jira project, page by page, until one has no conversation here, then where it would
// start (TicketRoutes) and whether that folder is trusted and free.
- (void)readNextFor:(NSString *)project into:(NSMutableDictionary *)next {
    NSDictionary *mine = [self projectKept:project];
    id<Tracker> tracker = [self tracker:mine[@"tracker"]];
    void (^ended)(NSDictionary *) = ^(NSDictionary *found) {
        [next removeAllObjects];
        [next addEntriesFromDictionary:found];
        next[@"at"] = NSDate.date;
    };
    if (![tracker respondsToSelector:@selector(yours:label:state:site:after:done:)]) return ended(@{});
    NSSet *here = self.ticketsHere;
    NSString *status = AsText(AsRecord(mine[@"status"])[@"id"]);
    __weak typeof(self) weakSelf = self;
    __block NSInteger pages = 0;
    __block void (^page)(NSString *) = nil;
    page = ^(NSString *after) {
        [tracker yours:mine[@"group"] label:kPullingLabel state:status site:mine[@"site"] after:after
                  done:^(NSArray<Ticket *> *tickets, TrackerAnswer *answer) {
            pages++;
            if (!answer.ok) {
                page = nil;
                ended(@{@"unread": answer.why ?: @"it didn't answer"});
                // Read again a minute on, or at once on Try Again.
                next[@"at"] = [NSDate dateWithTimeIntervalSinceNow:60 - kNextKept];
                return;
            }
            for (Ticket *ticket in tickets) {
                if ([here containsObject:ticket.key] || ![ticket.labels containsObject:kPullingLabel]) continue;
                page = nil;
                return [weakSelf placeOf:ticket in:project tracker:tracker done:^(NSDictionary *where) {
                    ended(@{@"next": where});
                }];
            }
            if (answer.nextPage && pages < kPagesMost) return page(answer.nextPage);
            page = nil;
            ended(answer.nextPage ? @{@"more": @YES} : @{});
        }];
    };
    page(nil);
}

// Where a ticket would start, and what holds it: {key, where, why, heldBy, heldEnded, holder, holderPid}.
- (void)placeOf:(Ticket *)ticket in:(NSString *)project tracker:(id<Tracker>)tracker
           done:(void (^)(NSDictionary *where))done {
    id<TicketRoutes> routes = self.routes;
    void (^placed)(NSDictionary *) = ^(NSDictionary *place) {
        NSString *kind = AsText(place[@"kind"]), *folder = AsText(place[@"folder"]);
        NSString *where = [kind isEqual:@"folder"] ? folder.lastPathComponent
                        : [kind isEqual:@"here"] ? project.lastPathComponent : ticket.key.lowercaseString;
        NSMutableDictionary *out = [@{@"key": ticket.key, @"where": where ?: @""} mutableCopy];
        if (AsText(place[@"why"])) out[@"why"] = place[@"why"];
        NSString *in = [kind isEqual:@"folder"] ? folder : [kind isEqual:@"here"] ? project : nil;
        // A folder another conversation is open in holds it, and one that has ended there only while its ticket isn't
        // done, as one conversation lasts a ticket until it's done.
        for (Row *row in self.rowsSeen) {
            if (!in || ![RealPath(row.cwd ?: @"") isEqual:RealPath(in)]) continue;
            NSDictionary *bound = AsRecord(row.ticket[@"bound"]);
            NSString *kind = AsText(AsRecord(bound[@"state"])[@"kind"]);
            BOOL ended = [self.core hasEnded:row];
            if (ended && (!bound || [kind isEqual:@"done"] || [kind isEqual:@"dropped"])) continue;
            out[@"heldBy"] = AsText(bound[@"key"]) ?: row.name ?: @"a conversation";
            if (ended) out[@"heldEnded"] = @YES;
            out[@"holder"] = row.sessionId ?: @"";
            out[@"holderPid"] = @(row.pid);
            break;
        }
        // Trust as the agent records it, for the folder it would start in (a new worktree by its repo).
        id<AgentStarts> agent = [self.core agentsThat:@protocol(AgentStarts)].firstObject;
        NSString *checked = in ?: project;
        if (!agent || out[@"why"]) return done(out);
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            BOOL trusted = [agent folderTrusted:checked];
            dispatch_async(dispatch_get_main_queue(), ^{
                if (!trusted) {
                    out[@"why"] = @"untrusted";
                    out[@"where"] = checked.lastPathComponent;
                    out[@"folder"] = checked;
                }
                done(out);
            });
        });
    };
    if (!routes) return placed(@{@"kind": @"own"});
    [routes placeOf:ticket.key tracker:tracker.trackerName site:ticket.site inProject:project done:placed];
}

// Now's button: its way forward, for the reason it says.
- (void)act:(NSString *)project {
    NSDictionary *mine = [self projectKept:project];
    NSDictionary *said = [self saidNowFor:project], *next = self.nexts[project][@"next"];
    NSString *act = AsText(said[@"act"]);
    id<Tracker> tracker = mine ? [self tracker:mine[@"tracker"]] : self.pullingTrackers.firstObject;
    if ([act isEqual:@"trust"]) [self.levels openLevelsFor:project];
    else if ([act isEqual:@"signIn"]) [tracker signIn:^(TrackerSignIn state, NSString *why) {}];
    else if ([act isEqual:@"usage"]) [self.usage showUsageCard];
    // The conversations that wait on you are on the list, which the panel turns back to.
    else if ([act isEqual:@"list"]) [self.core.window turnOver:NO then:^{}];
    else if ([act isEqual:@"readAgain"]) {
        // Read afresh at once: what failed, your projects or your tickets.
        [self.groupsRead removeAllObjects];
        [self.nexts removeObjectForKey:project];
        [self readFor:project];
    } else if ([act isEqual:@"openTicket"] && AsText(next[@"key"]))
        OpenInWebBrowser([NSURL URLWithString:[tracker linkFor:next[@"key"] site:mine[@"site"]] ?: @""]);
    else if ([act isEqual:@"newThere"])
        [(id<NewConversations>)[self.core moduleThat:@protocol(NewConversations)]
            openStartIn:AsText(next[@"folder"]) ?: project];
    else if ([act isEqual:@"showHolder"]) {
        // A conversation at work there comes forward; one that has ended is on the list, where the panel turns back to.
        if ([next[@"heldEnded"] isEqual:@YES]) [self.core.window turnOver:NO then:^{}];
        else if (AsText(next[@"holder"]).length)
            [self.core.focus open:@{@"sessionId": next[@"holder"], @"pid": next[@"holderPid"] ?: @0}];
    }
    PanelLog(@"Pulling: %@'s Now pressed (%@)", project.lastPathComponent, act ?: @"nothing");
}

#pragma mark Give to Whozmove, on the new conversation card

- (NSDictionary<NSString *, void (^)(NSDictionary *)> *)messages {
    __weak typeof(self) weakSelf = self;
    return @{@"pullingGiveAsk": ^(NSDictionary *msg) { [weakSelf giveAsk:msg]; },
             @"pullingGive": ^(NSDictionary *msg) { [weakSelf press:msg]; }};
}

// The card's button, by what it said it does: give it, read it again, or sign in again and then read it again.
- (void)press:(NSDictionary *)msg {
    NSString *act = AsText(msg[@"act"]);
    if ([act isEqual:@"ask"]) return [self giveAsk:msg];
    if ([act isEqual:@"signIn"]) {
        id<Tracker> tracker = [self tracker:AsText(msg[@"tracker"])];
        if (!tracker || !self.levels) return;
        __weak typeof(self) weakSelf = self;
        return [tracker signIn:^(TrackerSignIn state, NSString *why) { [weakSelf giveAsk:msg]; }];
    }
    [self give:msg];
}

- (void)answerGive:(NSDictionary *)answer {
    if (self.answered) return self.answered(answer);
    [self.core.page call:@"pullingGiveSaid" with:@[answer]];
}

// The card's ask ({asked, folder, tracker, site, key}): what Give to Whozmove would do with its ticket, said as it's
// read, then once it is.
- (void)giveAsk:(NSDictionary *)msg {
    [self giveFacts:msg working:NO failed:nil done:^(NSDictionary *facts) {}];
}

- (void)giveFacts:(NSDictionary *)msg working:(BOOL)working failed:(TrackerAnswer *)failed
             done:(void (^)(NSDictionary *facts))done {
    NSNumber *asked = AsNumber(msg[@"asked"]);
    NSString *folder = AsText(msg[@"folder"]), *key = AsText(msg[@"key"]), *site = AsText(msg[@"site"]);
    id<Tracker> tracker = [self tracker:AsText(msg[@"tracker"])];
    if (!asked) return;
    NSString *project = folder.isAbsolutePath ? RealPath(ProjectRoot(folder)) : nil;
    // Offered only while a project can start tickets at all, for a tracker that can label one.
    if (!self.levels || ![self.pullingTrackers containsObject:tracker] || !key.length || !site.length) {
        [self answerGive:@{@"asked": asked, @"offered": @NO}];
        return done(nil);
    }
    NSMutableDictionary *facts = [@{@"key": key, @"projectName": project.lastPathComponent ?: @"this project"}
                                  mutableCopy];
    if (!working && !failed)
        [self answerGive:[self said:Merged(facts, @{@"reading": @YES}) asked:asked]];
    [tracker read:key site:site done:^(Ticket *ticket, TrackerAnswer *read) {
        if (!ticket) {
            facts[@"unread"] = read.why ?: @"it didn't answer";
            [self answerGive:[self said:facts asked:asked]];
            return done(nil);
        }
        [tracker yourIdOn:site done:^(NSString *you, TrackerAnswer *who) {
            NSString *holder = ticket.assignedTo.personId;
            facts[@"holder"] = !holder.length ? @"none" : [holder isEqual:you] ? @"you" : @"other";
            if (ticket.assignedTo.name) facts[@"holderName"] = ticket.assignedTo.name;
            facts[@"labelled"] = @([ticket.labels containsObject:kPullingLabel]);
            NSString *group = ticket.groups.firstObject.groupId;
            if (group) facts[@"group"] = group;
            // The project that takes tickets from its Jira project, the card's own first: it starts there.
            NSDictionary *mine = project ? [self projectKept:project] : nil;
            BOOL here = [mine[@"group"] isEqual:group] && [mine[@"site"] isEqual:site]
                        && [mine[@"tracker"] isEqual:tracker.trackerName];
            NSString *takenBy = here ? project : group ? [self projectTaking:group tracker:tracker.trackerName site:site
                                                                     besides:@""] : nil;
            facts[@"picked"] = @(takenBy != nil);
            facts[@"starting"] = @(takenBy && [self trusted:takenBy]);
            if (takenBy) facts[@"takenBy"] = takenBy.lastPathComponent;
            if (!you) facts[@"unread"] = who.why ?: @"couldn't tell who you are";
            if (working) facts[@"working"] = @YES;
            if (failed) facts[@"failed"] = failed.why ?: @"it didn't answer";
            if (failed.end == TrackerEndSignIn || failed.end == TrackerEndAsksMac) facts[@"signIn"] = @YES;
            [self answerGive:[self said:facts asked:asked]];
            done(facts);
        }];
    }];
}

- (NSDictionary *)said:(NSDictionary *)facts asked:(NSNumber *)asked {
    NSMutableDictionary *said = [PullingGiveSays(facts) mutableCopy];
    said[@"asked"] = asked;
    said[@"offered"] = @YES;
    return said;
}

// Your press of Give to Whozmove (or Take It for Whozmove): the ticket read again, then labelled, and assigned to you
// when no one has it; never one someone else has.
- (void)give:(NSDictionary *)msg {
    NSNumber *asked = AsNumber(msg[@"asked"]);
    id<Tracker> tracker = [self tracker:AsText(msg[@"tracker"])];
    NSString *key = AsText(msg[@"key"]), *site = AsText(msg[@"site"]);
    if (!asked || !tracker || !self.levels) return;
    [self giveFacts:msg working:YES failed:nil done:^(NSDictionary *facts) {
        if (!facts || [facts[@"holder"] isEqual:@"other"] || facts[@"unread"]) return;
        BOOL assign = [facts[@"holder"] isEqual:@"none"];
        [tracker label:key site:site with:kPullingLabel assignToYou:assign done:^(Ticket *ticket, TrackerAnswer *answer) {
            if (!answer.ok) {
                PanelLog(@"Pulling: couldn't label %@ (%ld)", key, (long)answer.end);
                return (void)[self giveFacts:msg working:NO failed:answer done:^(NSDictionary *again) {}];
            }
            PanelLog(@"Pulling: %@ given to Whozmove%@", key, assign ? @", assigned to you" : @"");
            NSString *line = PullingGiven(facts);
            [self.givenSaid addObject:@{@"key": key, @"text": line, @"at": NSDate.date}];
            [self answerGive:@{@"asked": asked, @"offered": @YES, @"given": @YES, @"line": line}];
        }];
    }];
}

// What Give to Whozmove did, as the card closes: answering your press, so it's said at once, with a tick, and goes by
// itself once seen (a minute at most).
- (NSArray<Notice *> *)notices {
    [self.givenSaid filterUsingPredicate:[NSPredicate predicateWithBlock:^BOOL(NSDictionary *said, NSDictionary *b) {
        return [said[@"at"] timeIntervalSinceNow] > -60;
    }]];
    NSMutableArray *out = [NSMutableArray array];
    for (NSDictionary *said in self.givenSaid) {
        Notice *notice = [Notice noticeWithKey:[@"given:" stringByAppendingString:said[@"key"]] level:NoticeGoodToKnow
                                          text:said[@"text"]];
        notice.since = [NSString stringWithFormat:@"%.0f", [said[@"at"] timeIntervalSince1970]];
        notice.answersYou = YES;
        notice.done = YES;
        notice.closes = YES;
        [out addObject:notice];
    }
    return out;
}

@end
