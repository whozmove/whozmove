// FolderWatch: tells when something in a folder may have changed, from macOS's file system events, so what's read from
// it is read again only then, rather than on a clock.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import <CoreServices/CoreServices.h>

// Starts telling changes (the rows, as the app launches). Until then, and in a print run, which never starts it, no
// folder is watched, so each reader reads on its clock. Main thread only.
void StartFolderWatch(void);
// Watches these folders for `watcher`, alongside the ones other watchers asked for, and stops watching any no watcher
// asks for any more; the same list again costs nothing. Main thread only.
void WatchFolders(NSString *watcher, NSSet<NSString *> *folders);
// Whether a folder is being watched, so its changes are told: NO before it's asked for, before StartFolderWatch, while
// the watch is being started, for a folder on a volume that isn't this Mac's own (macOS can't tell its changes), or
// when macOS couldn't watch it; then it has to be read on a clock instead. A folder that isn't there counts as
// watched, as there's nothing in it to read: it's looked for again at each ask (WatchFolders), and once it's there its
// count moves, so it's read. Main thread only.
BOOL FolderWatched(NSString *folder);
// How many times, since it was first watched, something in a folder (or in one inside it) may have changed. A reader
// keeps the number it read at, taken as its read starts, and reads again once it has moved. Main thread only.
NSUInteger FolderChanges(NSString *folder);
// Which of the folders watched (each by the paths it's told by: itself, and its real path when that differs) an event
// macOS told reaches: one at `path` reaches the folders it's in; one about a folder as a whole (macOS couldn't keep up
// under it, the folder itself was moved or removed, a volume came or went there) also reaches the folders inside it;
// and events macOS says it dropped reach every one. Plain, for the tests.
NSSet<NSString *> *FoldersReached(NSDictionary<NSString *, NSArray<NSString *> *> *watched, NSString *path,
                                  FSEventStreamEventFlags flags);
