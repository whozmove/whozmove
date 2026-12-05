// PullingPrints: --print-pulling, the pulling module driven as Settings and the card would drive it, step by step,
// with stand-ins of its own (a made-up tracker, "Sample", on acme.example; a project's level; where each ticket goes;
// your gear), in a throwaway home only, against a made-up repo the test makes: Settings' group in each of its states,
// a Jira project picked after its before and after, a status, Now with each reason it gives and what it would start
// next, Give to Whozmove in each of its states and a press, what a new ticket is given, what's kept and read back, and
// panel.log. Then its plain functions, case by case (`plain`).
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "PullingModule.h"
#import "Pulling.h"
#import "Core.h"
#import "Files.h"
#import "Notice.h"
#import "Printing.h"
#import "Row.h"
#include <sys/stat.h>

// A made-up tracker: two projects, two statuses, your labelled tickets PAY-160 to PAY-166 five a page, and tickets read
// one at a time (yours, one unassigned, Ana's, one labelled already, one it can't read). `out` signs it out, `fail`
// makes its next read of projects and its next label fail, `readonly` makes its next label fail for a sign-in that
// reads only, `kim` makes the account signed in another's, and `noread` makes its next search for your tickets fail.
@interface PullingSampleTracker : NSObject <Tracker>
@property BOOL out, fail, kim, readonly, noread;
@property (strong) NSMutableDictionary<NSString *, NSArray *> *labels;
@property (strong) NSMutableDictionary<NSString *, NSString *> *holders;
@property (strong) NSMutableArray<NSString *> *asked;
@end

@implementation PullingSampleTracker
- (NSString *)trackerName { return @"Sample"; }
- (NSString *)signInName { return @"Sample"; }
- (TrackerSignIn)signInState { return self.out ? TrackerSignedOut : TrackerSignedIn; }
- (NSArray<NSString *> *)sites { return self.out ? @[] : @[@"acme.example"]; }
- (void)findSites:(void (^)(NSArray<NSString *> *))done { done(self.sites); }
- (NSString *)signInWhy { return nil; }
- (NSString *)adminAsk { return nil; }
- (void)signIn:(void (^)(TrackerSignIn, NSString *))done {
    [self.asked addObject:@"signIn"];
    done(self.signInState, nil);
}
- (void)cancelSignIn {}
- (void)signOut {}
- (NSString *)keyIn:(NSString *)text site:(NSString **)site { return nil; }
- (NSString *)linkFor:(NSString *)key site:(NSString *)site {
    return [NSString stringWithFormat:@"https://%@/t/%@", site, key];
}
- (void)search:(NSString *)words done:(TicketsDone)done { done(@[], [TrackerAnswer done]); }
- (void)take:(NSString *)stepId of:(NSString *)key site:(NSString *)site note:(NSString *)note
      fields:(NSDictionary *)fields done:(TicketDone)done { done(nil, [TrackerAnswer done]); }
- (void)addNote:(NSString *)note to:(NSString *)key site:(NSString *)site done:(void (^)(TrackerAnswer *))done {
    done([TrackerAnswer done]);
}
- (void)newTicketOptions:(NSString *)group site:(NSString *)site done:(void (^)(NSDictionary *, TrackerAnswer *))done {
    done(nil, [TrackerAnswer done]);
}
- (void)create:(NSDictionary *)draft site:(NSString *)site done:(TicketDone)done { done(nil, [TrackerAnswer done]); }

- (Ticket *)ticket:(NSString *)key {
    Ticket *ticket = [Ticket new];
    ticket.tracker = @"Sample";
    ticket.site = @"acme.example";
    ticket.key = key;
    ticket.title = [@"Made-up words of " stringByAppendingString:key];
    TicketGroup *project = [TicketGroup new];
    project.groupId = [key componentsSeparatedByString:@"-"].firstObject;
    ticket.groups = @[project];
    NSString *holder = self.holders[key];
    if (holder.length) {
        TicketPerson *person = [TicketPerson new];
        person.personId = holder;
        person.name = [holder isEqual:@"me"] ? @"Sam" : @"Ana";
        ticket.assignedTo = person;
    }
    ticket.labels = self.labels[key] ?: @[];
    return ticket;
}

