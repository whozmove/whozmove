// GitReads: the one way Whozmove runs git by itself, and the settings it runs it with, so its own git reads run nothing
// a project names.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "GitReads.h"
#import "Files.h"
#import "LFSPointers.h"
#import "Processes.h"
#import "Text.h"
#include <errno.h>
#include <sys/stat.h>

// What holds for every read, whatever is set in a checkout.
static NSArray<NSArray<NSString *> *> *FixedSettings(void) {
    return @[
        @[@"core.fsmonitor", @"false"], @[@"core.hooksPath", @"/dev/null"], @[@"core.pager", @"cat"],
        @[@"diff.external", @""], @[@"diff.submodule", @"short"], @[@"log.showSignature", @"false"],
        @[@"gpg.program", @"/usr/bin/false"], @[@"gpg.openpgp.program", @"/usr/bin/false"],
        @[@"gpg.ssh.program", @"/usr/bin/false"], @[@"gpg.x509.program", @"/usr/bin/false"]];
}

// The commands that never open the files on the disk, so no filter comes into them: only those Whozmove runs, and any
// other counts as one that does.
static BOOL OpensFiles(NSString *command, NSArray<NSString *> *words) {
    if ([@[@"rev-parse", @"rev-list", @"symbolic-ref", @"for-each-ref", @"show-ref", @"check-ref-format", @"merge-base",
           @"remote", @"config", @"branch", @"worktree", @"check-ignore", @"log", @"show"] containsObject:command])
        return NO;
    if ([command isEqual:@"cat-file"])
        for (NSString *word in words)
            if ([word hasPrefix:@"--filters"] || [word hasPrefix:@"--textconv"]) return YES;
    if ([command isEqual:@"cat-file"]) return NO;
    // Only before any `--`: after it, it's a file's name.
    if ([command isEqual:@"diff"])
        return [words indexOfObject:@"--cached"] >= MIN([words indexOfObject:@"--"], words.count);
    if ([command isEqual:@"ls-files"]) {
        // Written in full: what's listed, never what has changed on the disk (-m, -d).
        NSArray *lists = @[@"-z", @"-s", @"-co", @"--cached", @"--others", @"--exclude-standard", @"--full-name"];
        for (NSString *word in words) {
            if ([word isEqual:@"--"]) break;
            if ([word hasPrefix:@"-"] && ![lists containsObject:word]) return YES;
        }
        return NO;
    }
    return YES;
}

// `base` with settings carried in the environment, as git -c can't name every one, and git hands them on to the git it
// runs in a submodule. Any already there are dropped, as those of git -c would win over them; so is a pathspec's
// being literal, as the lookup below names the whole checkout with one that isn't.
static NSMutableDictionary<NSString *, NSString *> *With(NSArray<NSArray<NSString *> *> *settings,
                                                         NSDictionary<NSString *, NSString *> *base) {
    NSMutableDictionary *environment = [base ?: NSProcessInfo.processInfo.environment mutableCopy];
    for (NSString *key in environment.allKeys)
        if ([key hasPrefix:@"GIT_CONFIG_KEY_"] || [key hasPrefix:@"GIT_CONFIG_VALUE_"]
            || [@[@"GIT_CONFIG_PARAMETERS", @"GIT_LITERAL_PATHSPECS"] containsObject:key])
            [environment removeObjectForKey:key];
    environment[@"GIT_CONFIG_COUNT"] = @(settings.count).stringValue;
    [settings enumerateObjectsUsingBlock:^(NSArray<NSString *> *setting, NSUInteger i, BOOL *stop) {
        environment[[NSString stringWithFormat:@"GIT_CONFIG_KEY_%lu", (unsigned long)i]] = setting[0];
        environment[[NSString stringWithFormat:@"GIT_CONFIG_VALUE_%lu", (unsigned long)i]] = setting[1];
    }];
    environment[@"GIT_OPTIONAL_LOCKS"] = @"0";
    environment[@"GIT_PAGER"] = @"cat";
    environment[@"GIT_TERMINAL_PROMPT"] = @"0";
    // Never online: a partial clone fetches what it lacks from its remotes. An older git knows only the second, the
    // names of the protocols it may use: one made up as the app starts, which nothing else knows.
    static NSString *noProtocol;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ noProtocol = NSUUID.UUID.UUIDString; });
    environment[@"GIT_NO_LAZY_FETCH"] = @"1";
    environment[@"GIT_ALLOW_PROTOCOL"] = noProtocol;
    return environment;
}

static NSDictionary *Run(NSDictionary *environment, NSString *root, NSArray<NSString *> *arguments) {
    NSString *git = DeveloperToolsGit();
    if (!git || !environment || !root.length) return nil;
    return RunToolWithin(git, [@[@"--no-optional-locks", @"-C", root] arrayByAddingObjectsFromArray:arguments], nil,
                         environment, 20);
}

