// Processes: running processes, the app each belongs to, the flags it started with, and running tools.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Cocoa/Cocoa.h>

BOOL ProcessAlive(pid_t pid);
long long ProcessStartedAt(pid_t pid);
BOOL ProcessStillRunning(pid_t pid, long long started);
BOOL ProcessStopped(pid_t pid);
NSString *ProcessKey(pid_t pid, NSString *procStart);
pid_t ProcessParent(pid_t pid);
NSString *ProcessPath(pid_t pid);
NSString *ProcessFolder(pid_t pid);
NSArray<NSDictionary *> *YourProcesses(void);
NSArray<NSDictionary *> *GroupMembers(pid_t group);
NSArray<NSDictionary *> *ListeningOf(NSArray<NSDictionary *> *members);
NSDictionary *PortHolder(int port);
dev_t ProcessTerminal(pid_t pid, BOOL foregroundOnly);
NSString *TerminalPath(dev_t device);
dev_t TerminalAt(NSString *path);
NSRunningApplication *OwningApp(pid_t pid);
// The first process up a process's tree whose parent `isTop` takes (the one a terminal started for the tab the process
// runs in), or 0, walked each time it's asked.
pid_t FirstProcessUnder(pid_t pid, BOOL (^isTop)(pid_t parent));
// The same, and the terminal device that first process holds (*device): so a `claude` on a terminal of its own inside
// the tab (under `script`, say) is found by the tab's. Asked for each session each second while a terminal is in front,
// and neither changes while both run, so each is kept for the process (by its pid and when it started), under `kind`
// (the caller's name for what `isTop` takes), and walked again only once that first process has ended; that there's
// none is kept for half a minute, as the app may have been starting. 0 and NODEV for none. *walked says whether it
// walked, for the tests. From any thread.
pid_t KeptFirstProcessUnder(NSString *kind, pid_t pid, BOOL (^isTop)(pid_t parent), dev_t *device, BOOL *walked);
NSArray<NSString *> *ProcessArguments(pid_t pid);
NSString *FlagValue(NSArray<NSString *> *args, NSString *flag);
NSDictionary *RunTool(NSString *path, NSArray<NSString *> *arguments, NSString *directory);
NSDictionary *RunToolWithin(NSString *path, NSArray<NSString *> *arguments, NSString *directory,
                            NSDictionary<NSString *, NSString *> *environment, NSTimeInterval seconds);
pid_t SpawnDetached(NSString *path, NSArray<NSString *> *arguments, NSDictionary<NSString *, NSString *> *environment,
                    NSString *log, void (^ended)(void));
NSDictionary *RunBriefly(NSString *path, NSArray<NSString *> *arguments, NSDictionary<NSString *, NSString *> *environment,
                         NSTimeInterval seconds, NSUInteger cap, BOOL errors);
NSDictionary *RunConversation(NSString *path, NSArray<NSString *> *arguments,
                              NSDictionary<NSString *, NSString *> *environment, NSString *folder, NSData *send,
                              BOOL (^line)(NSData *line), NSTimeInterval seconds, void (^told)(pid_t pid));
NSDictionary *RunConversationOn(NSString *path, NSArray<NSString *> *arguments,
                                NSDictionary<NSString *, NSString *> *environment, NSString *folder, NSData *send,
                                BOOL (^line)(NSData *line), NSTimeInterval seconds, void (^told)(pid_t pid),
                                NSData *(^next)(void));
NSDictionary *RunFeeding(NSString *path, NSArray<NSString *> *arguments, NSDictionary<NSString *, NSString *> *environment,
                         NSData *(^more)(void), void (^line)(NSData *line), NSTimeInterval seconds,
                         BOOL background, BOOL keepsGrants);
pid_t ProcessResponsibleFor(pid_t pid);
// Whether a program started without Whozmove Helper can make macOS ask to control another app (sandbox-exec wouldn't
// run, so it isn't kept from Apple Events): the helper's line under the header says so.
BOOL StartedProgramsMayAskForApps(void);
// The helper's copy started with `report` on its descriptor 3, and waited for: --print-started-as's alone.
int HelperEndsWith(int report, NSArray<NSString *> *arguments);
NSString *LoginShell(void);
NSString *LoginPath(void);
NSString *DeveloperToolsGit(void);
// What a run of xcode-select -p comes to: it couldn't be asked, it says there are no developer tools, or it names a
// git (given back in `git`). `run` is RunBriefly's result.
typedef NS_ENUM(NSInteger, ToolsAnswer) { ToolsAnswerNotAsked, ToolsAnswerNone, ToolsAnswerFound, ToolsAnswerTooOld };
ToolsAnswer DeveloperToolsAnswerFrom(NSDictionary *run, NSString **git);
// How long DeveloperToolsGit waits before asking again, given how many asks in a row couldn't ask xcode-select.
NSTimeInterval DeveloperToolsAskAgainAfter(NSInteger failures);
// Whether DeveloperToolsGit asks again now, last asked at `askedAt` (0: never), and the count after an answer.
BOOL DeveloperToolsAskDue(NSTimeInterval askedAt, NSTimeInterval now, NSInteger failures);
NSInteger DeveloperToolsFailuresAfter(NSInteger failures, ToolsAnswer answer);
BOOL DeveloperToolsReady(void);
// How the developer tools stand: found, none as xcode-select said, or not known yet while it couldn't be asked
// (ToolsAnswerNotAsked); DeveloperToolsLookNow asks again now, off the main thread. Ones whose git is too old for
// GitReads (GitVersionReads) are too old (ToolsAnswerTooOld): there, but Whozmove runs no git of its own from them.
ToolsAnswer DeveloperToolsState(void);
ToolsAnswer DeveloperToolsLookNow(void);
NSDictionary *RunInCheckout(NSString *command, NSString *folder, NSTimeInterval seconds, BOOL errors,
                            NSArray<NSString *> *marks);