- (void)read:(NSString *)key site:(NSString *)site done:(TicketDone)done {
    [self.asked addObject:[@"read " stringByAppendingString:key]];
    if ([key isEqual:@"PAY-999"]) return done(nil, [TrackerAnswer end:TrackerEndNotFound why:@"No such ticket"]);
    done([self ticket:key], [TrackerAnswer done]);
}

- (void)groupsOn:(NSString *)site done:(void (^)(NSArray<TicketGroup *> *, TrackerAnswer *))done {
    [self.asked addObject:@"projects"];
    if (self.fail) {
        self.fail = NO;
        return done(@[], [TrackerAnswer end:TrackerEndFailed why:@"Couldn't reach it"]);
    }
    NSMutableArray *groups = [NSMutableArray array];
    for (NSArray *each in @[@[@"PAY", @"Payments"], @[@"WEB", @"Website"]]) {
        TicketGroup *group = [TicketGroup new];
        group.groupId = each[0];
        group.name = each[1];
        group.kind = @"project";
        [groups addObject:group];
    }
    done(groups, [TrackerAnswer done]);
}

- (void)statesIn:(NSString *)group site:(NSString *)site done:(void (^)(NSArray<NSDictionary *> *, TrackerAnswer *))done {
    [self.asked addObject:[@"statuses " stringByAppendingString:group]];
    done(@[@{@"id": @"1", @"name": @"To Do"}, @{@"id": @"2", @"name": @"Doing"}], [TrackerAnswer done]);
}

- (void)yours:(NSString *)group label:(NSString *)label state:(NSString *)stateId site:(NSString *)site
        after:(NSString *)page done:(TicketsDone)done {
    [self.asked addObject:[NSString stringWithFormat:@"yours %@ %@%@%@", group, label,
                           stateId ? [@" in " stringByAppendingString:stateId] : @"",
                           page ? [@" after " stringByAppendingString:page] : @""]];
    if (self.noread) {
        self.noread = NO;
        return done(@[], [TrackerAnswer end:TrackerEndFailed why:@"Couldn't reach it"]);
    }
    NSMutableArray *keys = [NSMutableArray array];
    for (NSString *key in [self.labels.allKeys sortedArrayUsingSelector:@selector(compare:)])
        if ([self.labels[key] containsObject:label] && [self.holders[key] isEqual:@"me"] && [key hasPrefix:group]
            && (!stateId || [stateId isEqual:@"1"]))
            [keys addObject:key];
    NSInteger from = page.integerValue, to = MIN((NSInteger)keys.count, from + 5);
    NSMutableArray *found = [NSMutableArray array];
    for (NSInteger i = from; i < to; i++) [found addObject:[self ticket:keys[i]]];
    TrackerAnswer *answer = [TrackerAnswer done];
    if (to < (NSInteger)keys.count) answer.nextPage = [NSString stringWithFormat:@"%ld", (long)to];
    done(found, answer);
}

- (void)yourIdOn:(NSString *)site done:(void (^)(NSString *, TrackerAnswer *))done {
    done(self.kim ? @"kim" : @"me", [TrackerAnswer done]);
}

- (void)label:(NSString *)key site:(NSString *)site with:(NSString *)label assignToYou:(BOOL)assign
         done:(TicketDone)done {
    [self.asked addObject:[NSString stringWithFormat:@"label %@ %@%@", key, label, assign ? @", assigned to you" : @""]];
    if (self.fail) {
        self.fail = NO;
        return done(nil, [TrackerAnswer end:TrackerEndFailed why:@"Couldn't reach it"]);
    }
    if (self.readonly) {
        self.readonly = NO;
        return done(nil, [TrackerAnswer end:TrackerEndSignIn why:@"This sign-in may only read tickets"]);
    }
    self.labels[key] = [(self.labels[key] ?: @[]) arrayByAddingObject:label];
    if (assign && !self.holders[key].length) self.holders[key] = @"me";
    done([self ticket:key], [TrackerAnswer done]);
}
@end

