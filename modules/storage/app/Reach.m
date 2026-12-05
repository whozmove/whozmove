// Reach: how far Storage may go into your folders without Full Disk Access (Reach.h).
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <dirent.h>
#import <fcntl.h>
#import <sys/stat.h>
#import <unistd.h>
#import "Reach.h"
#import "StorageFacts.h"
#import "CleanUpFacts.h"
#import "Files.h"
#import "Git.h"

NSString *NoEndSlash(NSString *path) {
    while (path.length > 1 && [path hasSuffix:@"/"]) path = [path substringToIndex:path.length - 1];
    return path;
}

NSString *HomeFolder(void) {
    return NoEndSlash(Home());
}

BOOL IsMediaLibrary(NSString *name) {
    return [kMediaLibraryKinds containsObject:name.pathExtension.lowercaseString];
}

BOOL Within(NSString *path, NSString *folder) {
    return [path isEqualToString:folder] || [path hasPrefix:[folder stringByAppendingString:@"/"]];
}

Reach ReachWithoutAccess(NSString *path) {
    // Your disk doesn't tell names apart by case, so neither does this: "movies" is macOS's Movies.
    static NSArray<NSString *> *stores;
    static NSSet<NSString *> *macOSFolders;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        stores = [CleanUpUsualPlaces() valueForKey:@"lowercaseString"];
        macOSFolders = [NSSet setWithArray:[kHomeFoldersMacOSKeeps valueForKey:@"lowercaseString"]];
    });
    path = NoEndSlash(path);
    if (IsMediaLibrary(path)) return ReachClosed;
    NSString *home = HomeFolder();
    if (!Within(path, home) || [path isEqualToString:home]) return ReachOpen;
    NSString *inside = [path substringFromIndex:home.length + 1].lowercaseString;
    if (![macOSFolders containsObject:inside.pathComponents.firstObject]) return ReachOpen;
    BOOL onTheWay = NO;
    for (NSString *store in stores) {
        if (Within(inside, store)) return ReachOpen;
        if (Within(store, inside)) onTheWay = YES;
    }
    return onTheWay ? ReachOnTheWay : ReachClosed;
}

