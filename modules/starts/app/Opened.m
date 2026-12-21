// Opened: the plain functions of a session's ask for a new tab and of the record of which session asked for which
// (Opened.h says each).
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "Opened.h"
#import "Starts.h"
#import "Files.h"
#import "Text.h"

const double kOpenedKeptForMs = 3 * 24 * 3600 * 1000.0;

@implementation TabAsk
@end

NSString *TabAskWords(id words64) {
    NSString *text = AsText(words64);
    NSData *data = text ? [[NSData alloc] initWithBase64EncodedString:text options:0] : nil;
    NSString *words = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
    return StartWords(words);
}

NSString *TabWordsWhyNot(NSString *words) {
    // Looked at after the same trimming a start's words get, so a space before the mark doesn't hide it.
    NSString *trimmed = [words stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!trimmed.length || ![@"-/!" containsString:[trimmed substringToIndex:1]]) return nil;
    return @"a tab's first message is words to the new session; it can't start with -, / or !";
}

NSArray<NSString *> *TabPlaces(NSDictionary *git, NSString *cwd, NSArray<NSString *> *worktrees) {
    NSString *root = AsText(git[@"root"]), *main = AsText(git[@"mainRoot"]) ?: root;
    NSMutableArray<NSString *> *places = [NSMutableArray array];
    // Outside git, only the session's own folder: it has no repo to name another in.
    NSArray *candidates = root ? [@[main, root] arrayByAddingObjectsFromArray:worktrees ?: @[]]
                               : cwd.length ? @[cwd] : @[];
    for (NSString *folder in candidates) {
        NSString *real = [folder isKindOfClass:NSString.class] && folder.isAbsolutePath ? RealPath(folder) : nil;
        if (real.length && ![places containsObject:real]) [places addObject:real];
    }
    return places;
}

static BOOL IsFolder(NSString *path) {
    BOOL folder = NO;
    return path.isAbsolutePath && [NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&folder] && folder;
}

NSString *TabFolderWhyNot(NSString *asked, NSString *cwd, NSArray<NSString *> *places, NSString **place) {
    if (!asked) {
        if (!cwd.length) return @"this session works in no folder, so there's none to open a tab in";
        if (!IsFolder(cwd)) return @"this session's folder isn't there any more";
        if (place) *place = RealPath(cwd);
        return nil;
    }
    if (!IsFolder(asked)) return [NSString stringWithFormat:@"there's no folder at %@", asked];
    if (!places.count) return @"this session works in no folder, so it can't name one to open a tab in";
    for (NSString *each in places)
        if (PathWithin(asked, each)) {
            if (place) *place = RealPath(asked);
            return nil;
        }
    return [NSString stringWithFormat:@"%@ isn't inside this session's repo or one of its worktrees: name a folder in "
                                      @"them, or leave --folder out to open it in this session's own", asked];
}

BOOL TabFolderChanged(NSString *shown, BOOL own, NSString *cwd, NSArray<NSString *> *places) {
    NSString *place = nil;
    if (TabFolderWhyNot(own ? nil : shown, cwd, places, &place)) return YES;
    return ![place isEqualToString:shown];
}

// A folder's full path for the card, the home folder as ~, however it's spelled.
static NSString *ShownPath(NSString *path) {
    for (NSString *home in @[RealPath(Home()) ?: Home(), Home()])
        if (home.length > 1 && [path hasPrefix:[home stringByAppendingString:@"/"]])
            return [@"~" stringByAppendingString:[path substringFromIndex:home.length]];
    return path;
}

id<CommandHost> TabTerminal(id<Host> own, NSArray<id<CommandHost>> *terminals, id<CommandHost> picked) {
    for (id<CommandHost> terminal in terminals)
        if (own.appId && [terminal.appId isEqualToString:own.appId]) return terminal;
    return picked;
}

NSDictionary *TabAskShown(TabAsk *ask) {
    if (!ask || ask.checking || !ask.words.length) return nil;
    NSMutableDictionary *shown = [@{@"at": @(ask.at), @"words": ask.words, @"terminal": ask.terminal ?: @""}
                                  mutableCopy];
    if (!ask.own && ask.folder) shown[@"folder"] = ask.folder;
    if (ask.trust && ask.folder) shown[@"path"] = ShownPath(ask.folder);
    if (ask.trust) shown[@"trust"] = @YES;
    if (ask.opening) shown[@"opening"] = @YES;
    if (ask.changed) shown[@"changed"] = @YES;
    if (ask.problem.length && !ask.opening) shown[@"problem"] = ask.problem;
    return shown;
}

NSString *OpenedRecordName(NSString *sessionId) {
    return [sessionId stringByAppendingPathExtension:@"json"];
}

NSDictionary *OpenedRecord(NSString *sessionId, NSString *openedBy, NSString *folder, double at) {
    return OpenedRecordRead(@{@"sessionId": sessionId ?: @"", @"openedBy": openedBy ?: @"", @"folder": folder ?: @"",
                              @"at": @(at)}, nil);
}

NSDictionary *OpenedRecordRead(id value, NSString *file) {
    NSDictionary *record = AsRecord(value);
    NSString *sessionId = AsText(record[@"sessionId"]), *openedBy = AsText(record[@"openedBy"]);
    NSString *folder = AsText(record[@"folder"]);
    NSNumber *at = AsNumber(record[@"at"]);
    // Ids only as ids are written, so neither can name a file or carry anything else into the row; never a session as
    // its own opener; and only in the file its session names, so one copied under another's name is never read as it.
    if (!IsPlainId(sessionId, 64) || !IsPlainId(openedBy, 64) || [sessionId isEqualToString:openedBy]) return nil;
    if (!folder.isAbsolutePath || !at || at.doubleValue <= 0) return nil;
    if (file && ![file isEqualToString:OpenedRecordName(sessionId)]) return nil;
    return @{@"sessionId": sessionId, @"openedBy": openedBy, @"folder": folder, @"at": at};
}

BOOL OpenedGone(double seenAt, double now) {
    return now - seenAt > kOpenedKeptForMs;
}
