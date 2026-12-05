// FolderWatch: tells when something in a folder may have changed, from macOS's file system events.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "FolderWatch.h"
#include <sys/mount.h>
#import "Files.h"

// How long macOS gathers events before telling them, in seconds: a hook writing its record is a burst of them.
static const CFTimeInterval kLatency = 0.3;

// One stream over every folder asked for, told by folder (a burst of writes in one is one event). Each watcher's
// folders; the folders asked for as the stream was last started over them (nil once one of them was moved or removed,
// so the next ask starts it again); each folder watched now, with the paths it's told by; those asked for that weren't
// there, which have nothing in them to read until they are (looked for again at each ask); and each folder's count.
static FSEventStreamRef stream;
static BOOL started, streaming;
static NSMutableDictionary<NSString *, NSSet<NSString *> *> *asked;
static NSSet<NSString *> *watching;
static NSDictionary<NSString *, NSArray<NSString *> *> *watched;
static NSSet<NSString *> *absent;
static NSMutableDictionary<NSString *, NSNumber *> *counts;

// Whether `path` is `folder` or inside it.
static BOOL Inside(NSString *path, NSString *folder) {
    return folder.length && ([path isEqualToString:folder] || [path hasPrefix:[folder stringByAppendingString:@"/"]]);
}

NSSet<NSString *> *FoldersReached(NSDictionary<NSString *, NSArray<NSString *> *> *folders, NSString *path,
                                  FSEventStreamEventFlags flags) {
    if (flags & (kFSEventStreamEventFlagUserDropped | kFSEventStreamEventFlagKernelDropped
                 | kFSEventStreamEventFlagEventIdsWrapped))
        return [NSSet setWithArray:folders.allKeys];
    BOOL whole = (flags & (kFSEventStreamEventFlagMustScanSubDirs | kFSEventStreamEventFlagRootChanged
                           | kFSEventStreamEventFlagMount | kFSEventStreamEventFlagUnmount)) != 0;
    NSMutableSet<NSString *> *reached = [NSMutableSet set];
    for (NSString *folder in folders)
        for (NSString *each in folders[folder])
            if (Inside(path, each) || (whole && Inside(each, path))) {
                [reached addObject:folder];
                break;
            }
    return reached;
}

static void Told(ConstFSEventStreamRef from, void *info, size_t count, void *paths,
                 const FSEventStreamEventFlags flags[], const FSEventStreamEventId ids[]) {
    char **each = paths;
    for (size_t i = 0; i < count; i++) {
        if (flags[i] & kFSEventStreamEventFlagHistoryDone) continue;
        NSString *path = [NSFileManager.defaultManager stringWithFileSystemRepresentation:each[i]
                                                                                   length:strlen(each[i])];
        while (path.length > 1 && [path hasSuffix:@"/"]) path = [path substringToIndex:path.length - 1];
        for (NSString *folder in FoldersReached(watched, path, flags[i]))
            counts[folder] = @(counts[folder].unsignedIntegerValue + 1);
        // A folder watched was moved or removed: the stream is started again at the next ask, which finds it gone (and
        // so not watched, read on its clock) or back.
        if (flags[i] & kFSEventStreamEventFlagRootChanged) watching = nil;
    }
}

// Stops the stream, giving the last event it had told, so the next one starts from there and nothing is missed between.
static FSEventStreamEventId Stop(void) {
    if (!stream) return 0;
    FSEventStreamEventId last = FSEventStreamGetLatestEventId(stream);
    FSEventStreamStop(stream);
    FSEventStreamInvalidate(stream);
    FSEventStreamRelease(stream);
    stream = NULL;
    return last;
}

