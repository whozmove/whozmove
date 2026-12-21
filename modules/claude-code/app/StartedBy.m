// StartedBy: which session started another by itself, from what Claude Code records.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "StartedBy.h"
#import "Files.h"
#import "Text.h"
#import "Processes.h"
#import "ClaudeCodeFacts.h"
#import "Writings.h"

// How many of a session's calls and jobs its state keeps: a session starts a few, and only the newest matter, as a job
// long stopped has no row to place.
static const NSUInteger kStartedKept = 50;

// A session's id as Claude Code gives one: letters, digits and dashes, as a file's name in its registry is.
static BOOL IsSessionId(NSString *text) {
    return IsPlainId(text, 64);
}

// A tool call's id: letters, digits, dashes and underscores (toolu_…), at most 64.
static BOOL IsCallId(id text) {
    if (![text isKindOfClass:NSString.class] || ![text length] || [text length] > 64) return NO;
    NSMutableCharacterSet *allowed = [NSMutableCharacterSet alphanumericCharacterSet];
    [allowed addCharactersInString:@"-_"];
    return [text rangeOfCharacterFromSet:allowed.invertedSet].location == NSNotFound
        && [text canBeConvertedToEncoding:NSASCIIStringEncoding];
}

// Whether a `claude`'s arguments carry on a conversation that already existed (--resume, --continue, or their short
// forms, with or without an id), as a copy of it is: the session whose shell ran it didn't start that conversation.
static BOOL Resumes(NSArray<NSString *> *arguments) {
    for (NSString *flag in @[kClaudeCodeResumeFlag, kClaudeCodeResumeShortFlag, kClaudeCodeContinueFlag,
                             kClaudeCodeContinueShortFlag])
        if ([arguments containsObject:flag] || FlagValue(arguments, flag)) return YES;
    return NO;
}

NSString *StartedByOf(NSString *sessionId, NSArray<NSString *> *arguments, NSString *above, NSString *job,
                      NSDictionary<NSString *, NSString *> *startersByJob) {
    NSString *lead = FlagValue(arguments, kClaudeCodeParentFlag);
    if (Resumes(arguments)) above = nil;
    NSString *byJob = IsJobId(job) ? startersByJob[job] : nil;
    for (NSString *starter in @[lead ?: @"", above ?: @"", byJob ?: @""])
        if (IsSessionId(starter) && ![starter isEqualToString:sessionId ?: @""]) return starter;
    return nil;
}

