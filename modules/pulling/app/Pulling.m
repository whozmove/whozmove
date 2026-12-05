// Pulling: what's kept, the words a new ticket and Give to Whozmove are given, and the Now line, as plain functions.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "Pulling.h"
#include <stdio.h>
#include <stdlib.h>
#import "Files.h"

NSString *const kPullingLabel = @"whozmove";

static BOOL AllOf(NSString *text, NSCharacterSet *set) {
    return text.length && [text rangeOfCharacterFromSet:set.invertedSet].location == NSNotFound;
}

static BOOL IsMacId(NSString *text) {
    return [text isKindOfClass:NSString.class] && text.length >= 4 && text.length <= 8
           && AllOf(text, [NSCharacterSet characterSetWithCharactersInString:@"abcdefghijklmnopqrstuvwxyz0123456789"]);
}

NSDictionary *PullingChecked(id json) {
    NSDictionary *record = AsRecord(json);
    NSMutableDictionary *projects = [NSMutableDictionary dictionary];
    NSDictionary *given = AsRecord(record[@"projects"]) ?: @{};
    for (NSString *folder in given) {
        NSDictionary *p = AsRecord(given[folder]);
        NSString *tracker = AsText(p[@"tracker"]), *site = AsText(p[@"site"]), *group = AsText(p[@"group"]);
        if (![folder isKindOfClass:NSString.class] || !folder.isAbsolutePath || !tracker.length || !site.length
            || !group.length)
            continue;
        NSMutableDictionary *kept = [@{@"tracker": tracker, @"site": site, @"group": group,
                                       @"groupName": AsText(p[@"groupName"]) ?: group} mutableCopy];
        NSDictionary *status = AsRecord(p[@"status"]);
        NSString *statusId = AsText(status[@"id"]), *statusName = AsText(status[@"name"]);
        if (AllOf(statusId, NSCharacterSet.decimalDigitCharacterSet) && statusName.length)
            kept[@"status"] = @{@"id": statusId, @"name": statusName};
        projects[folder] = kept;
    }
    NSString *macId = AsText(AsRecord(record[@"mac"])[@"id"]);
    NSMutableDictionary *out = [@{@"projects": projects} mutableCopy];
    if (IsMacId(macId)) out[@"mac"] = @{@"id": macId};
    return out;
}

NSDictionary *PullingRead(NSString *path) {
    return PullingChecked(ReadJSON(path));
}

BOOL PullingWrite(NSString *path, NSDictionary *kept) {
    NSString *folder = path.stringByDeletingLastPathComponent;
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES
                                             attributes:@{NSFilePosixPermissions: @0700} error:nil];
    NSData *data = [NSJSONSerialization dataWithJSONObject:PullingChecked(kept)
                                                   options:NSJSONWritingSortedKeys | NSJSONWritingPrettyPrinted
                                                     error:nil];
    if (!data) return NO;
    // Written beside it first, then moved into place, so a read never finds it half-written.
    NSString *fresh = [path stringByAppendingString:@".new"];
    [NSFileManager.defaultManager removeItemAtPath:fresh error:nil];
    if (![NSFileManager.defaultManager createFileAtPath:fresh contents:data
                                             attributes:@{NSFilePosixPermissions: @0600}]) return NO;
    return rename(fresh.fileSystemRepresentation, path.fileSystemRepresentation) == 0;
}

NSString *PullingNewMacId(void) {
    return [NSString stringWithFormat:@"%04x", arc4random_uniform(0x10000)];
}

NSString *PullingMacKind(NSString *model) {
    // By the start of the identifier, as each kind of Mac has had its own; newer ones share "Mac", which says no kind.
    NSArray *kinds = @[@[@"MacBookAir", @"MacBook Air"], @[@"MacBookPro", @"MacBook Pro"], @[@"MacBook", @"MacBook"],
                       @[@"Macmini", @"Mac mini"], @[@"iMacPro", @"iMac Pro"], @[@"iMac", @"iMac"],
                       @[@"MacPro", @"Mac Pro"]];
    for (NSArray *kind in kinds)
        if ([model isKindOfClass:NSString.class] && [model hasPrefix:kind[0]]) return kind[1];
    return @"Mac";
}

NSString *PullingMarkName(NSString *kind, NSString *macId) {
    return [NSString stringWithFormat:@"%@ (%@)", kind.length ? kind : @"Mac", macId ?: @""];
}

NSDictionary *PullingMarks(BOOL starting) {
    NSString *says = [NSString stringWithFormat:@"Assigned to you and labelled %@", kPullingLabel];
    if (starting) says = [says stringByAppendingString:@": Whozmove starts it when a folder is free"];
    return @{@"labels": @[kPullingLabel], @"assignToYou": @YES, @"says": says};
}