// Whether a Photos, Music or TV library is anywhere in the folder at `path`, found by its name alone: no library is
// ever opened, nor a link followed, nor another disk entered, nor a checkout's .git looked through. A disk that doesn't
// say what kind each thing is (`unsaid`, or DT_UNKNOWN) still has each looked up, and a name that says library counts
// as one whatever it is, so the walk never misses one for want of its kind. Each folder's entry is looked up (fstatat,
// never following a link) before it's opened, so one on another disk, a mount point, is never entered.
static BOOL HoldsMediaLibrary(NSString *path, dev_t dev, BOOL unsaid) {
    int fd = open(path.fileSystemRepresentation, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return NO;
    struct stat opened;
    if (fstat(fd, &opened) != 0 || opened.st_dev != dev) {
        close(fd);
        return NO;
    }
    DIR *dir = fdopendir(fd);
    if (!dir) {
        close(fd);
        return NO;
    }
    NSMutableArray<NSString *> *folders = [NSMutableArray array];
    BOOL library = NO;
    for (struct dirent *entry; !library && (entry = readdir(dir));) {
        if (!strcmp(entry->d_name, ".") || !strcmp(entry->d_name, "..") || !strcmp(entry->d_name, ".git")) continue;
        unsigned char type = unsaid ? DT_UNKNOWN : entry->d_type;
        if (type != DT_DIR && type != DT_UNKNOWN) continue;
        NSString *name = [NSString stringWithUTF8String:entry->d_name];
        if (!name.length) continue;
        if (IsMediaLibrary(name)) {
            library = YES;
            continue;
        }
        struct stat st;
        if (fstatat(dirfd(dir), entry->d_name, &st, AT_SYMLINK_NOFOLLOW) == 0 && S_ISDIR(st.st_mode)
            && st.st_dev == dev)
            [folders addObject:name];
    }
    closedir(dir);
    if (library) return YES;
    for (NSString *name in folders) {
        @autoreleasepool {
            if (HoldsMediaLibrary([path stringByAppendingPathComponent:name], dev, unsaid)) return YES;
        }
    }
    return NO;
}

// A path made whole by its words alone: "." and empty parts dropped, ".." taking the part before it away. Nothing on
// the disk is looked at, as the path may lead into a folder macOS guards.
static NSString *PathByWords(NSString *path) {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    for (NSString *part in [path componentsSeparatedByString:@"/"]) {
        if (!part.length || [part isEqualToString:@"."]) continue;
        if ([part isEqualToString:@".."]) [parts removeLastObject];
        else [parts addObject:part];
    }
    return [@"/" stringByAppendingString:[parts componentsJoinedByString:@"/"]];
}

// The .git file in `dotGit`'s place, its "gitdir:" words (GitFolderNamed) read without following a link, and nothing
// it names opened: the folder git keeps a worktree's data in, from `dir` (the checkout git starts in); nil for none.
static NSString *GitFolderIn(NSString *dotGit, NSString *dir) {
    struct stat st;
    if (lstat(dotGit.fileSystemRepresentation, &st) != 0 || !S_ISREG(st.st_mode) || st.st_size > 4096) return nil;
    int fd = open(dotGit.fileSystemRepresentation, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) return nil;
    char buffer[4096];
    ssize_t got = read(fd, buffer, sizeof buffer);
    close(fd);
    NSString *text = got > 0 ? [[NSString alloc] initWithBytes:buffer length:got encoding:NSUTF8StringEncoding] : nil;
    NSString *named = GitFolderNamed(text, dir);
    return named ? PathByWords(named) : nil;
}

static GitWaits WhyGitWaits(NSString *root, NSNumber *holdsLibrary, BOOL unsaid) {
    // A path git gives has its links followed: one within the home folder's real path is spelt as the home folder is,
    // so the rule sees macOS's folders there.
    NSString *home = HomeFolder(), *real = NoEndSlash(RealPath(home) ?: home);
    NSString *(^spelt)(NSString *) = ^NSString *(NSString *path) {
        path = NoEndSlash(path);
        if (![real isEqualToString:home] && Within(path, real))
            path = [home stringByAppendingString:[path substringFromIndex:real.length]];
        return path;
    };
    // Every folder git goes into is judged by its words and then where its links lead (~/code leading into
    // ~/Documents), as git follows them. The words come first, so a path into a guarded folder is never looked up;
    // finding where an open one leads opens nothing.
    GitWaits (^judged)(NSString *) = ^GitWaits(NSString *path) {
        path = spelt(path);
        for (int pass = 0; pass < 2; pass++) {
            if (Within(home, path) || [path isEqualToString:@"/"]) return GitWaitsHome;
            if (ReachWithoutAccess(path) != ReachOpen) return GitWaitsGuarded;
            NSString *leads = spelt(RealPath(path) ?: path);
            if ([leads isEqualToString:path]) break;
            path = leads;
        }
        return GitWaitsNot;
    };
    root = spelt(root);
    GitWaits waits = judged(root);
    if (waits != GitWaitsNot) return waits;
    NSString *where = spelt(RealPath(root) ?: root);
    // Where git keeps the checkout's data: its .git, followed if it's a link; for a worktree, the folder its .git file
    // names and, for one in .git/worktrees/<name>, the repo's own .git. Each is judged as the checkout is.
    NSString *dotGit = [where stringByAppendingPathComponent:@".git"];
    struct stat st;
    if (lstat(dotGit.fileSystemRepresentation, &st) == 0 && S_ISLNK(st.st_mode)) {
        if ((waits = judged(dotGit)) != GitWaitsNot) return waits;
        dotGit = spelt(RealPath(dotGit) ?: dotGit);
    }
    NSString *gitdir = GitFolderIn(dotGit, where);
    if (gitdir) {
        NSString *above = gitdir.stringByDeletingLastPathComponent;
        for (NSString *data in [above.lastPathComponent isEqualToString:@"worktrees"]
                                   ? @[gitdir, above.stringByDeletingLastPathComponent] : @[gitdir])
            if ((waits = judged(data)) != GitWaitsNot) return waits;
    }
    if (holdsLibrary) return holdsLibrary.boolValue ? GitWaitsLibrary : GitWaitsNot;
    return lstat(where.fileSystemRepresentation, &st) == 0 && HoldsMediaLibrary(where, st.st_dev, unsaid)
        ? GitWaitsLibrary : GitWaitsNot;
}

GitWaits WhyGitWaitsWithoutAccess(NSString *root, NSNumber *holdsLibrary) {
    return WhyGitWaits(root, holdsLibrary, NO);
}

BOOL GitMayLookWithoutAccess(NSString *root, NSNumber *holdsLibrary) {
    return WhyGitWaitsWithoutAccess(root, holdsLibrary) == GitWaitsNot;
}

GitWaits WhyGitWaitsIfKindsUnsaid(NSString *root) {
    return WhyGitWaits(root, nil, YES);
}