// Whether what git printed could be read: it ran, and ended as one of `ends` (0, or 1 for a search that found nothing).
static BOOL Ended(NSDictionary *run, int atMost) {
    return run && [run[@"status"] intValue] >= 0 && [run[@"status"] intValue] <= atMost;
}

// The text between two bytes of what git printed, exactly as it is, or nil when it isn't UTF-8. Its words are taken
// apart byte by byte: in a string, a character can join the one before it, and hide a dot or a line's end.
static NSString *Between(const char *from, const char *to) {
    return [[NSString alloc] initWithBytes:from length:(NSUInteger)(to - from) encoding:NSUTF8StringEncoding];
}

// Adds the filters and hooks set by name in the checkout at `root` (filter.<name>, hook.<name>), and in each repo inside
// it that its index names (a submodule, or a repo added as one), as git looks in those too; NO when they can't all be
// read.
static BOOL AddNamed(NSString *root, NSDictionary *environment, NSMutableSet<NSString *> *names,
                     NSMutableSet<NSString *> *seen) {
    NSString *real = RealPath(root) ?: root;
    if ([seen containsObject:real]) return YES;
    [seen addObject:real];
    NSDictionary *set = Run(environment, root, @[@"config", @"-z", @"--name-only", @"--get-regexp",
                                                  @"^(filter|hook)\\."]);
    if (!Ended(set, 1)) return NO;
    // <filter or hook>.<name>.<what>, a zero byte after each; a name may have dots of its own.
    NSData *out = set[@"out"];
    for (const char *at = out.bytes, *end = at + out.length; at < end;) {
        const char *stop = memchr(at, 0, (size_t)(end - at)) ?: end, *first = memchr(at, '.', (size_t)(stop - at)),
                   *last = stop;
        while (first && last > first && *--last != '.') {}
        if (!first) return NO;
        if (last > first) {
            NSString *name = Between(at, last);
            if (!name) return NO;
            [names addObject:name];
        }
        at = stop + 1;
    }
    // The whole index, from a folder inside the checkout too.
    NSDictionary *index = Run(environment, root, @[@"ls-files", @"-s", @"-z", @"--full-name", @"--", @":/"]);
    if (!Ended(index, 0)) return NO;
    out = index[@"out"];
    NSMutableArray<NSString *> *inside = [NSMutableArray array];
    for (const char *at = out.bytes, *end = at + out.length; at < end;) {
        const char *stop = memchr(at, 0, (size_t)(end - at)) ?: end, *tab = memchr(at, '\t', (size_t)(stop - at));
        // "160000 <commit> <stage>\t<path>": a repo; any other mode is a file's.
        if (tab && stop - at > 7 && memcmp(at, "160000 ", 7) == 0) {
            NSString *path = Between(tab + 1, stop);
            if (!path) return NO;
            [inside addObject:path];
        }
        at = stop + 1;
    }
    if (!inside.count) return YES;
    // The folder's own name, all but the one line end git puts after it.
    NSData *top = Run(environment, root, @[@"rev-parse", @"--show-toplevel"])[@"out"];
    NSString *folder = top.length > 1 ? Between(top.bytes, (const char *)top.bytes + top.length - 1) : nil;
    if (!folder.isAbsolutePath) return NO;
    // As git itself starts one there (submodule.c's is_submodule_modified, 2.33 to 2.50): in its folder, with its .git.
    // One git can't open that way, it runs nothing in either, so it's left out; one that didn't answer isn't.
    NSMutableDictionary *there = [environment mutableCopy];
    there[@"GIT_DIR"] = @".git";
    for (NSString *path in inside) {
        NSString *repo = [NSString stringWithFormat:@"%@/%@", folder, path];
        struct stat st;
        if (lstat([repo stringByAppendingString:@"/.git"].UTF8String, &st) != 0
            && (errno == ENOENT || errno == ENOTDIR))
            continue;
        NSDictionary *opens = Run(there, repo, @[@"rev-parse", @"--git-dir"]);
        if ([opens[@"status"] intValue] == 128) continue;
        if (!Ended(opens, 0) || !AddNamed(repo, there, names, seen)) return NO;
    }
    return YES;
}