NSString *TeammateName(NSArray<NSString *> *arguments, NSString *nameSource) {
    if (![nameSource isEqual:kClaudeCodeFolderName] || !FlagValue(arguments, kClaudeCodeParentFlag)) return nil;
    NSString *name = [FlagValue(arguments, kClaudeCodeAgentFlag)
                      stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if (!name.length || name.length > 64 || [name rangeOfCharacterFromSet:NSCharacterSet.controlCharacterSet].location
                                                != NSNotFound)
        return nil;
    return name;
}

BOOL EndsStarterWalk(NSString *programPath) {
    return [programPath isKindOfClass:NSString.class] && [programPath containsString:@".app/Contents/"];
}

BOOL StartsInBackground(NSString *command) {
    if (![command isKindOfClass:NSString.class]) return NO;
    // Its words, with what joins one step to the next as words of their own.
    NSString *spaced = command;
    for (NSString *joint in @[@"&&", @"||", @";", @"|", @"\n"])
        spaced = [spaced stringByReplacingOccurrencesOfString:joint withString:@" ; "];
    BOOL claude = NO;
    NSCharacterSet *quotes = [NSCharacterSet characterSetWithCharactersInString:@"\"'("];
    for (NSString *word in [spaced componentsSeparatedByCharactersInSet:NSCharacterSet.whitespaceCharacterSet]) {
        if ([word isEqualToString:@";"]) { claude = NO; continue; }
        NSString *bare = [word stringByTrimmingCharactersInSet:quotes];
        if ([bare.lastPathComponent isEqualToString:kClaudeCodeCommand]) claude = YES;
        else if (claude && [bare isEqualToString:kClaudeCodeBackgroundFlag]) return YES;
    }
    return NO;
}

// The job ids Claude Code's answer to `claude --bg` names, each right after its words, in order: one `claude --bg` in a
// loop of them answers with a line each, and a Bash call's answer is all its steps'.
static NSArray<NSString *> *JobsInAnswer(NSString *text) {
    NSMutableArray<NSString *> *jobs = [NSMutableArray array];
    NSUInteger cursor = 0;
    while (cursor < text.length) {
        NSRange said = [text rangeOfString:kClaudeCodeStartedInBackground options:0
                                     range:NSMakeRange(cursor, text.length - cursor)];
        if (said.location == NSNotFound || NSMaxRange(said) + 8 > text.length) break;
        NSString *job = [text substringWithRange:NSMakeRange(NSMaxRange(said), 8)];
        if (IsJobId(job)) [jobs addObject:job];
        cursor = NSMaxRange(said);
    }
    return jobs;
}

NSDictionary *StartedNews(NSData *chunk, NSUInteger end, NSSet<NSString *> *calls) {
    NSMutableArray<NSString *> *newCalls = [NSMutableArray array], *jobs = [NSMutableArray array];
    // The Bash calls in this part that run `claude … --bg`, each line read once.
    NSData *bash = [@"\"name\":\"Bash\"" dataUsingEncoding:NSUTF8StringEncoding];
    NSUInteger cursor = 0;
    while (cursor < end) {
        NSRange hit = [chunk rangeOfData:bash options:0 range:NSMakeRange(cursor, end - cursor)];
        if (hit.location == NSNotFound) break;
        NSRange line;
        NSDictionary *entry = JSONLineAt(chunk, hit.location, end, &line);
        cursor = NSMaxRange(line) + 1;
        id message = [entry isKindOfClass:NSDictionary.class] ? entry[@"message"] : nil;
        id content = [message isKindOfClass:NSDictionary.class] ? message[@"content"] : nil;
        for (NSDictionary *item in [content isKindOfClass:NSArray.class] ? content : @[]) {
            if (![item isKindOfClass:NSDictionary.class] || ![item[@"type"] isEqual:@"tool_use"]
                || ![item[@"name"] isEqual:@"Bash"] || !IsCallId(item[@"id"]) || [newCalls containsObject:item[@"id"]])
                continue;
            id input = item[@"input"];
            if ([input isKindOfClass:NSDictionary.class] && StartsInBackground(input[@"command"]))
                [newCalls addObject:item[@"id"]];
        }
    }
    // The results of those calls and of the ones known from earlier parts, in one pass: each place a result could be is
    // checked by the id that follows it before its line is read, as WritingNews does, so a part with no call to wait on
    // reads none. Every place is checked, as other lines about a call (a hook's, say) can name it before its result.
    NSMutableSet<NSString *> *ids = [calls mutableCopy] ?: [NSMutableSet set];
    [ids addObjectsFromArray:newCalls];
    NSData *marker = [@"\"tool_use_id\":\"" dataUsingEncoding:NSUTF8StringEncoding];
    NSData *quote = [@"\"" dataUsingEncoding:NSUTF8StringEncoding];
    NSUInteger lineRead = NSNotFound;
    cursor = 0;
    while (ids.count && cursor < end) {
        NSRange hit = [chunk rangeOfData:marker options:0 range:NSMakeRange(cursor, end - cursor)];
        if (hit.location == NSNotFound) break;
        cursor = NSMaxRange(hit);
        NSRange close = [chunk rangeOfData:quote options:0 range:NSMakeRange(cursor, MIN(end - cursor, 200))];
        if (close.location == NSNotFound) continue;
        NSString *named = [[NSString alloc] initWithData:[chunk subdataWithRange:NSMakeRange(cursor,
                                                                    close.location - cursor)]
                                                encoding:NSUTF8StringEncoding];
        if (!named || ![ids containsObject:named]) continue;
        NSRange line;
        NSDictionary *entry = JSONLineAt(chunk, hit.location, end, &line);
        if (line.location == lineRead) continue;  // a line with several results is read once
        lineRead = line.location;
        id message = [entry isKindOfClass:NSDictionary.class] ? entry[@"message"] : nil;
        id content = [message isKindOfClass:NSDictionary.class] ? message[@"content"] : nil;
        for (NSDictionary *item in [content isKindOfClass:NSArray.class] ? content : @[]) {
            if (![item isKindOfClass:NSDictionary.class] || ![item[@"type"] isEqual:@"tool_result"]
                || !IsCallId(item[@"tool_use_id"]) || ![ids containsObject:item[@"tool_use_id"]])
                continue;
            [ids removeObject:item[@"tool_use_id"]];
            if (![item[@"is_error"] isEqual:@YES]) [jobs addObjectsFromArray:JobsInAnswer(ToolResultText(item[@"content"]))];
        }
    }
    return @{@"calls": newCalls, @"jobs": jobs};
}

// A list kept newest last, with what's added moved to its end, cut to its newest kStartedKept.
static NSArray<NSString *> *Kept(NSArray *was, NSArray<NSString *> *added) {
    NSMutableOrderedSet<NSString *> *kept = [NSMutableOrderedSet orderedSetWithArray:
                                             [was isKindOfClass:NSArray.class] ? was : @[]];
    for (NSString *one in added) {
        [kept removeObject:one];
        [kept addObject:one];
    }
    if (kept.count > kStartedKept) [kept removeObjectsInRange:NSMakeRange(0, kept.count - kStartedKept)];
    return kept.array;
}

void AddStartedNews(NSMutableDictionary *state, NSDictionary *news) {
    if ([news[@"calls"] count]) state[@"bgCalls"] = Kept(state[@"bgCalls"], news[@"calls"]);
    if ([news[@"jobs"] count]) state[@"startedJobs"] = Kept(state[@"startedJobs"], news[@"jobs"]);
}

BOOL StartedPartsFit(NSDictionary *found) {
    for (NSString *part in @[@"bgCalls", @"startedJobs"]) {
        id list = found[part];
        if (!list) continue;
        if (![list isKindOfClass:NSArray.class] || [list count] > kStartedKept) return NO;
        for (id one in list)
            if ([part isEqual:@"bgCalls"] ? !IsCallId(one) : !IsJobId(one)) return NO;
    }
    return YES;
}