// When a labelled ticket starts: ": Whozmove starts it when a folder is free", or what it waits for first, the project
// that takes tickets from its Jira project Trusted, or a project here taking them.
static NSString *WhenItStarts(NSDictionary *facts) {
    NSString *project = AsText(facts[@"takenBy"]) ?: AsText(facts[@"projectName"]) ?: @"this project";
    NSString *group = AsText(facts[@"group"]);
    return [facts[@"starting"] isEqual:@YES] ? @": Whozmove starts it when a folder is free"
        : [facts[@"picked"] isEqual:@YES] ? [NSString stringWithFormat:@". Starts once %@ is Trusted", project]
        : [NSString stringWithFormat:@". Starts once a project here takes tickets from %@ (Settings ▸ Tickets)",
           group.length ? group : @"its Jira project"];
}

NSString *PullingGiven(NSDictionary *facts) {
    NSString *key = AsText(facts[@"key"]) ?: @"It";
    if ([facts[@"starting"] isEqual:@YES])
        return [NSString stringWithFormat:@"Whozmove starts %@ when a folder is free", key];
    return [[NSString stringWithFormat:@"%@ is labelled %@", key, kPullingLabel] stringByAppendingString:WhenItStarts(facts)];
}

NSDictionary *PullingGiveSays(NSDictionary *facts) {
    NSString *key = AsText(facts[@"key"]) ?: @"It", *holder = AsText(facts[@"holder"]);
    NSString *failed = AsText(facts[@"failed"]), *unread = AsText(facts[@"unread"]);
    if ([facts[@"reading"] isEqual:@YES]) return @{@"line": [NSString stringWithFormat:@"Reading %@…", key]};
    if (unread)
        return @{@"line": [NSString stringWithFormat:@"Couldn't read %@: %@", key, unread], @"warn": @YES,
                 @"button": @"Try Again", @"act": @"ask"};
    if ([holder isEqual:@"other"]) {
        NSString *who = AsText(facts[@"holderName"]);
        return @{@"line": [NSString stringWithFormat:@"%@ is %@: only your tickets start by themselves", key,
                           who.length ? [who stringByAppendingString:@"'s"] : @"someone else's"]};
    }
    // Yours and labelled already: given, so it says when it starts, as once it's given here.
    BOOL labelled = [facts[@"labelled"] isEqual:@YES];
    if (labelled && [holder isEqual:@"you"]) return @{@"line": PullingGiven(facts)};
    BOOL unassigned = ![holder isEqual:@"you"];
    NSString *does = !unassigned ? [NSString stringWithFormat:@"Labels %@ %@", key, kPullingLabel]
        : labelled ? [NSString stringWithFormat:@"Assigns %@ to you, labelled %@ already", key, kPullingLabel]
                   : [NSString stringWithFormat:@"Assigns %@ to you and labels it %@", key, kPullingLabel];
    NSString *then = WhenItStarts(facts);
    NSString *button = unassigned ? @"Take It for Whozmove" : @"Give to Whozmove";
    // A sign-in that can't label (it reads only, or has run out) is put right by signing in again, never by trying.
    if (failed && [facts[@"signIn"] isEqual:@YES])
        return @{@"line": [NSString stringWithFormat:@"Couldn't label %@: %@", key, failed], @"warn": @YES,
                 @"button": @"Sign In Again", @"act": @"signIn"};
    if (failed)
        return @{@"line": [NSString stringWithFormat:@"Couldn't label %@: %@", key, failed], @"warn": @YES,
                 @"button": @"Try Again", @"act": @"give"};
    if ([facts[@"working"] isEqual:@YES])
        return @{@"line": [does stringByAppendingString:then], @"button": unassigned ? @"Taking It…" : @"Labelling…",
                 @"busy": @YES};
    return @{@"line": [does stringByAppendingString:then], @"button": button, @"act": @"give"};
}