// The settings for reads that open the files in the checkout at `root`: the fixed ones, and each filter and hook set
// there off by its name, but for Git LFS's filter, which Whozmove answers itself. Nil when they can't be read. A hook
// set by name (git 2.54 and later) isn't in core.hooksPath, and git has had one switch for them all only since 2.55.
static NSArray<NSArray<NSString *> *> *SettingsFor(NSString *root, NSDictionary *base) {
    NSMutableSet<NSString *> *names = [NSMutableSet set];
    if (!AddNamed(root, With(FixedSettings(), base), names, [NSMutableSet set])) return nil;
    NSString *lfs = [@"filter." stringByAppendingString:kLFSFilter];
    [names addObject:lfs];
    NSMutableArray *settings = [FixedSettings() mutableCopy];
    for (NSString *name in [names.allObjects sortedArrayUsingSelector:@selector(compare:)]) {
        NSString *(^key)(NSString *) = ^(NSString *what) { return [NSString stringWithFormat:@"%@.%@", name, what]; };
        if ([name hasPrefix:@"hook."]) {
            [settings addObject:@[key(@"enabled"), @"false"]];
            continue;
        }
        // `process` comes before `clean`, and even an empty one keeps git from the other.
        NSString *process = [name isEqual:lfs] ? LFSPointersCommand() : @"";
        [settings addObjectsFromArray:@[@[key(@"clean"), @""], @[key(@"smudge"), @""], @[key(@"process"), process],
                                        @[key(@"required"), @"false"]]];
    }
    return settings;
}

NSDictionary<NSString *, NSString *> *GitReadEnvironment(NSString *root, NSDictionary<NSString *, NSString *> *base) {
    NSArray *settings = SettingsFor(root, base);
    NSMutableDictionary *environment = With(settings ?: FixedSettings(), base);
    if (!settings) environment[@"GIT_DIR"] = @"/dev/null";
    // A program finds git on its PATH: the developer tools' is first there, the one the names above were read with, as
    // another version can read a checkout's settings another way.
    NSString *git = DeveloperToolsGit();
    if (git) environment[@"PATH"] = [NSString stringWithFormat:@"%@:%@", git.stringByDeletingLastPathComponent,
                                                               environment[@"PATH"] ?: @"/usr/bin:/bin"];
    return environment;
}

NSDictionary *GitReadIn(NSDictionary<NSString *, NSString *> *environment, NSString *root,
                        NSArray<NSString *> *arguments) {
    // Nothing runs with an environment whose settings couldn't be read.
    if ([environment[@"GIT_DIR"] isEqual:@"/dev/null"]) return nil;
    NSUInteger at = 0;
    while (at < arguments.count && [arguments[at] hasPrefix:@"-"]) at += [arguments[at] isEqual:@"-c"] ? 2 : 1;
    if (at >= arguments.count || !DeveloperToolsGit()) return nil;
    NSString *command = arguments[at];
    NSArray<NSString *> *words = [arguments subarrayWithRange:NSMakeRange(at + 1, arguments.count - at - 1)];
    if (!environment)
        environment = OpensFiles(command, words) ? GitReadEnvironment(root, nil) : With(FixedSettings(), nil);
    if ([environment[@"GIT_DIR"] isEqual:@"/dev/null"]) return nil;
    NSMutableArray *all = [NSMutableArray arrayWithObject:@"--no-optional-locks"];
    [all addObjectsFromArray:[arguments subarrayWithRange:NSMakeRange(0, at)]];
    [all addObjectsFromArray:@[@"-C", root, command]];
    // What's in a file as git keeps it, never as a program a checkout names would show it.
    if ([@[@"diff", @"log", @"show"] containsObject:command])
        [all addObjectsFromArray:@[@"--no-ext-diff", @"--no-textconv"]];
    else if ([command isEqual:@"blame"]) [all addObject:@"--no-textconv"];
    [all addObjectsFromArray:words];
    return RunToolWithin(DeveloperToolsGit(), all, nil, environment, 20);
}

NSDictionary *GitRead(NSString *root, NSArray<NSString *> *arguments) {
    return root.length ? GitReadIn(nil, root, arguments) : nil;
}

BOOL GitReadStillHolds(NSDictionary<NSString *, NSString *> *environment, NSString *root) {
    // Asked of the checkout itself, whichever one the environment names.
    NSMutableDictionary *base = [environment mutableCopy];
    [base removeObjectForKey:@"GIT_DIR"];
    NSArray<NSArray<NSString *> *> *settings = SettingsFor(root, base);
    if (!settings) return [environment[@"GIT_DIR"] isEqual:@"/dev/null"];
    NSMutableDictionary *held = [NSMutableDictionary dictionary];
    for (NSInteger i = 0, count = [environment[@"GIT_CONFIG_COUNT"] integerValue]; i < count; i++) {
        NSString *key = environment[[NSString stringWithFormat:@"GIT_CONFIG_KEY_%ld", (long)i]];
        if (key) held[key] = environment[[NSString stringWithFormat:@"GIT_CONFIG_VALUE_%ld", (long)i]] ?: @"";
    }
    for (NSArray<NSString *> *setting in settings)
        if (![held[setting[0]] isEqual:setting[1]]) return NO;
    return YES;
}

BOOL GitVersionReads(NSString *said) {
    int major = 0, minor = 0;
    if (sscanf(said.UTF8String ?: "", "git version %d.%d", &major, &minor) != 2) return NO;
    return major > 2 || (major == 2 && minor >= 33);
}
