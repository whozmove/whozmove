// GuardReads: whether a tool a session asks to run reads a file that usually holds keys, for Keys' guard (AgentGuard):
// the paths it was given, judged by the kinds Storage gives (KeyFileKind) as written and as they really are, and the
// words a request for your OK says about it.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// The paths a tool reads by its input, each {path, use}: Read's file, Grep's path and glob, and of a command's words
// those with one of `hints` in them (ignoring case), as a path, with `use` read, sourced (after `source` or `.`, which
// runs the file without showing it) or sshKey (after ssh's, scp's or sftp's -i, which signs in with it without showing
// it). Quotes are taken off; a word's `name=` or a leading @ or < goes too (--env-file=.env, curl -d @.env).
NSArray<NSDictionary<NSString *, NSString *> *> *GuardPaths(NSString *tool, NSDictionary *input,
                                                           NSArray<NSString *> *hints);

// The first key file a tool reads, {path, kind, words}, or nil: each path from GuardPaths, and of a command every other
// word that names a file that's there or a glob's files (names only, nothing opened), from `folder` when it isn't
// whole and from `home` after ~ or $HOME, judged as written and as it really is, links followed; on a network share
// (/Volumes, /net, /Network), as written only. Your shell's settings
// sourced and an SSH key given to ssh -i are let through, as running a file doesn't show Claude its lines; a .env
// sourced isn't, as `source .env && echo $KEY` shows the key. Claude Code's own sign-in and settings count too.
NSDictionary<NSString *, NSString *> *GuardKeyFile(NSString *tool, NSDictionary *input, NSString *folder,
                                                   NSString *home, NSArray<NSString *> *hints,
                                                   NSDictionary<NSString *, NSString *> *(^kind)(NSString *path));

// What a request for your OK says of the key file it reads, in a line under it.
NSString *GuardWhy(NSDictionary<NSString *, NSString *> *found);
