// LFSPointers: what Git LFS keeps in git in place of a file, worked out by Whozmove itself, so its git reads show a Git
// LFS project's changes right without running git-lfs.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
//
// Git LFS's, checked with 3.8.1: git keeps a pointer of three lines for a file, `version
// https://git-lfs.github.com/spec/v1`, `oid sha256:<the file's SHA-256>` and `size <its bytes>`, under 1024 bytes. An
// empty file is kept as it is, and a file that's already a pointer (not downloaded yet) goes through as it is. git's
// own, checked with 2.50.1 (gitattributes, "Long Running Filter Process"): a filter's `process` is started once for a
// command and asked about each file over its input and output, in packets.
#import <Foundation/Foundation.h>

// The filter Git LFS's files name in .gitattributes.
extern NSString *const kLFSFilter;
// The helper run that answers git for it (the git module's helperRuns), and the command git starts it with.
extern NSString *const kLFSPointersFlag;
NSString *LFSPointersCommand(void);
// What git keeps for a file of `size` bytes with this SHA-256, whose first bytes are `head` (all of them, for a file of
// under 1024 bytes).
NSData *LFSPointerFor(NSData *head, unsigned long long size, NSData *sha256);
// Answers git over `in` and `out` until it closes them: 0, or 1 when what it sent can't be read.
int LFSPointersRun(FILE *in, FILE *out);
