// GitReads: the one way Whozmove runs git by itself, and the settings it runs it with, so its own git reads run nothing
// a project names. Every other file reads a checkout through it (tests/checks/git-reads.py).
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// git run in `root` to read (or, for Clean up, to forget worktrees that are gone), as RunTool runs a program:
// `arguments` are the command and its words, after any options of git's own the caller needs (-c <setting>,
// --literal-pathspecs). A read changes no file there, though a `git diff` notes in the index the files whose date alone
// has changed (a `git status` doesn't, with no optional locks, so it never fails a commit made at that moment). It goes
// online for nothing, and starts no program but git and Whozmove itself (LFSPointers). Nil when git didn't run: Apple's
// developer tools aren't there, or the settings can't be read, so no caller takes it for an empty answer. Blocking.
NSDictionary *GitRead(NSString *root, NSArray<NSString *> *arguments);
// The same settings as an environment, for a program that runs git in `root` itself: `base`, or this app's own
// environment when nil, with them, and the developer tools' git first on its PATH. When the settings there couldn't be
// read, git finds no checkout in it. Blocking.
NSDictionary<NSString *, NSString *> *GitReadEnvironment(NSString *root, NSDictionary<NSString *, NSString *> *base);
// git run as GitRead runs it, with an environment GitReadEnvironment gave for `root`: for several reads made at once.
NSDictionary *GitReadIn(NSDictionary<NSString *, NSString *> *environment, NSString *root,
                        NSArray<NSString *> *arguments);
// Whether an environment GitReadEnvironment gave for `root` still holds for the settings there now; one where git finds
// no checkout does until they can be read. Blocking.
BOOL GitReadStillHolds(NSDictionary<NSString *, NSString *> *environment, NSString *root);
// Whether git takes these settings from its environment and hands them on to the git it runs in a submodule, by what
// `git --version` says: 2.33 and later. NO for words that name no version.
BOOL GitVersionReads(NSString *said);