// A project's level, as a module that keeps each project's level would: Trusted or not, by project.
@interface PullingSampleLevels : NSObject <ProjectLevels>
@property (strong) NSMutableSet<NSString *> *trusted;
@property (strong) NSMutableArray<NSString *> *opened;
@end

@implementation PullingSampleLevels
- (NSDate *)trustedAt:(NSString *)project { return [self.trusted containsObject:project] ? NSDate.date : nil; }
- (void)openLevelsFor:(NSString *)project { [self.opened addObject:project.lastPathComponent]; }
@end

// The usage module's gear, as it gives it: nil while Usage Gear is off or your usage isn't measured yet, and how many
// times its card was shown.
@interface PullingSampleUsage : NSObject <GearFacts>
@property (copy) NSDictionary *facts;
@property BOOL on;
@property NSInteger shown;
@end

@implementation PullingSampleUsage
- (NSDictionary *)gear { return self.on ? self.facts : nil; }
- (BOOL)gearSwitchedOn { return self.on; }
- (void)showUsageCard { self.shown++; }
@end

// Where a ticket goes: PAY-160 its own worktree, PAY-161 the checkout worktree, PAY-162 no Workspace, anything else
// the project's folder.
@interface PullingSampleRoutes : NSObject <TicketRoutes>
@property (copy) NSString *checkout;
@end

@implementation PullingSampleRoutes
- (void)placeOf:(NSString *)key tracker:(NSString *)tracker site:(NSString *)site inProject:(NSString *)project
           done:(void (^)(NSDictionary *))done {
    if ([key isEqual:@"PAY-160"]) return done(@{@"kind": @"own", @"set": @YES});
    if ([key isEqual:@"PAY-161"]) return done(@{@"kind": @"folder", @"folder": self.checkout, @"set": @YES});
    if ([key isEqual:@"PAY-162"]) return done(@{@"kind": @"own", @"why": @"noValue", @"set": @YES});
    done(@{@"kind": @"here", @"set": @YES});
}
@end

static NSString *Plain(NSString *text, NSString *repo) {
    NSString *base = RealPath(repo).stringByDeletingLastPathComponent;
    return [[text stringByReplacingOccurrencesOfString:base withString:@"<repos>"]
            stringByReplacingOccurrencesOfString:Home() withString:@"~"];
}

static NSString *JSONOf(id object) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:object ?: NSNull.null
                                                   options:NSJSONWritingSortedKeys | NSJSONWritingFragmentsAllowed |
                                                           NSJSONWritingWithoutEscapingSlashes
                                                     error:nil];
    return data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : @"(not JSON)";
}

static void Line(NSString *text, NSString *repo) {
    printf("%s\n", Plain(text, repo).UTF8String);
}

// Runs the main loop until what was set going has answered (every stand-in answers at once, the folder's trust off the
// main thread).
static void Settle(void) {
    for (int i = 0; i < 20; i++) [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.02]];
}

// The group on a project's page, as Settings would show it: each row, what it says, its choices and the one picked.
static void PrintGroup(PullingModule *module, NSString *project, NSString *repo) {
    NSArray<AppGroup *> *groups = [module settingsForProject:project];
    if (!groups.count) return Line(@"  no group", repo);
    for (AppGroup *group in groups) {
        Line([NSString stringWithFormat:@"  %@ (order %ld)", group.title, (long)group.order], repo);
        for (id row in group.rows) {
            if ([row isKindOfClass:AppChoice.class]) {
                AppChoice *choice = row;
                if (choice.shown && !choice.shown()) {
                    Line([NSString stringWithFormat:@"    %@: not shown", choice.title], repo);
                    continue;
                }
                NSMutableArray *names = [NSMutableArray array];
                for (NSDictionary *each in choice.choices())
                    [names addObject:[NSString stringWithFormat:@"%@%@%@%@", each[@"name"],
                                      [each[@"id"] isEqual:choice.picked()] ? @" (picked)" : @"",
                                      [each[@"enabled"] isEqual:@NO] ? @" (can't be picked)" : @"",
                                      [each[@"help"] length] ? [@": " stringByAppendingString:each[@"help"]] : @""]];
                Line([NSString stringWithFormat:@"    %@%@: %@", choice.title,
                      choice.fixed ? [NSString stringWithFormat:@" [%@]", choice.fixed[@"help"]] : @"",
                      [names componentsJoinedByString:@" | "]], repo);
            } else if ([row isKindOfClass:AppStatus.class]) {
                AppStatus *status = row;
                NSDictionary *now = status.now();
                Line([NSString stringWithFormat:@"    %@: %@%@%@%@", status.title, now[@"said"],
                      [now[@"ok"] isEqual:@YES] ? @" (all's well)" : @"",
                      now[@"button"] != NSNull.null ? [@", with " stringByAppendingString:now[@"button"]] : @"",
                      [now[@"opens"] isEqual:@"settings"] ? @", opening Settings" : @""], repo);
            }
        }
        Line([@"    foot: " stringByAppendingString:group.foot ?: @""], repo);
    }
}

