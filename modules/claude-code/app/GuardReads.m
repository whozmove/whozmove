// GuardReads: whether a tool a session asks to run reads a file that usually holds keys, for Keys' guard.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "GuardReads.h"
#import <glob.h>
#import "ClaudeCodeFacts.h"

// A command's words, in the parts its ; && || | ( ) and newlines split it into, quotes taken off: enough to find the
// paths it names and what runs them, never to run it. A redirect's < and > split words too.
static NSArray<NSArray<NSString *> *> *CommandParts(NSString *command) {
    NSMutableArray *parts = [NSMutableArray array], *words = [NSMutableArray array];
    __block NSMutableString *word = nil;
    unichar quote = 0;
    NSCharacterSet *space = NSCharacterSet.whitespaceCharacterSet;
    NSCharacterSet *splits = [NSCharacterSet characterSetWithCharactersInString:@";&|()\n<>"];
    void (^endWord)(void) = ^{
        if (word) [words addObject:[word copy]];
        word = nil;
    };
    for (NSUInteger i = 0; i < command.length; i++) {
        unichar c = [command characterAtIndex:i];
        if (quote) {
            if (c == quote) quote = 0;
            else [word appendFormat:@"%C", c];
            continue;
        }
        if (c == '"' || c == '\'') {
            quote = c;
            if (!word) word = [NSMutableString string];
        } else if (c == '\\' && i + 1 < command.length) {
            if (!word) word = [NSMutableString string];
            [word appendFormat:@"%C", [command characterAtIndex:++i]];
        } else if ([space characterIsMember:c]) {
            endWord();
        } else if ([splits characterIsMember:c]) {
            endWord();
            if (c != '<' && c != '>' && words.count) {
                [parts addObject:[words copy]];
                [words removeAllObjects];
            }
        } else {
            if (!word) word = [NSMutableString string];
            [word appendFormat:@"%C", c];
        }
    }
    endWord();
    if (words.count) [parts addObject:words];
    return parts;
}

static BOOL HasHint(NSString *word, NSArray<NSString *> *hints) {
    for (NSString *hint in hints)
        if (hint.length && [word rangeOfString:hint options:NSCaseInsensitiveSearch].location != NSNotFound) return YES;
    return NO;
}

// A command's words, each {path, use}: as GuardPaths says, `name=` and a leading @ taken off, with what runs it noted.
static NSArray<NSDictionary<NSString *, NSString *> *> *CommandWords(NSString *command) {
    NSMutableArray *words = [NSMutableArray array];
    for (NSArray<NSString *> *part in CommandParts(command)) {
        NSString *runs = nil;
        for (NSString *word in part)
            if (![word containsString:@"="]) {
                runs = word.lastPathComponent;
                break;
            }
        for (NSUInteger i = 0; i < part.count; i++) {
            NSString *word = part[i];
            NSRange set = [word rangeOfString:@"="];
            if (set.location != NSNotFound) word = [word substringFromIndex:NSMaxRange(set)];
            if ([word hasPrefix:@"@"]) word = [word substringFromIndex:1];
            if (!word.length) continue;
            NSString *before = i ? part[i - 1] : @"";
            NSString *use = [before isEqualToString:@"source"] || [before isEqualToString:@"."] ? @"sourced"
                          : [before isEqualToString:@"-i"] && [@[@"ssh", @"scp", @"sftp"] containsObject:runs ?: @""]
                          ? @"sshKey" : @"read";
            [words addObject:@{@"path": word, @"use": use}];
        }
    }
    return words;
}

NSArray<NSDictionary<NSString *, NSString *> *> *GuardPaths(NSString *tool, NSDictionary *input,
                                                           NSArray<NSString *> *hints) {
    NSMutableArray *paths = [NSMutableArray array];
    void (^add)(id, NSString *) = ^(id path, NSString *use) {
        if ([path isKindOfClass:NSString.class] && [path length]) [paths addObject:@{@"path": path, @"use": use}];
    };
    if ([tool isEqualToString:kClaudeToolRead]) add(input[kClaudeToolFilePath], @"read");
    if ([tool isEqualToString:kClaudeToolGrep]) {
        id folder = input[kClaudeToolPath], filter = input[kClaudeToolGrepFilter];
        add(folder, @"read");
        if ([filter isKindOfClass:NSString.class])
            add([folder isKindOfClass:NSString.class] ? [folder stringByAppendingPathComponent:filter] : filter,
                @"read");
    }
    if (![tool isEqualToString:kClaudeToolBash] || ![input[kClaudeToolCommand] isKindOfClass:NSString.class])
        return paths;
    for (NSDictionary *word in CommandWords(input[kClaudeToolCommand]))
        if (HasHint(word[@"path"], hints)) [paths addObject:word];
    return paths;
}

// A path as it really is, links followed; nil when it isn't there.
static NSString *Real(NSString *path) {
    char *real = realpath(path.fileSystemRepresentation, NULL);
    if (!real) return nil;
    NSString *resolved = [NSFileManager.defaultManager stringWithFileSystemRepresentation:real length:strlen(real)];
    free(real);
    return resolved;
}

// A path a tool was given, whole: from the home folder after ~ or $HOME, else from the session's folder.
static NSString *Whole(NSString *path, NSString *folder, NSString *home) {
    for (NSString *start in @[@"~/", @"$HOME/", @"${HOME}/"])
        if ([path hasPrefix:start]) return [home stringByAppendingPathComponent:[path substringFromIndex:start.length]];
    if ([path hasPrefix:@"/"] || !folder.length) return path.stringByStandardizingPath;
    return [folder stringByAppendingPathComponent:path].stringByStandardizingPath;
}

