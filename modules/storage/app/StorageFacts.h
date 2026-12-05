// StorageFacts: what the map relies on about macOS and the tools that keep big stores in your home folder, which they
// could change: macOS's own folders, which it guards, its media apps' libraries, those kept in the cloud, the folders
// that stay though what's in them can go, and the stores a tool keeps that only it should clean. Paths are within the
// home folder unless they start with /.
// The version these were last checked with is in docs/using/install.md ("What it's tested with").
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// macOS's own folders in the home folder. macOS guards what's in them, for itself and for the apps that keep things
// there (app data in Library, Photos', Music's and TV's libraries in Pictures, Music and Movies), and opening a guarded
// folder without Full Disk Access makes macOS ask you (Desktop, Documents, Downloads, Apple Music's library, other
// apps' data) or refuses. Which folders in them are guarded depends on the apps a Mac has and on its macOS, so without
// Full Disk Access the map opens nothing in them but Clean up's stores and the folders on the way to them (Reach's
// ReachWithoutAccess), and shows the rest as what it can't look inside. A folder you or a tool made in your home
// folder is never one macOS guards, but for a media library moved there (below).
extern NSArray<NSString *> *const kHomeFoldersMacOSKeeps;
// The kinds of folder (by their name's extension) that hold a Photos, Music or TV library. macOS guards each where its
// app made it; one moved elsewhere may be guarded too, so without Full Disk Access the map opens none, wherever it is.
extern NSArray<NSString *> *const kMediaLibraryKinds;
// Folders kept in the cloud by an app (File Provider: iCloud Drive, and the folders of others such as Dropbox):
// looking through one can make its app fetch it, so the map never does, Full Disk Access or not. Anything else kept
// only in the cloud (Desktop and Documents in iCloud) reads as one it can't look inside (MeasureTop).
extern NSArray<NSString *> *const kCloudFolders;
// Folders that stay, though what's in them can go: the home folder itself (""), its Library and the places apps keep
// their data, Applications, Claude Code's own folder.
extern NSArray<NSString *> *const kKeptFolders;
// The folders outside the home folder the map measures, beside it and its Applications.
extern NSArray<NSString *> *const kSharedFolders;
// A tool's own store, by its folder, and what to say of it: only the tool should clean it (Docker's disk, Xcode's
// simulators), which Clean up does with the tool's own command.
extern NSDictionary<NSString *, NSString *> *const kToolStores;