static AppChoice *ChoiceOf(PullingModule *module, NSString *project, NSString *title) {
    for (id row in [module settingsForProject:project].firstObject.rows)
        if ([row isKindOfClass:AppChoice.class] && [((AppChoice *)row).title isEqual:title]) return row;
    return nil;
}

static AppStatus *NowOf(PullingModule *module, NSString *project) {
    for (id row in [module settingsForProject:project].firstObject.rows)
        if ([row isKindOfClass:AppStatus.class]) return row;
    return nil;
}

// The plain functions' cases: Now's every reason, Give to Whozmove's every state, a Mac's kind, and what's kept checked.
static void PrintPlain(void) {
    NSDictionary *ready = @{@"name": @"acme-shop", @"trusted": @YES, @"picked": @YES, @"tracker": @"Jira",
                            @"signedIn": @YES, @"room": @2, @"waitingOnYou": @0};
    NSMutableDictionary *(^with)(NSDictionary *) = ^NSMutableDictionary *(NSDictionary *more) {
        NSMutableDictionary *facts = [ready mutableCopy];
        [facts addEntriesFromDictionary:more];
        return facts;
    };
    NSArray *nows = @[
        @[@"signed out", with(@{@"signedIn": @NO, @"trusted": @NO})],
        @[@"at Ask me", with(@{@"trusted": @NO})], @[@"no project picked", with(@{@"picked": @NO})],
        @[@"your projects couldn't be read", with(@{@"picked": @NO, @"projectsUnread": @"Couldn't reach it"})],
        @[@"Usage Gear off", with(@{@"gearOff": @YES})],
        @[@"your usage not measured yet", with(@{@"unmeasured": @YES})],
        @[@"no gear", with(@{@"noGear": @YES})], @[@"at its limit", with(@{@"limit": @YES})],
        @[@"the gear full", with(@{@"room": @0})], @[@"5 wait on you", with(@{@"waitingOnYou": @5})],
        @[@"reading", with(@{@"reading": @YES})], @[@"couldn't read", with(@{@"unread": @"Couldn't reach it"})],
        @[@"no Workspace", with(@{@"next": @{@"key": @"PAY-162", @"why": @"noValue"}})],
        @[@"a Workspace with no folder", with(@{@"next": @{@"key": @"PAY-163", @"why": @"noFolder"}})],
        @[@"not trusted", with(@{@"next": @{@"key": @"PAY-160", @"where": @"acme-shop", @"why": @"untrusted"}})],
        @[@"its folder in use", with(@{@"next": @{@"key": @"PAY-161", @"where": @"checkout", @"heldBy": @"PAY-151"}})],
        @[@"its folder held by one that has ended", with(@{@"next": @{@"key": @"PAY-161", @"where": @"checkout",
                                                                     @"heldBy": @"PAY-151", @"heldEnded": @YES}})],
        @[@"its Workspace not read", with(@{@"next": @{@"key": @"PAY-164", @"why": @"unread"}})],
        @[@"what would start next", with(@{@"next": @{@"key": @"PAY-160", @"where": @"pay-160"}})],
        @[@"more than one look reads", with(@{@"more": @YES})], @[@"nothing waiting", ready]];
    for (NSArray *each in nows) printf("Now, %s: %s\n", [each[0] UTF8String], JSONOf(PullingNow(each[1])).UTF8String);
    NSDictionary *base = @{@"key": @"PAY-170", @"projectName": @"acme-shop", @"group": @"PAY"};
    NSMutableDictionary *(^give)(NSDictionary *) = ^NSMutableDictionary *(NSDictionary *more) {
        NSMutableDictionary *facts = [base mutableCopy];
        [facts addEntriesFromDictionary:more];
        return facts;
    };
    NSArray *gives = @[
        @[@"being read", give(@{@"reading": @YES})], @[@"not read", give(@{@"unread": @"No such ticket"})],
        @[@"yours, starting here", give(@{@"holder": @"you", @"starting": @YES})],
        @[@"unassigned, starting here", give(@{@"holder": @"none", @"starting": @YES})],
        @[@"Ana's", give(@{@"holder": @"other", @"holderName": @"Ana"})],
        @[@"someone's, no name", give(@{@"holder": @"other"})],
        @[@"labelled already, no project takes it", give(@{@"holder": @"you", @"labelled": @YES})],
        @[@"labelled already, starting", give(@{@"holder": @"you", @"labelled": @YES, @"picked": @YES,
                                                @"takenBy": @"acme-shop", @"starting": @YES})],
        @[@"labelled already, another project takes it, not Trusted",
          give(@{@"holder": @"you", @"labelled": @YES, @"picked": @YES, @"takenBy": @"acme-web"})],
        @[@"labelled, but unassigned", give(@{@"holder": @"none", @"labelled": @YES, @"starting": @YES})],
        @[@"picked, not Trusted", give(@{@"holder": @"you", @"picked": @YES, @"takenBy": @"acme-shop"})],
        @[@"no project takes it", give(@{@"holder": @"you"})],
        @[@"labelling", give(@{@"holder": @"you", @"starting": @YES, @"working": @YES})],
        @[@"couldn't label", give(@{@"holder": @"you", @"failed": @"Couldn't reach it"})],
        @[@"couldn't label, its sign-in reads only", give(@{@"holder": @"you", @"signIn": @YES,
                                                           @"failed": @"This sign-in may only read tickets"})]];
    for (NSArray *each in gives)
        printf("Give, %s: %s; once given: %s\n", [each[0] UTF8String], JSONOf(PullingGiveSays(each[1])).UTF8String,
               PullingGiven(each[1]).UTF8String);
    for (NSString *model in @[@"Macmini9,1", @"MacBookAir10,1", @"MacBookPro18,3", @"iMac21,1", @"Mac14,3",
                              @"VirtualMac2,1", @""])
        printf("%s: %s\n", model.length ? model.UTF8String : "(none)", PullingMacKind(model).UTF8String);
    printf("the mark: %s\n", PullingMarkName(@"Mac mini", @"7f3a").UTF8String);
    printf("a new id: %s\n", PullingNewMacId().length == 4 ? "four letters and digits" : "not four");
    printf("marks, starting: %s\n", JSONOf(PullingMarks(YES)).UTF8String);
    printf("marks, not starting: %s\n", JSONOf(PullingMarks(NO)).UTF8String);
    printf("before and after: %s\n",
           JSONOf(PullingFromBeforeAfter(@"acme-shop", nil, @"PAY", @"Mac mini (7f3a)")).UTF8String);
    printf("…back to none: %s\n", JSONOf(PullingFromBeforeAfter(@"acme-shop", @"PAY", nil, @"Mac mini (7f3a)")).UTF8String);
    id kept = @{@"mac": @{@"id": @"NOT OK"}, @"projects": @{
        @"/made/up/acme-shop": @{@"tracker": @"Sample", @"site": @"acme.example", @"group": @"PAY",
                                 @"status": @{@"id": @"3", @"name": @"Doing"}},
        @"/made/up/bad-status": @{@"tracker": @"Sample", @"site": @"acme.example", @"group": @"PAY",
                                  @"status": @{@"id": @"three", @"name": @"Doing"}},
        @"relative": @{@"tracker": @"Sample", @"site": @"acme.example", @"group": @"PAY"},
        @"/made/up/no-group": @{@"tracker": @"Sample", @"site": @"acme.example"}, @"/made/up/odd": @"odd"}};
    printf("kept, checked: %s\n", JSONOf(PullingChecked(kept)).UTF8String);
    printf("kept, not a record: %s\n", JSONOf(PullingChecked(@[@1])).UTF8String);
}