// Claude Code's own sign-in and settings, and its state, which hold what it signs in with: this module's facts.
static NSDictionary *ClaudeCodeKeyFile(NSString *path, NSString *home) {
    if (!home.length) return nil;
    NSString *claude = [home stringByAppendingPathComponent:kClaudeCodeFolder], *name = path.lastPathComponent;
    BOOL own = [path isEqualToString:[home stringByAppendingPathComponent:kClaudeCodeState]]
            || [path isEqualToString:[claude stringByAppendingPathComponent:kClaudeCodeCredentials]]
            || ([path.stringByDeletingLastPathComponent isEqualToString:claude]
                && [name hasPrefix:kClaudeCodeSettings.stringByDeletingPathExtension] && [name hasSuffix:@".json"]);
    return own ? @{@"kind": @"signIn", @"words": @"Claude Code's settings"} : nil;
}

// On a network share (a server's volume, an automounted one), where looking up a name can stall: judged as written
// only.
static BOOL OnShare(NSString *path) {
    for (NSString *share in @[@"/Volumes/", @"/net/", @"/Network/"])
        if ([path hasPrefix:share]) return YES;
    return NO;
}

// The files a glob names (names only, from the folder it's in), read to its end, as names are cheap and a cut would
// leave out whichever came last; none for a word without one (*, ?, [ or {). A pattern whose first wildcard is at the
// top of the disk (/*/…) isn't looked through: it would walk into every volume, a stalled share among them.
static NSArray<NSString *> *GlobNames(NSString *pattern) {
    NSRange wild = [pattern rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"*?[{"]];
    if (wild.location == NSNotFound) return @[];
    NSString *fixed = [pattern substringToIndex:wild.location];
    if ([fixed rangeOfString:@"/" options:NSBackwardsSearch].location == 0) return @[];
    glob_t found = {0};
    NSMutableArray *names = [NSMutableArray array];
    if (glob(pattern.fileSystemRepresentation, GLOB_NOSORT | GLOB_BRACE, NULL, &found) == 0)
        for (size_t i = 0; i < found.gl_pathc; i++)
            [names addObject:[NSFileManager.defaultManager stringWithFileSystemRepresentation:found.gl_pathv[i]
                                                                                   length:strlen(found.gl_pathv[i])]];
    globfree(&found);
    return names;
}

NSDictionary<NSString *, NSString *> *GuardKeyFile(NSString *tool, NSDictionary *input, NSString *folder,
                                                   NSString *home, NSArray<NSString *> *hints,
                                                   NSDictionary<NSString *, NSString *> *(^kind)(NSString *path)) {
    if (!kind) return nil;
    NSString *realHome = Real(home) ?: home;
    // The paths it names; and of a command, every other word that names a file that's there, or a glob's files, so a
    // link or a pattern with an ordinary name can't hide a key file. The hints are only the hook's quick first pass.
    BOOL command = [tool isEqualToString:kClaudeToolBash] && [input[kClaudeToolCommand] isKindOfClass:NSString.class];
    NSMutableArray<NSDictionary *> *paths = command ? [NSMutableArray array]
                                                    : [GuardPaths(tool, input, hints) mutableCopy];
    if (command)
        for (NSDictionary *word in CommandWords(input[kClaudeToolCommand])) {
            NSString *whole = Whole(word[@"path"], folder, home);
            NSArray<NSString *> *names = OnShare(whole) ? @[] : GlobNames(whole);
            for (NSString *name in names) [paths addObject:@{@"path": name, @"use": word[@"use"]}];
            // A word a hint is in is judged as written even when there's no such file; any other only when there is.
            if (!names.count && (HasHint(word[@"path"], hints) || (!OnShare(whole) && Real(whole))))
                [paths addObject:word];
        }
    for (NSDictionary *each in paths) {
        NSString *path = Whole(each[@"path"], folder, home);
        NSString *real = OnShare(path) ? nil : Real(path);
        NSMutableArray<NSString *> *ways = [NSMutableArray arrayWithObject:path];
        if (real) [ways addObject:real];
        // One reached through the home folder's own real path (/private/var/… for /var/…) is judged from the home
        // folder as it's named too, where the kinds look for its places.
        NSString *realTop = [realHome stringByAppendingString:@"/"];
        if ([real hasPrefix:realTop])
            [ways addObject:[home stringByAppendingPathComponent:[real substringFromIndex:realTop.length]]];
        NSDictionary *found = nil;
        for (NSString *one in ways) {
            found = kind(one) ?: ClaudeCodeKeyFile(one, home) ?: ClaudeCodeKeyFile(one, realHome);
            if (found) break;
        }
        if (!found) continue;
        if ([each[@"use"] isEqualToString:@"sourced"] && [found[@"kind"] isEqualToString:@"shell"]) continue;
        if ([each[@"use"] isEqualToString:@"sshKey"] && [found[@"kind"] isEqualToString:@"ssh"]) continue;
        NSMutableDictionary *said = [found mutableCopy];
        said[@"path"] = each[@"path"];
        return said;
    }
    return nil;
}

NSString *GuardWhy(NSDictionary<NSString *, NSString *> *found) {
    if (!found) return nil;
    if ([found[@"kind"] isEqualToString:@"ssh"])
        return @"It's an SSH private key: what Claude reads goes to Anthropic.";
    return [NSString stringWithFormat:@"Keys are often kept in %@: what Claude reads goes to Anthropic.",
                                      found[@"words"]];
}