static FSEventStreamRef Start(NSArray<NSString *> *paths, FSEventStreamEventId since) {
    if (!paths.count) return NULL;
    FSEventStreamRef made = FSEventStreamCreate(NULL, Told, NULL, (__bridge CFArrayRef)paths,
                                                since ?: kFSEventStreamEventIdSinceNow, kLatency,
                                                kFSEventStreamCreateFlagWatchRoot);
    if (!made) return NULL;
    FSEventStreamSetDispatchQueue(made, dispatch_get_main_queue());
    if (!FSEventStreamStart(made)) {
        FSEventStreamInvalidate(made);
        FSEventStreamRelease(made);
        return NULL;
    }
    return made;
}

// Whether a folder is there.
static BOOL There(NSString *path) {
    BOOL folder = NO;
    return [NSFileManager.defaultManager fileExistsAtPath:path isDirectory:&folder] && folder;
}

// Whether a folder is on a volume of this Mac's own, whose changes macOS tells (not a network share).
static BOOL OnThisMac(NSString *path) {
    struct statfs volume;
    return statfs(path.fileSystemRepresentation, &volume) == 0 && (volume.f_flags & MNT_LOCAL);
}

// Starts the stream again over the folders to watch now, those that can be, once that's found off the main thread (a
// network share that has stopped answering can hold it up), from where the last one left off, unless a newer list has
// come by then.
static void Restream(NSSet<NSString *> *folders) {
    static dispatch_queue_t finding;
    static NSUInteger restreams;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ finding = dispatch_queue_create("whozmove.folder-watch", DISPATCH_QUEUE_SERIAL); });
    watching = folders;
    NSUInteger asOf = ++restreams;
    dispatch_async(finding, ^{
        NSMutableDictionary<NSString *, NSArray<NSString *> *> *found = [NSMutableDictionary dictionary];
        NSMutableSet<NSString *> *notThere = [NSMutableSet set];
        NSMutableArray<NSString *> *paths = [NSMutableArray array];
        for (NSString *folder in folders) {
            if (!There(folder)) {
                [notThere addObject:folder];
                continue;
            }
            if (!OnThisMac(folder)) continue;
            // Told by its real path, as macOS names what changed.
            NSString *real = RealPath(folder);
            found[folder] = real.length && ![real isEqualToString:folder] ? @[folder, real] : @[folder];
            [paths addObject:folder];
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            if (asOf != restreams) return;
            FSEventStreamEventId since = Stop();
            stream = Start(paths, since);
            streaming = stream != NULL || !paths.count;
            // One that has come since it was last found missing has something to read now.
            for (NSString *folder in found)
                if ([absent containsObject:folder]) counts[folder] = @(counts[folder].unsignedIntegerValue + 1);
            watched = streaming ? found : @{};
            absent = notThere;
        });
    });
}

static void Setup(void) {
    if (asked) return;
    asked = [NSMutableDictionary dictionary];
    counts = [NSMutableDictionary dictionary];
    watched = @{};
    absent = [NSSet set];
}

void StartFolderWatch(void) {
    Setup();
    started = YES;
    NSMutableSet<NSString *> *all = [NSMutableSet set];
    for (NSSet *some in asked.allValues) [all unionSet:some];
    Restream(all);
}

void WatchFolders(NSString *watcher, NSSet<NSString *> *folders) {
    Setup();
    asked[watcher] = [folders copy] ?: [NSSet set];
    NSMutableSet<NSString *> *all = [NSMutableSet set];
    for (NSSet *some in asked.allValues) [all unionSet:some];
    // A folder that wasn't there is looked for again (a stat each), and the stream started again once it is.
    BOOL came = NO;
    for (NSString *folder in absent)
        if ([all containsObject:folder] && There(folder)) came = YES;
    if (started && (came || ![all isEqualToSet:watching])) Restream(all);
}

BOOL FolderWatched(NSString *folder) {
    return started && streaming && folder && (watched[folder] != nil || [absent containsObject:folder]);
}

NSUInteger FolderChanges(NSString *folder) {
    return folder ? counts[folder].unsignedIntegerValue : 0;
}