static int PrintPulling(Core *core, NSArray<NSString *> *steps) {
    if (HomeIsYourOwn()) {
        fprintf(stderr, "--print-pulling runs only in a throwaway home\n");
        return 2;
    }
    if (steps.count == 1 && [steps[0] isEqual:@"plain"]) {
        PrintPlain();
        return 0;
    }
    if (steps.count < 2) {
        fprintf(stderr, "usage: Whozmove --print-pulling plain | <repo> <checkout> <step>...\n");
        return 2;
    }
    NSString *repo = RealPath(steps[0]), *kept = [AppDir(@"pulling") stringByAppendingPathComponent:@"pulling.json"];
    PullingSampleTracker *tracker = [PullingSampleTracker new];
    tracker.asked = [NSMutableArray array];
    tracker.labels = [NSMutableDictionary dictionary];
    tracker.holders = [NSMutableDictionary dictionary];
    for (NSString *key in @[@"PAY-160", @"PAY-161", @"PAY-162", @"PAY-163", @"PAY-164", @"PAY-165", @"PAY-166"]) {
        tracker.labels[key] = @[kPullingLabel];
        tracker.holders[key] = @"me";
    }
    tracker.holders[@"PAY-170"] = @"me";
    tracker.holders[@"PAY-172"] = @"ana";
    tracker.holders[@"PAY-173"] = @"me";
    tracker.labels[@"PAY-173"] = @[@"checkout", kPullingLabel];
    tracker.holders[@"WEB-5"] = @"me";
    tracker.holders[@"WEB-6"] = @"me";
    tracker.labels[@"WEB-6"] = @[kPullingLabel];
    PullingSampleLevels *levels = [PullingSampleLevels new];
    levels.trusted = [NSMutableSet set];
    levels.opened = [NSMutableArray array];
    PullingSampleRoutes *routes = [PullingSampleRoutes new];
    routes.checkout = RealPath(steps[1]);
    __block BOOL withLevels = YES;
    PullingSampleUsage *usage = [PullingSampleUsage new];
    usage.on = YES;
    usage.facts = @{@"gear": @2, @"room": @2, @"limit": @NO};
    NSMutableArray<Row *> *rows = [NSMutableArray array];
    NSInteger asked = 0;
    PullingModule *(^made)(void) = ^PullingModule * {
        PullingModule *module = [[PullingModule alloc] initWithCore:core];
        module.givenTrackers = @[tracker];
        module.givenLevels = withLevels ? levels : nil;
        module.givenRoutes = routes;
        module.givenUsage = usage;
        module.givenModel = @"Macmini9,1";
        module.answered = ^(NSDictionary *answer) {
            NSMutableDictionary *shown = [answer mutableCopy];
            [shown removeObjectForKey:@"asked"];
            Line([@"  card: " stringByAppendingString:JSONOf(shown)], repo);
        };
        [module keepIn:kept];
        return module;
    };
    PullingModule *module = made();
    NSString *project = repo;
    for (NSString *step in [steps subarrayWithRange:NSMakeRange(2, steps.count - 2)]) {
        NSArray *words = [step componentsSeparatedByString:@" "];
        NSString *verb = words[0], *one = words.count > 1 ? words[1] : nil;
        Line([@"## " stringByAppendingString:step], repo);
        if ([verb isEqual:@"levels"]) {  // levels none|ask|trusted
            withLevels = ![one isEqual:@"none"];
            module.givenLevels = withLevels ? levels : nil;
            if ([one isEqual:@"trusted"]) [levels.trusted addObject:project];
            if ([one isEqual:@"ask"]) [levels.trusted removeObject:project];
        } else if ([verb isEqual:@"signout"]) tracker.out = YES;
        else if ([verb isEqual:@"signin"]) tracker.out = NO;
        else if ([verb isEqual:@"fail"]) tracker.fail = YES;
        else if ([verb isEqual:@"kim"]) tracker.kim = YES;
        else if ([verb isEqual:@"readonly"]) tracker.readonly = YES;
        else if ([verb isEqual:@"noread"]) tracker.noread = YES;
        else if ([verb isEqual:@"gear"]) {  // gear off|unmeasured|none|full|limit|room
            // As the usage module gives it: its limit always said, YES or NO; none at all while it's off or unmeasured.
            usage.on = ![one isEqual:@"off"];
            usage.facts = [one isEqual:@"off"] || [one isEqual:@"unmeasured"] ? nil
                 : [one isEqual:@"none"] ? @{@"gear": NSNull.null, @"limit": @NO}
                 : [one isEqual:@"full"] ? @{@"gear": @2, @"room": @0, @"limit": @NO}
                 : [one isEqual:@"limit"] ? @{@"gear": @2, @"room": @1, @"limit": @YES}
                 : @{@"gear": @2, @"room": @2, @"limit": @NO};
        } else if ([verb isEqual:@"row"] || [verb isEqual:@"ended"]) {
            // row|ended <session> <ticket> [checkout] [done]: a conversation with that ticket, at work or ended, in the
            // checkout or the project's folder, its ticket done or not.
            Row *row = [Row new];
            row.sessionId = one;
            row.name = one;
            row.status = [verb isEqual:@"ended"] ? @"closed" : @"busy";
            row.pid = [verb isEqual:@"ended"] ? 0 : getpid();
            row.cwd = [words containsObject:@"checkout"] ? routes.checkout : repo;
            row.git = @{@"root": row.cwd, @"mainRoot": repo};
            row.ticket = @{@"bound": @{@"key": words[2], @"groups": @[@{@"id": [words[2] componentsSeparatedByString:@"-"][0]}],
                                       @"state": @{@"kind": [words containsObject:@"done"] ? @"done" : @"doing"}}};
            [rows addObject:row];
            [module rows:rows phase:RowPhaseListed];
        } else if ([verb isEqual:@"settings"]) {
            // The page open on it, as the back tells it: its group seen, so what it says is read.
            for (AppGroup *group in [module settingsForProject:project]) if (group.seen) group.seen();
            Settle();
            PrintGroup(module, project, repo);
            Line([@"  projects listed: " stringByAppendingString:JSONOf(module.projectsWithSettings)], repo);
        } else if ([verb isEqual:@"confirm"]) {  // confirm <choice id>: its before and after
            Line([@"  " stringByAppendingString:JSONOf(ChoiceOf(module, project, @"Tickets from").confirm(one))], repo);
        } else if ([verb isEqual:@"pick"]) {  // pick <choice id>
            ChoiceOf(module, project, @"Tickets from").pick(one);
        } else if ([verb isEqual:@"status"]) {  // status <id>
            ChoiceOf(module, project, @"Status").pick(one);
        } else if ([verb isEqual:@"now"]) {
            for (AppGroup *group in [module settingsForProject:project]) if (group.seen) group.seen();
            Settle();
            for (AppGroup *group in [module settingsForProject:project]) if (group.seen) group.seen();
            Settle();
            Line([@"  " stringByAppendingString:JSONOf([module nowFor:project])], repo);
        } else if ([verb isEqual:@"press-now"]) {
            NowOf(module, project).press();
            Settle();
            Line([NSString stringWithFormat:@"  levels opened for %@; tracker asked %@; the usage card shown: %ld",
                  JSONOf(levels.opened), JSONOf(tracker.asked.lastObject), (long)usage.shown], repo);
        } else if ([verb isEqual:@"unseen"]) {
            // Settings shown, but not this page: nothing is read for it.
            [tracker.asked removeAllObjects];
            [module settingsForProject:project];
            [module nowFor:project];
            Settle();
            Line([@"  tracker asked: " stringByAppendingString:JSONOf(tracker.asked)], repo);
        } else if ([verb isEqual:@"give-ask"] || [verb isEqual:@"give"] || [verb isEqual:@"give-press"]) {
            // give-ask KEY: the card's ask; give KEY: Give to Whozmove pressed; give-press KEY ACT: its button by act.
            NSDictionary *msg = @{@"asked": @(++asked), @"folder": repo, @"tracker": @"Sample", @"site": @"acme.example",
                                  @"key": one ?: @"", @"act": [verb isEqual:@"give-press"] && words.count > 2 ? words[2]
                                                              : @"give"};
            if ([verb isEqual:@"give-ask"]) [module giveAsk:msg];
            else [module press:msg];
            Settle();
        } else if ([verb isEqual:@"marks"]) {  // marks [group]: a new ticket's, drafted in PAY or the group named
            Line([@"  " stringByAppendingString:JSONOf([module marksForNewTicketIn:project tracker:@"Sample"
                                                                             site:@"acme.example"
                                                                            group:one ?: @"PAY"])], repo);
        } else if ([verb isEqual:@"notices"]) {
            for (Notice *notice in module.notices)
                Line([NSString stringWithFormat:@"  %@ (answers you %@, done %@)", notice.text,
                      notice.answersYou ? @"yes" : @"no", notice.done ? @"yes" : @"no"], repo);
            if (!module.notices.count) Line(@"  none", repo);
        } else if ([verb isEqual:@"asked"]) {
            Line([@"  tracker asked: " stringByAppendingString:JSONOf(tracker.asked)], repo);
            [tracker.asked removeAllObjects];
        } else if ([verb isEqual:@"kept"]) {
            struct stat info;
            BOOL mine = stat(kept.fileSystemRepresentation, &info) == 0 && (info.st_mode & 0777) == 0600;
            NSMutableDictionary *read = [AsRecord(ReadJSON(kept)) mutableCopy];
            NSString *macId = AsText(AsRecord(read[@"mac"])[@"id"]);
            read[@"mac"] = macId.length == 4 ? @"(this Mac's id, four letters and digits)" : @"(no id)";
            Line([NSString stringWithFormat:@"  %@, only you can read it: %@", JSONOf(read), mine ? @"yes" : @"no"],
                 repo);
        } else if ([verb isEqual:@"hand"]) {  // hand: the file changed by hand, a project of no Jira project's shape
            NSMutableDictionary *read = [AsRecord(ReadJSON(kept)) mutableCopy];
            NSMutableDictionary *projects = [AsRecord(read[@"projects"]) mutableCopy];
            projects[@"/not/a/project"] = @"by hand";
            read[@"projects"] = projects;
            [[NSJSONSerialization dataWithJSONObject:read options:0 error:nil] writeToFile:kept atomically:YES];
        } else if ([verb isEqual:@"relaunch"]) {
            module = made();
            [module rows:rows phase:RowPhaseListed];
        } else if ([verb isEqual:@"logged"]) {
            NSString *log = [NSString stringWithContentsOfFile:AppDir(@"panel.log") encoding:NSUTF8StringEncoding
                                                          error:nil] ?: @"";
            for (NSString *line in [log componentsSeparatedByString:@"\n"])
                if ([line containsString:@"Pulling:"])
                    Line([@"  log: " stringByAppendingString:[line substringFromIndex:[line rangeOfString:@"Pulling:"]
                                                                                      .location]], repo);
            Line([NSString stringWithFormat:@"  panel.log %@ a ticket's words",
                  [log containsString:@"Made-up words"] ? @"HAS" : @"has none of"], repo);
        } else {
            fprintf(stderr, "Unknown step: %s\n", step.UTF8String);
            return 2;
        }
    }
    return 0;
}

NSDictionary<NSString *, PrintMode> *PullingPrintModes(void) {
    return @{@"--print-pulling": ^int(Core *core, NSArray<NSString *> *arguments) {
        return PrintPulling(core, arguments);
    }};
}
