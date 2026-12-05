// PermissionsFacts: what Whozmove relies on about where macOS keeps its record of what each app may do, which a new
// macOS could change. When it does, the fix goes here. The versions these were last checked with are in
// docs/using/install.md ("What it's tested with").
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// The folder macOS keeps those records in, both the Mac's (from /) and your own (from your home folder): refused
// without Full Disk Access, without a word. macOS 27 keeps none in your home folder.
extern NSString *const kPermissionsFolder;
// The Mac's own record, in that folder from /: kept by every macOS, and readable only with Full Disk Access.
extern NSString *const kMacPermissionsRecord;