NSDictionary *PullingNow(NSDictionary *facts) {
    NSString *name = AsText(facts[@"name"]) ?: @"This project", *tracker = AsText(facts[@"tracker"]) ?: @"your tracker";
    NSDictionary *(^waiting)(NSString *, NSString *, NSString *) = ^NSDictionary *(NSString *said, NSString *button,
                                                                                    NSString *act) {
        return button ? @{@"said": said, @"button": button, @"act": act} : @{@"said": said};
    };
    if (![facts[@"signedIn"] isEqual:@YES])
        return waiting([NSString stringWithFormat:@"Waiting: sign in to %@", tracker], @"Sign In", @"signIn");
    if (![facts[@"trusted"] isEqual:@YES])
        return waiting([NSString stringWithFormat:@"Waiting: %@ is at Ask me", name], @"Make Trusted", @"trust");
    if (![facts[@"picked"] isEqual:@YES]) {
        NSString *unread = AsText(facts[@"projectsUnread"]);
        if (unread)
            return waiting([NSString stringWithFormat:@"Couldn't read your %@ projects: %@", tracker, unread],
                           @"Try Again", @"readAgain");
        return waiting(@"Waiting: pick where its tickets come from, above", nil, nil);
    }
    // The gear: Usage Gear is turned on in Settings, and the gear picked on the usage card, each by your press there;
    // these only show you where.
    if ([facts[@"gearOff"] isEqual:@YES])
        return waiting(@"Waiting: Usage Gear is off", @"Turn On Usage Gear", @"gearOn");
    if ([facts[@"unmeasured"] isEqual:@YES]) return waiting(@"Waiting: your usage isn't measured yet", nil, nil);
    if ([facts[@"noGear"] isEqual:@YES])
        return waiting(@"Waiting: pick a gear on the usage card", @"Show Usage", @"usage");
    if ([facts[@"limit"] isEqual:@YES]) return waiting(@"Waiting: your usage is at its limit", @"Show Usage", @"usage");
    if (facts[@"room"] && [AsNumber(facts[@"room"]) integerValue] <= 0)
        return waiting(@"Waiting: your gear is full", @"Show Usage", @"usage");
    if ([AsNumber(facts[@"waitingOnYou"]) integerValue] >= 5)
        return waiting(@"Waiting: 5 conversations wait on you", @"Show Them", @"list");
    // From here on it's your tickets that say: `tickets` marks it, so they're read only now.
    NSDictionary *(^onTickets)(NSDictionary *) = ^NSDictionary *(NSDictionary *said) {
        NSMutableDictionary *out = [said mutableCopy];
        out[@"tickets"] = @YES;
        return out;
    };
    if ([facts[@"reading"] isEqual:@YES])
        return onTickets(@{@"said": [NSString stringWithFormat:@"Reading your labelled %@ tickets…", tracker]});
    NSString *unread = AsText(facts[@"unread"]);
    if (unread)
        return onTickets(waiting([NSString stringWithFormat:@"Couldn't read your tickets: %@", unread], @"Try Again",
                                 @"readAgain"));
    NSDictionary *next = AsRecord(facts[@"next"]);
    NSString *key = AsText(next[@"key"]);
    if (!key) {
        if ([facts[@"more"] isEqual:@YES])
            return onTickets(waiting(@"More of your labelled tickets than one look reads: the rest at the next", nil,
                                     nil));
        return onTickets(@{@"said": @"None of your labelled tickets is waiting"});
    }
    NSString *why = AsText(next[@"why"]), *where = AsText(next[@"where"]) ?: @"its own worktree";
    if ([why isEqual:@"noValue"])
        return onTickets(waiting([NSString stringWithFormat:@"%@ has no Workspace", key],
                                 [NSString stringWithFormat:@"Open %@", key], @"openTicket"));
    if ([why isEqual:@"noFolder"] || [why isEqual:@"gone"])
        return onTickets(waiting([NSString stringWithFormat:@"%@'s Workspace has no folder here: pick its folder in "
                                                            @"its row above", key], nil, nil));
    if ([why isEqual:@"unread"])
        return onTickets(waiting([NSString stringWithFormat:@"Couldn't read %@'s Workspace", key], @"Try Again",
                                 @"readAgain"));
    if ([why isEqual:@"untrusted"])
        return onTickets(waiting([NSString stringWithFormat:@"%@ isn't trusted yet", where], @"New Conversation There",
                                 @"newThere"));
    NSString *heldBy = AsText(next[@"heldBy"]);
    if (heldBy)
        return onTickets(waiting([NSString stringWithFormat:@"%@ waits for %@: %@'s %@ is there", key, where, heldBy,
                                  [next[@"heldEnded"] isEqual:@YES] ? @"conversation, ended with its ticket not done,"
                                                                    : @"conversation"], @"Show It", @"showHolder"));
    return onTickets(@{@"said": [NSString stringWithFormat:@"Next: %@ in %@, once tickets start by themselves", key,
                                 where], @"ok": @YES});
}

NSDictionary *PullingFromBeforeAfter(NSString *projectName, NSString *was, NSString *now, NSString *markName) {
    NSString *(^say)(NSString *) = ^NSString *(NSString *group) {
        return group.length ? [NSString stringWithFormat:@"Each ticket in %@ assigned to you and labelled %@ starts by "
                                                         @"itself, while %@ is Trusted", group, kPullingLabel,
                               projectName]
                            : @"You start each ticket";
    };
    NSString *keep = now.length ? [NSString stringWithFormat:@"Each one it starts gets a comment from this Mac, "
                                                             @"\"Started by Whozmove on a %@\", so your other Macs "
                                                             @"leave it. Conversations already started carry on.",
                                   markName]
                                : @"Conversations already started carry on.";
    return @{@"before": say(was), @"after": say(now), @"keep": keep};
}
