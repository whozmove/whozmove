// Reach: how far Storage may go into your folders without Full Disk Access, so macOS never asks you anything. One rule
// that the map, its git and Keys each ask, so they keep it alike.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// How far the map may go into a folder without Full Disk Access: open; on the way to one of Clean up's stores, where
// only its names and its files' sizes are read and its folders opened only on the way or in a store; or closed, never
// opened. In macOS's own folders in the home folder (kHomeFoldersMacOSKeeps, in StorageFacts) only Clean up's stores
// and the folders on the way to them are open; a Photos, Music or TV library is closed wherever it is; everything else
// is open.
typedef NS_ENUM(NSInteger, Reach) { ReachOpen, ReachOnTheWay, ReachClosed };
Reach ReachWithoutAccess(NSString *path);
// Without Full Disk Access, what keeps git from looking through the checkout at `root` (git status, ls-files and the
// rest open every folder in it), if anything: your home folder, in it or above it, which holds macOS's own folders; a
// folder ReachWithoutAccess doesn't open, by its words and where its links lead, as git follows them: the checkout's
// own, its .git when that's a link, or, for a worktree, where its .git file says its repo's data is; or a Photos,
// Music or TV library in it. `root` may be spelt as the home
// folder's real path, as git gives it. `holdsLibrary` is what the caller knows of the library (the map, from what it
// measured), or nil to have it looked for by name, never opening one. The map's git and Keys both ask it, and what a
// part kept for it says comes from it, so the rule and its words are one.
typedef NS_ENUM(NSInteger, GitWaits) { GitWaitsNot, GitWaitsHome, GitWaitsGuarded, GitWaitsLibrary };
GitWaits WhyGitWaitsWithoutAccess(NSString *root, NSNumber *holdsLibrary);
// Whether git may look through it: nothing keeps it.
BOOL GitMayLookWithoutAccess(NSString *root, NSNumber *holdsLibrary);
// For the tests: the same, looking for a library as on a disk that never says what kind each thing in a folder is.
GitWaits WhyGitWaitsIfKindsUnsaid(NSString *root);

// What the rule is made of, which the map's measure uses too: a folder's path without a slash at its end, which a HOME
// can be set with, so it's the same folder as its parts see; the home folder as the map's paths are made from it;
// whether a folder's name says it's a Photos, Music or TV library; and whether a path is a folder or inside it.
NSString *NoEndSlash(NSString *path);
NSString *HomeFolder(void);
BOOL IsMediaLibrary(NSString *name);
BOOL Within(NSString *path, NSString *folder);
