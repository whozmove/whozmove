// ITerm2: finding a session's iTerm2 tab, bringing it forward and typing into it, and running a command in a new tab,
// through AppleScript, and which tab it shows, through its Apple events. iTerm2 says which terminal device each of its
// sessions has, so a session is found by its own.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "ITerm2.h"
#import "ITerm2Facts.h"
#import "ITerm2API.h"
#import "ITerm2Settings.h"
#import <AppKit/AppKit.h>
#include <sys/param.h>
#import "Core.h"
#import "Page.h"
#import "Row.h"
#import "Links.h"
#import "Log.h"
#import "AppleEvents.h"
#import "AppleScript.h"
#import "Processes.h"
#import "Text.h"
#import "Accessibility.h"

// How long an iTerm2 started for a new tab is waited for while it starts.
static const NSTimeInterval kStartingFor = 20;

// iTerm2's process while it's running, else 0.
static pid_t ITerm2Process(void) {
    return [NSRunningApplication runningApplicationsWithBundleIdentifier:kITerm2AppId].firstObject.processIdentifier;
}

// The running iTerm2s' processes, by pid.
static NSSet<NSNumber *> *ITerm2Processes(void) {
    return [NSSet setWithArray:[[NSRunningApplication runningApplicationsWithBundleIdentifier:kITerm2AppId]
                                   valueForKey:@"processIdentifier"]];
}

// Whether a process's parent is where iTerm2 starts a session: iTerm2's server, or iTerm2 itself when it keeps none.
// `apps` are the running iTerm2s' processes.
static BOOL StartsSessions(pid_t parent, NSSet<NSNumber *> *apps) {
    return [apps containsObject:@(parent)] || [ProcessPath(parent).lastPathComponent hasPrefix:kITerm2ServerPrefix];
}

// The first process of the iTerm2 session a process runs in, the one iTerm2 started for the session. 0 when the process
// isn't in an iTerm2 session.
static pid_t SessionStart(pid_t pid, NSSet<NSNumber *> *apps) {
    return FirstProcessUnder(pid, ^BOOL(pid_t parent) { return StartsSessions(parent, apps); });
}

// SessionStart, and that first process's terminal device (*device), kept for each process (KeptFirstProcessUnder): the
// tab iTerm2 shows is looked at each second while you use it, for every row in iTerm2. *walked says whether it walked,
// for the tests.
static pid_t KeptSessionStart(pid_t pid, NSSet<NSNumber *> *apps, dev_t *device, BOOL *walked) {
    return KeptFirstProcessUnder(kITerm2AppId, pid, ^BOOL(pid_t parent) { return StartsSessions(parent, apps); },
                                 device, walked);
}

// The terminal device of the iTerm2 session a process runs in: the one iTerm2 gave the session, which its first
// process holds, so a `claude` on a terminal of its own inside the session (under `script`, say) is found by the
// session's. NODEV while the process isn't in its own terminal's foreground, as a `claude` suspended in its shell has
// no tab, which is asked each time, as Ctrl+Z and `fg` change it; and when it isn't in an iTerm2 session.
static dev_t SessionTerminal(pid_t pid, NSSet<NSNumber *> *apps) {
    if (ProcessTerminal(pid, YES) == NODEV) return NODEV;
    dev_t device;
    return KeptSessionStart(pid, apps, &device, NULL) > 0 ? device : NODEV;
}

// A terminal device's path, if it's one a script may name: /dev/ttys and digits, as every iTerm2 session's is.
static NSString *Nameable(NSString *tty) {
    NSString *number = [tty hasPrefix:@"/dev/ttys"] ? [tty substringFromIndex:9] : nil;
    NSCharacterSet *notDigit = [NSCharacterSet characterSetWithCharactersInString:@"0123456789"].invertedSet;
    return number.length && [number rangeOfCharacterFromSet:notDigit].location == NSNotFound ? tty : nil;
}

// Whether text is a session's id as iTerm2 gives it, which a script may name: hex digits and dashes.
static BOOL IsSessionId(NSString *text) {
    NSCharacterSet *other = [NSCharacterSet characterSetWithCharactersInString:@"0123456789ABCDEFabcdef-"].invertedSet;
    return text.length && [text rangeOfCharacterFromSet:other].location == NSNotFound;
}

// What the panel says when keys can't go into a session's tab: others share its window, where iTerm2's Broadcast Input
// could copy them, and there's no Python API to type past it, or Whozmove hasn't connected to it yet; it's gone; or
// iTerm2 didn't take them.
static NSString *const kSharedWindow = @"It shares its iTerm2 window, and iTerm2's Python API is off";
static NSString *const kConnecting = @"It shares its iTerm2 window, and Whozmove is still connecting to iTerm2's "
                                     @"Python API";
static NSString *const kTabGone = @"Couldn't find this session's iTerm2 tab";
static NSString *const kNotTaken = @"iTerm2 didn't take the keys";
// The button past the first of those: the Python API turned on, in iTerm2's Settings (turnAPI:).
static NSString *const kTurnOnAPI = @"Turn On iTerm2's Python API…";

// Why no session is found or brought forward while macOS says Whozmove may not control iTerm2, and where to allow it.
static NSString *const kNotAllowed =
    @"Whozmove isn't allowed to control iTerm2: allow it in System Settings, Privacy & Security, Automation";
static NSString *const kAutomationSettings = @"x-apple.systempreferences:com.apple.preference.security?"
                                              "Privacy_Automation";

// The note on a session's row after a press made before Whozmove may control iTerm2, by macOS's answer to whether it
// may (asked for that press), or nil, and its button: none while you're asked, as macOS's own question is on the
// screen, nor once you've allowed it, as the session comes forward then; refused, where to allow it, with Open
// Automation Settings, the pane where you do (the page's way for it is this module's, page/iterm2.js); and with no
// answer (iTerm2 quitting meanwhile), to try again. Its session is there whatever the answer, so the press stays
// iTerm2's and nothing else is opened for it (a new tab, for a session in the background).
static NSString *PressNote(OSStatus answer) {
    if (answer == noErr || answer == errAEEventWouldRequireUserConsent) return nil;
    return answer == errAEEventNotPermitted ? kNotAllowed : @"iTerm2 didn't answer: try again";
}

static NSString *PressWay(OSStatus answer) {
    return answer == errAEEventNotPermitted ? @"Open Automation Settings" : nil;
}

// What finds the session on a terminal device (Nameable), and says its id and whether it's alone in its window, as
// "<id> alone" or "<id> shared", or nothing when no session is on it. The session found is held by what iTerm2 answers
// for it, its own id (as the window is held by its own), and its device asked again there, so a window or a tab moved
// meanwhile can't give another session's.
static NSString *FindScript(NSString *tty) {
    return [NSString stringWithFormat:@"set found to tty of sessions of tabs of windows\n"
                                      @"repeat with i from 1 to count of found\n"
                                      @"  repeat with j from 1 to count of item i of found\n"
                                      @"    repeat with k from 1 to count of item j of item i of found\n"
                                      @"      if item k of item j of item i of found is \"%@\" then\n"
                                      @"        set w to window i\n"
                                      @"        set s to session k of tab j of w\n"
                                      @"        if tty of s is not \"%@\" then return \"\"\n"
                                      @"        set alone to (count of tabs of w) is 1\n"
                                      @"        if alone then set alone to (count of sessions of tab 1 of w) is 1\n"
                                      @"        if alone then return (id of s) & \" alone\"\n"
                                      @"        return (id of s) & \" shared\"\n"
                                      @"      end if\n"
                                      @"    end repeat\n"
                                      @"  end repeat\n"
                                      @"end repeat", tty, tty];
}

// The session's id in what FindScript returned, and *alone whether it's alone in its window; nil when it found none.
static NSString *FoundTab(NSString *answer, BOOL *alone) {
    NSArray<NSString *> *parts = [answer componentsSeparatedByString:@" "];
    BOOL said = parts.count == 2 && ([parts[1] isEqualToString:@"alone"] || [parts[1] isEqualToString:@"shared"]);
    *alone = said && [parts[1] isEqualToString:@"alone"];
    return said && IsSessionId(parts[0]) ? parts[0] : nil;
}

// The characters a key sends (ITerm2Facts.h).
static NSString *KeyCharacters(TerminalKey key) {
    switch (key) {
        case TerminalKeyReturn: return [NSString stringWithFormat:@"%C", (unichar)kITerm2Return];
        case TerminalKeyBackspace: return [NSString stringWithFormat:@"%C", (unichar)kITerm2Backspace];
        case TerminalKeyShiftTab:
            return [NSString stringWithFormat:@"%C%@", (unichar)kITerm2Escape, kITerm2ShiftTabAfterEscape];
        case TerminalKeyControlS: return [NSString stringWithFormat:@"%C", (unichar)kITerm2ControlS];
    }
    return nil;
}

// The control characters: C0, Delete and C1.
static NSCharacterSet *ControlCharacters(void) {
    static NSCharacterSet *controls;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSMutableCharacterSet *set = [NSMutableCharacterSet characterSetWithRange:NSMakeRange(0, 0x20)];
        [set addCharactersInRange:NSMakeRange(0x7f, 0x21)];
        controls = set;
    });
    return controls;
}

// Text as it's typed, for a /compact's focus, which is free text: each control character (a tab, an Escape) a space,
// since what's typed goes in as keys, where one would be pressed: an Escape and "[Z" make a Shift+Tab, which would
// change the mode.
static NSString *TypedText(NSString *text) {
    return [[text componentsSeparatedByCharactersInSet:ControlCharacters()] componentsJoinedByString:@" "];
}

// Keys as AppleScript makes them: each run of other characters as text, its quotes and backslashes escaped, and each
// control character by its number, joined.
static NSString *AppleScriptKeys(NSString *keys) {
    NSMutableArray<NSString *> *parts = [NSMutableArray array];
    NSMutableString *run = [NSMutableString string];
    void (^endRun)(void) = ^{
        if (!run.length) return;
        [parts addObject:[NSString stringWithFormat:@"\"%@\"", AppleScriptText(run)]];
        [run setString:@""];
    };
    for (NSUInteger i = 0; i < keys.length; i++) {
        unichar c = [keys characterAtIndex:i];
        if (![ControlCharacters() characterIsMember:c]) {
            [run appendFormat:@"%C", c];
            continue;
        }
        endRun();
        [parts addObject:[NSString stringWithFormat:@"character id %d", c]];
    }
    endRun();
    if (parts.count < 2) return parts.firstObject ?: @"\"\"";
    NSMutableArray<NSString *> *joined = [NSMutableArray array];
    for (NSString *part in parts)
        [joined addObject:[part hasPrefix:@"character"] ? [NSString stringWithFormat:@"(%@)", part] : part];
    return [joined componentsJoinedByString:@" & "];
}

// What puts `toType`, `times` times, 0.05s apart, into the session with that id, only while it's alone in its window:
// "typed", "shared" while others share its window, or nothing when it's gone. Its window is held by its own id once
// found, and asked again there, so the window rule is what iTerm2 says right before the keys go in. They go in as
// typed, never with a newline of iTerm2's.
static NSString *TypeScript(NSString *sessionId, NSInteger times) {
    NSString *write = times == 1 ? @"        tell s to write text toType newline no\n"
                    : [NSString stringWithFormat:@"        repeat %ld times\n"
                                                 @"          tell s to write text toType newline no\n"
                                                 @"          delay 0.05\n"
                                                 @"        end repeat\n", (long)times];
    return [NSString stringWithFormat:@"set found to id of sessions of tabs of windows\n"
                                      @"repeat with i from 1 to count of found\n"
                                      @"  repeat with j from 1 to count of item i of found\n"
                                      @"    repeat with k from 1 to count of item j of item i of found\n"
                                      @"      if item k of item j of item i of found is \"%@\" then\n"
                                      @"        set w to window i\n"
                                      @"        if (count of tabs of w) is not 1 then return \"shared\"\n"
                                      @"        set t to tab 1 of w\n"
                                      @"        if (count of sessions of t) is not 1 then return \"shared\"\n"
                                      @"        set s to session 1 of t\n"
                                      @"        if id of s is not \"%@\" then return \"\"\n"
                                      @"%@"
                                      @"        return \"typed\"\n"
                                      @"      end if\n"
                                      @"    end repeat\n"
                                      @"  end repeat\n"
                                      @"end repeat", sessionId, sessionId, write];
}

// The folder a new tab's file of commands waits in until the tab runs it: your temporary folder's, which only you can
// read, as its path, unlike Whozmove's own folder's, is one iTerm2 takes as it is (ITerm2Facts.h).
static NSString *TabFilesFolder(void) {
    return [NSTemporaryDirectory() stringByAppendingPathComponent:@"whozmove-iterm2"];
}

// Whether text is one word iTerm2 takes as it is, in a command it's given (ITerm2Facts.h).
static BOOL Plain(NSString *text) {
    NSCharacterSet *other = [NSCharacterSet characterSetWithCharactersInString:kITerm2PlainCharacters].invertedSet;
    return text.length && [text rangeOfCharacterFromSet:other].location == NSNotFound;
}

// Whether `shell` is bash, which takes a tab's file of commands as its startup file (TabProgram).
static BOOL IsBash(NSString *shell) {
    return [shell.lastPathComponent isEqualToString:@"bash"];
}

// What a new tab runs, as a file of commands at `path` for `shell`: it takes the file away, runs the command in the
// folder, and leaves your shell in the tab once the command ends. bash reads it as its startup file, after your login
// files, and is your shell afterwards, so Ctrl+Z pauses the command and `fg` brings it back, as in any tab. zsh can't
// stay on as your shell after a file, so it gives its place to a new zsh once the command ends; but only the zsh that
// started the command could bring it back from a pause, so it brings it back at once, and Ctrl+Z there does no more
// than make it draw itself again.
static NSString *TabCommands(NSString *path, NSString *folder, NSString *command, NSString *shell) {
    NSString *run = [NSString stringWithFormat:@"rm -f -- %@\ncd -- %@ && %@\n", ShellWord(path), ShellWord(folder),
                                               command];
    if (IsBash(shell))
        return [@"[ -r /etc/profile ] && . /etc/profile\n"
                @"for f in ~/.bash_profile ~/.bash_login ~/.profile; do [ -r \"$f\" ] && { . \"$f\"; break; }; done\n"
                @"unset f\n" stringByAppendingString:run];
    return [run stringByAppendingFormat:@"while jobs %%%% >/dev/null 2>&1; do fg %%%% >/dev/null 2>&1 || break; done\n"
                                        @"exec %@ -l\n", ShellWord(shell)];
}

// The tab's own program, as the words iTerm2 is given: bash with the file as its startup file, else the shell started
// as your terminal starts it, reading the file. Nil when the shell's path or the file's isn't plain (ITerm2Facts.h).
static NSString *TabProgram(NSString *path, NSString *shell) {
    if (!Plain(path) || !Plain(shell)) return nil;
    return [NSString stringWithFormat:IsBash(shell) ? @"%@ --rcfile %@ -i" : @"%@ -l -i %@", shell, path];
}

// Writes a new tab's file of commands, which only you can read. NO if it couldn't.
static BOOL KeepTabCommands(NSString *commands, NSString *path) {
    [NSFileManager.defaultManager createDirectoryAtPath:path.stringByDeletingLastPathComponent
                            withIntermediateDirectories:YES attributes:@{NSFilePosixPermissions: @0700} error:nil];
    NSData *contents = [commands dataUsingEncoding:NSUTF8StringEncoding];
    return [NSFileManager.defaultManager createFileAtPath:path contents:contents
                                               attributes:@{NSFilePosixPermissions: @0600}];
}

// What opens a new tab whose own program is `program` (TabProgram): in iTerm2's frontmost window that isn't a hotkey
// window (which may be hidden), else in a window of its own, with iTerm2 brought forward (`forward`; a new window comes
// forward anyway). Nothing is typed into the tab, where Broadcast Input could copy it into the window's other sessions,
// and the command iTerm2 is given is plain words, so nothing in it is iTerm2's to change. The window is held by what
// iTerm2 answers for it (its id), not by its place, as a new tab reorders them.
static NSString *NewTabScript(NSString *program, BOOL forward) {
    return [NSString stringWithFormat:@"set tabCommand to \"%@\"\n"
                                      @"set w to missing value\n"
                                      @"if (count of windows) > 0 then\n"
                                      @"  set hotkeys to is hotkey window of windows\n"
                                      @"  repeat with i from 1 to count of hotkeys\n"
                                      @"    if not (item i of hotkeys) then\n"
                                      @"      set w to window i\n"
                                      @"      exit repeat\n"
                                      @"    end if\n"
                                      @"  end repeat\n"
                                      @"end if\n"
                                      @"if w is missing value then\n"
                                      @"  create window with default profile command tabCommand\n"
                                      @"else\n"
                                      @"%@"
                                      @"  tell w to create tab with default profile command tabCommand\n"
                                      @"%@"
                                      @"end if%@", program,
                                      forward ? @"  if miniaturized of w then set miniaturized of w to false\n" : @"",
                                      forward ? @"  select w\n" : @"", forward ? @"\nactivate" : @""];
}

// AppleScript that runs `body` in iTerm2 only while iTerm2 is running, as `tell` would start it, after `given` (values
// set before, outside iTerm2's words). Each question iTerm2 hasn't answered in 2s gives up, rather than holding the
// panel for AppleScript's own 2 minutes. So macOS's question whether Whozmove may control iTerm2, which a script's
// first question would bring up, is asked before (ask:then:), with no limit on your answer.
static NSString *ITerm2Script(NSString *given, NSString *body) {
    return [NSString stringWithFormat:@"%@with timeout of 2 seconds\n"
                                      @"  if application id \"%@\" is running then\n"
                                      @"    tell application id \"%@\"\n"
                                      @"%@\n"
                                      @"    end tell\n"
                                      @"  end if\n"
                                      @"end timeout\n"
                                      @"return \"\"", given ?: @"", kITerm2AppId, kITerm2AppId, body];
}

// Runs AppleScript in iTerm2 (ITerm2Script), and returns what it returns, only while iTerm2 is running, which is
// checked before the script too.
static NSString *RunInITerm2(NSString *given, NSString *body) {
    if (ITerm2Process() <= 0) return nil;
    return RunAppleScript(ITerm2Script(given, body));
}

// What asks iTerm2 for a one-time cookie and key for its Python API, for a connection under Whozmove's name: "<cookie>
// <key>". It errs while the API is off.
static NSString *CookieScript(void) {
    return [NSString stringWithFormat:@"return (request cookie and key for app named \"%@\")", ITerm2APIClientName];
}

@interface ITerm2 ()
// Asking which tab iTerm2 shows (whichShows:done:), and whether Whozmove may control it, on a queue of its own.
@property (strong) dispatch_queue_t queue;
@property (assign) BOOL asking;  // an answer is on its way; on the main thread only
// Whether macOS lets Whozmove control iTerm2, as far as it's known (iTerm2 answered, or macOS said so); whether it's
// asking you now, for a press (askToControl:for:then:); and what the press opens once you've allowed it, unless you've
// gone to another app meanwhile. On the main thread only.
@property (assign) BOOL allowed, askingToControl;
@property (copy) void (^onceAllowed)(void);
// The session pressed while macOS asks, whose row says if you refuse; and the core, for the page that says it.
@property (copy) NSString *pressedFor;
@property (weak) Core *core;
// Why keys can't go into each tab now, by its session's id, as the panel says it: the window rule as tabFor: last found
// it, or a refusal as keys went in, which sticks until the tab is looked for again; and why tabFor: last found no tab,
// when it knows. On the main thread only.
@property (strong) NSMutableDictionary<NSString *, NSString *> *refusals;
@property (copy) NSString *missedWhy;
// iTerm2's Python API, through which keys go into one session only while a connection is open (connectAPI); and
// turning it on or off in iTerm2's own Settings, on a queue of its own, as iTerm2 holds a press there as it asks you.
@property (strong) ITerm2API *api;
@property (strong) dispatch_queue_t settingsQueue;
@end

@implementation ITerm2

+ (NSString *)moduleName {
    return @"iterm2";
}

- (NSDictionary<NSString *, void (^)(NSDictionary *)> *)messages {
    return @{
        // Open Automation Settings, on a row's note once you've refused Whozmove leave to control iTerm2: the pane
        // where you allow it, by your press.
        @"iterm2AutomationSettings": ^(NSDictionary *msg) { OpenLink(kAutomationSettings); },
    };
}

- (instancetype)initWithCore:(Core *)core {
    if (!(self = [super init])) return nil;
    self.core = core;
    self.queue = dispatch_queue_create("whozmove.iterm2", DISPATCH_QUEUE_SERIAL);
    self.refusals = [NSMutableDictionary dictionary];
    self.api = [ITerm2API new];
    self.settingsQueue = dispatch_queue_create("whozmove.iterm2-settings", DISPATCH_QUEUE_SERIAL);
    return self;
}

// Bytes as hex, two digits a byte, a space between; and back, nil for text that isn't.
static NSString *Hex(NSData *data) {
    NSMutableArray<NSString *> *bytes = [NSMutableArray array];
    const uint8_t *at = data.bytes;
    for (NSUInteger i = 0; i < data.length; i++) [bytes addObject:[NSString stringWithFormat:@"%02x", at[i]]];
    return [bytes componentsJoinedByString:@" "];
}

static NSData *FromHex(NSString *hex) {
    NSString *digits = [hex stringByReplacingOccurrencesOfString:@" " withString:@""];
    if (digits.length % 2) return nil;
    NSMutableData *data = [NSMutableData data];
    for (NSUInteger i = 0; i < digits.length; i += 2) {
        unsigned value;
        NSScanner *scanner = [NSScanner scannerWithString:[digits substringWithRange:NSMakeRange(i, 2)]];
        if (![scanner scanHexInt:&value] || !scanner.atEnd) return nil;
        uint8_t byte = (uint8_t)value;
        [data appendBytes:&byte length:1];
    }
    return data;
}

// `Whozmove --print-iterm2-tab <shell> <file> <folder> <command>`: what a new tab running the command in the folder,
// through that shell, would have in its file of commands at that path, and what iTerm2 would be told to open it, or
// that it wouldn't be, then quit. `Whozmove --print-iterm2-typing <tty> <session id> <text> <answer>…`: what iTerm2
// would be told to find the session on that terminal device, how each answer to it would be read, and what it would be
// told to type the text into the session with that id and to press each key. `Whozmove --print-iterm2-api <session
// id> <text> <answer in hex>…`: what iTerm2 would be asked for a cookie, the request that opens a connection to its
// Python API, what would be sent for the text and for two keys, and how each answer would be read. `Whozmove
// --print-iterm2-walk <app pid> <first pid> <pid> <file>`: how a process's session is found, with the app pid taken for
// iTerm2's and the first pid for its session's first process: walked, then kept, then the file made (so the first
// process can end), then, once it has ended (waited for, 10 seconds at most), walked again and found in none, which is
// kept. Nothing is sent to iTerm2, and nothing is written but that file.
+ (NSDictionary<NSString *, PrintMode> *)printModes {
    return @{@"--print-iterm2-walk": ^(Core *core, NSArray<NSString *> *a) {
        if (a.count != 4) {
            fprintf(stderr, "usage: Whozmove --print-iterm2-walk <app pid> <first pid> <pid> <file>\n");
            return 2;
        }
        NSSet<NSNumber *> *apps = [NSSet setWithObject:@(a[0].intValue)];
        pid_t first = a[1].intValue, pid = a[2].intValue;
        void (^look)(const char *) = ^(const char *when) {
            dev_t device;
            BOOL walked;
            pid_t start = KeptSessionStart(pid, apps, &device, &walked);
            printf("-- %s: %s, %s\n", when, walked ? "walked up its parents" : "kept",
                   start != first ? (start ? "in another's session" : "in no session")
                   : device == ProcessTerminal(first, NO) ? "in the session of its first process, on its terminal"
                                                          : "in the session of its first process, on another terminal");
        };
        look("looked for");
        look("looked for again");
        [NSData.data writeToFile:a[3] atomically:NO];
        long long firstStarted = ProcessStartedAt(first);
        for (int i = 0; i < 100 && ProcessStillRunning(first, firstStarted); i++) [NSThread sleepForTimeInterval:0.1];
        look("once its first process has ended");
        look("looked for again");
        return 0;
    }, @"--print-iterm2-tab": ^(Core *core, NSArray<NSString *> *a) {
        if (a.count != 4) {
            fprintf(stderr, "usage: Whozmove --print-iterm2-tab <shell> <file> <folder> <command>\n");
            return 2;
        }
        NSString *program = TabProgram(a[1], a[0]);
        if (!program) printf("(not given to iTerm2: the shell's path or the file's isn't plain)\n");
        else printf("-- its file of commands\n%s-- what iTerm2 is told\n%s\n",
                    TabCommands(a[1], a[2], a[3], a[0]).UTF8String, NewTabScript(program, YES).UTF8String);
        return 0;
    }, @"--print-iterm2-typing": ^(Core *core, NSArray<NSString *> *a) {
        if (a.count < 3) {
            fprintf(stderr, "usage: Whozmove --print-iterm2-typing <tty> <session id> <text> <answer>…\n");
            return 2;
        }
        NSString *tty = Nameable(a[0]);
        if (!tty) printf("-- finding the session on %s: not asked, as a script can't name it\n", a[0].UTF8String);
        else printf("-- finding the session on %s\n%s\n", tty.UTF8String,
                    ITerm2Script(nil, FindScript(tty)).UTF8String);
        for (NSString *answer in [a subarrayWithRange:NSMakeRange(3, a.count - 3)]) {
            BOOL alone;
            NSString *tab = FoundTab(answer, &alone);
            printf("-- read from \"%s\": %s\n", answer.UTF8String,
                   tab ? [NSString stringWithFormat:@"session %@, %@", tab, alone ? @"alone in its window"
                                                                                  : @"sharing its window"].UTF8String
                       : "none");
        }
        if (!IsSessionId(a[1])) {
            printf("-- typing into %s: never, as a script can't name it\n", a[1].UTF8String);
            return 0;
        }
        NSString *text = [NSString stringWithFormat:@"set toType to %@\n", AppleScriptKeys(TypedText(a[2]))];
        printf("-- typing the text\n%s\n", ITerm2Script(text, TypeScript(a[1], 1)).UTF8String);
        NSArray *keys = @[@[@"Return", @(TerminalKeyReturn), @1], @[@"Backspace", @(TerminalKeyBackspace), @1],
                          @[@"Ctrl+S", @(TerminalKeyControlS), @1],
                          @[@"Shift+Tab, 3 times", @(TerminalKeyShiftTab), @3]];
        for (NSArray *key in keys) {
            NSString *given = [NSString stringWithFormat:@"set toType to %@\n",
                                                         AppleScriptKeys(KeyCharacters([key[1] integerValue]))];
            printf("-- pressing %s\n%s\n", [key[0] UTF8String],
                   ITerm2Script(given, TypeScript(a[1], [key[2] integerValue])).UTF8String);
        }
        printf("-- a press made before Whozmove may control iTerm2: the note on its row, by macOS's answer, and its "
               "button (the press is iTerm2's whatever it is, so nothing else is opened for it)\n");
        struct { const char *what; OSStatus answer; } answers[] = {
            {"still asking you", errAEEventWouldRequireUserConsent}, {"allowed", noErr},
            {"refused", errAEEventNotPermitted}, {"iTerm2 quit meanwhile", procNotFound}};
        for (size_t i = 0; i < sizeof answers / sizeof *answers; i++) {
            NSString *note = PressNote(answers[i].answer), *way = PressWay(answers[i].answer);
            printf("%s: %s%s\n", answers[i].what, note ? note.UTF8String : "none",
                   way ? [NSString stringWithFormat:@" [%@]", way].UTF8String : "");
        }
        return 0;
    }, @"--print-iterm2-api": ^(Core *core, NSArray<NSString *> *a) {
        if (a.count < 2) {
            fprintf(stderr, "usage: Whozmove --print-iterm2-api <session id> <text> <answer in hex>…\n");
            return 2;
        }
        printf("-- asking iTerm2 for a cookie\n%s\n", ITerm2Script(nil, CookieScript()).UTF8String);
        printf("-- the request that opens a connection, with a sample cookie, key and Sec-WebSocket-Key\n%s",
               ITerm2APIHandshake(@"0f1e2d3c4b5a69788796a5b4c3d2e1f0", @"5A1E9C2D-7B44-4E0A-9F3B-2C8D6E1A4B70",
                                  @"AAAAAAAAAAAAAAAAAAAAAA==").UTF8String);
        if (!IsSessionId(a[0])) {
            printf("-- sending to %s: never, as it isn't a session's id\n", a[0].UTF8String);
            return 0;
        }
        NSArray<NSArray *> *sends = @[@[@"the text", TypedText(a[1])], @[@"Return", KeyCharacters(TerminalKeyReturn)],
                                      @[@"Shift+Tab", KeyCharacters(TerminalKeyShiftTab)]];
        int64_t messageId = 0;
        for (NSArray *send in sends) {
            NSData *message = ITerm2APISendTextMessage(++messageId, a[0], send[1]);
            printf("-- sending %s, as request %lld\nmessage: %s\nframe, masked with 01020304: %s\n",
                   [send[0] UTF8String], (long long)messageId, Hex(message).UTF8String,
                   Hex(ITerm2APIFrame(message, 0x01020304)).UTF8String);
        }
        for (NSString *hex in [a subarrayWithRange:NSMakeRange(2, a.count - 2)]) {
            NSInteger answer = ITerm2APIAnswerIn(FromHex(hex), 1);
            printf("-- read from \"%s\", for request 1: %s\n", hex.UTF8String,
                   answer < 0 ? "not its answer" : answer == ITerm2APITaken ? "taken"
                   : answer == ITerm2APISessionGone ? "no such session" : "refused");
        }
        return 0;
    }};
}

// Whether macOS lets Whozmove control iTerm2 already, found out without asking you, so a press, a menu or a new tab
// needn't wait to know, and iTerm2's Python API connected once it does, and again as iTerm2 starts, its API a moment
// after it. Files of commands left from new tabs that never ran go, once they're a minute old: one for a
// tab still opening as the panel restarts is still wanted. A press waiting for macOS's answer is let go once you go to
// another app, as it isn't what you're after any more.
- (void)launch {
    NSString *files = TabFilesFolder();
    dispatch_async(self.queue, ^{
        NSFileManager *manager = NSFileManager.defaultManager;
        for (NSString *name in [manager contentsOfDirectoryAtPath:files error:nil]) {
            NSString *path = [files stringByAppendingPathComponent:name];
            NSDate *made = [manager attributesOfItemAtPath:path error:nil].fileModificationDate;
            if (made && -made.timeIntervalSinceNow > 60) [manager removeItemAtPath:path error:nil];
        }
    });
    __weak typeof(self) weakSelf = self;
    [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceDidActivateApplicationNotification
                                                                object:nil queue:NSOperationQueue.mainQueue
                                                            usingBlock:^(NSNotification *note) {
        NSRunningApplication *app = note.userInfo[NSWorkspaceApplicationKey];
        if (app.activationPolicy == NSApplicationActivationPolicyRegular
            && ![app.bundleIdentifier isEqualToString:kITerm2AppId])
            weakSelf.onceAllowed = nil;
    }];
    [NSWorkspace.sharedWorkspace.notificationCenter addObserverForName:NSWorkspaceDidLaunchApplicationNotification
                                                                object:nil queue:NSOperationQueue.mainQueue
                                                            usingBlock:^(NSNotification *note) {
        if (![[note.userInfo[NSWorkspaceApplicationKey] bundleIdentifier] isEqualToString:kITerm2AppId]) return;
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
            [weakSelf connectAPI];
        });
    }];
    pid_t pid = ITerm2Process();
    if (pid <= 0) return;
    dispatch_async(self.queue, ^{
        OSStatus status = AutomationPermission(pid, NO);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (status != noErr) return;
            self.allowed = YES;
            [self connectAPI];
        });
    });
}

// Connects to iTerm2's Python API, while macOS lets Whozmove control iTerm2 (the cookie is asked of its scripting) and
// iTerm2 runs: as the panel starts and as iTerm2 does, and as the panel asks iTerm2 which tab it shows or finds a
// session's tab, a few seconds apart at most, so a connection is open by the time a menu wants one once the API is on.
- (void)connectAPI {
    if (!self.allowed || ITerm2Process() <= 0) return;
    [self.api connectWithCookie:^NSString *{ return RunInITerm2(nil, CookieScript()); }];
}

- (NSString *)appId {
    return kITerm2AppId;
}

- (NSString *)name {
    return kITerm2Name;
}

// A process runs in iTerm2 when iTerm2 or its server is up its tree. The core asks only when no ordinary app is: the
// server has outlived iTerm2 (after a crash, say), or iTerm2 is kept out of the Dock, which no ordinary app is.
- (BOOL)runsProcess:(pid_t)pid {
    return SessionStart(pid, ITerm2Processes()) > 0;
}

// Until macOS has let Whozmove control iTerm2, that's asked first, off the main thread, as its question waits for your
// answer: iTerm2 comes forward at once, and the session once you've allowed it. Its session is on its terminal
// whatever you answer, so the press is iTerm2's (YES), and nothing else is opened for it (a new tab, for a session in
// the background, which a second press while you're asked would open again each time); refused, its row says where to
// allow it. iTerm2 is in front before the question is, so the app macOS goes back to once you've answered is iTerm2,
// not the one you pressed from, which would let the press go as if you'd gone there.
- (BOOL)open:(Row *)row {
    pid_t pid = ITerm2Process();
    NSString *tty = pid > 0 ? Nameable(TerminalPath(SessionTerminal(row.pid, ITerm2Processes()))) : nil;
    if (!tty) {
        PanelLog(@"open terminal session pid %d -> no iTerm2 session on its terminal", row.pid);
        return NO;
    }
    if (self.allowed) return [self show:tty of:row];
    [[NSRunningApplication runningApplicationWithProcessIdentifier:pid]
        activateWithOptions:NSApplicationActivateAllWindows];
    __weak typeof(self) weakSelf = self;
    [self askToControl:pid for:row.sessionId then:^{ [weakSelf show:tty of:row]; }];
    return YES;
}

// Asks macOS whether Whozmove may control iTerm2, asking you if it hasn't yet, for a press on `session`'s row: one
// question at a time, and a press meanwhile only changes what's opened once you've answered (nothing, if you've gone to
// another app). Once you've refused, macOS answers at once, without asking, and the row says so again.
- (void)askToControl:(pid_t)pid for:(NSString *)session then:(void (^)(void))then {
    // A menu asks with nothing to do after, and leaves what a press asked for, and whose row it was.
    if (then) self.onceAllowed = then;
    if (session) self.pressedFor = session;
    if (self.askingToControl) return;
    self.askingToControl = YES;
    [self ask:pid then:^(BOOL allowed, OSStatus answer) {
        void (^next)(void) = self.onceAllowed;
        NSString *pressed = self.pressedFor, *note = PressNote(answer), *way = PressWay(answer);
        self.onceAllowed = nil;
        self.pressedFor = nil;
        self.askingToControl = NO;
        if (allowed && next) next();
        if (note && pressed.length && way) [self.core.page stepNote:pressed text:note way:way go:@"iterm2Automation"];
        else if (note && pressed.length) [self.core.page stepNote:pressed text:note];
    }];
}

// Asks macOS whether Whozmove may control iTerm2, asking you if it hasn't yet, off the main thread, as its question
// waits for your answer as long as you take. `then` gets whether it may, on the main thread: NO too once that iTerm2
// has gone; and macOS's answer.
- (void)ask:(pid_t)pid then:(void (^)(BOOL allowed, OSStatus answer))then {
    dispatch_async(self.queue, ^{
        OSStatus status = AutomationPermission(pid, YES);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (status == noErr) self.allowed = YES;
            else PanelLog(@"iTerm2: Whozmove isn't allowed to control it (%d)", (int)status);
            then(status == noErr && ITerm2Process() == pid, status);
        });
    });
}

// One question lists every session's tty, window by window and tab by tab, and the session's own is found in that list
// inside the script. Its tab and its split are selected before its window, so the window shows them as it comes
// forward; a hotkey window is shown as its hotkey shows it, as selecting a hidden one would leave it unseen. Each is
// held by what iTerm2 answers (a window by its id, a session by its own), not by its place, as selecting a window
// reorders them. It went through only if the script got to its end. A script that failed may have lost Whozmove's leave
// to control iTerm2, so the next press asks macOS again.
- (BOOL)show:(NSString *)tty of:(Row *)row {
    NSString *script = [NSString stringWithFormat:@"set found to tty of sessions of tabs of windows\n"
                                                  @"repeat with i from 1 to count of found\n"
                                                  @"  repeat with j from 1 to count of item i of found\n"
                                                  @"    repeat with k from 1 to count of item j of item i of found\n"
                                                  @"      if item k of item j of item i of found is \"%@\" then\n"
                                                  @"        set w to window i\n"
                                                  @"        set t to tab j of w\n"
                                                  @"        set s to session k of t\n"
                                                  @"        if miniaturized of w then set miniaturized of w to false\n"
                                                  @"        select t\n"
                                                  @"        select s\n"
                                                  @"        if is hotkey window of w then\n"
                                                  @"          reveal hotkey window w\n"
                                                  @"        else\n"
                                                  @"          select w\n"
                                                  @"        end if\n"
                                                  @"        activate\n"
                                                  @"        return \"focused\"\n"
                                                  @"      end if\n"
                                                  @"    end repeat\n"
                                                  @"  end repeat\n"
                                                  @"end repeat", tty];
    NSString *done = RunInITerm2(nil, script);
    if (!done) self.allowed = NO;
    if (![done isEqualToString:@"focused"]) {
        PanelLog(@"open terminal session pid %d -> no iTerm2 session on %@", row.pid, tty);
        return NO;
    }
    PanelLog(@"open terminal session pid %d -> selected iTerm2 session on %@", row.pid, tty);
    return YES;
}

// A session's tab is held by iTerm2's own id for the session, which stays its own for the session's life, where its
// terminal device can pass to a later one; it's found by the session's terminal device, which iTerm2 says, so it's
// certainly the session's. The answer says whether it's alone in its window too: iTerm2's Broadcast Input, which no
// script can see, can copy what's typed to the other sessions in a window, hidden floating panes among them, and never
// beyond it, so keys go only into a session alone in its window, unless iTerm2's Python API takes them, which puts them
// into the session alone; a connection to it is made meanwhile, for the next time. Until macOS has let Whozmove control
// iTerm2, that's asked first, off the main thread, as its question waits for your answer, and no tab is found
// meanwhile; the menu says so (whyNotTypeIn:).
- (NSString *)tabFor:(Row *)row unique:(BOOL *)unique {
    *unique = YES;
    self.missedWhy = nil;
    pid_t pid = ITerm2Process();
    NSString *tty = pid > 0 ? Nameable(TerminalPath(SessionTerminal(row.pid, ITerm2Processes()))) : nil;
    if (!tty) {
        PanelLog(@"terminal session pid %d -> no iTerm2 session on its terminal", row.pid);
        return nil;
    }
    if (!self.allowed) {
        // Whether you've answered already is asked without asking you, which macOS answers at once. You're asked only
        // when you haven't been yet; any other answer (iTerm2 quitting meanwhile) is only a try that didn't reach it.
        OSStatus status = AutomationPermission(pid, NO);
        if (status == noErr) {
            self.allowed = YES;
        } else {
            self.missedWhy = status == errAEEventNotPermitted
                ? kNotAllowed
                : status == errAEEventWouldRequireUserConsent
                ? @"macOS is asking whether Whozmove may control iTerm2: allow it, then try again"
                : @"iTerm2 didn't answer: try again";
            if (status == errAEEventWouldRequireUserConsent) [self askToControl:pid for:nil then:nil];
            return nil;
        }
    }
    NSString *answer = RunInITerm2(nil, FindScript(tty));
    if (!answer) self.allowed = NO;
    BOOL alone;
    NSString *tab = FoundTab(answer, &alone);
    if (!tab) {
        PanelLog(@"terminal session pid %d -> no iTerm2 session on %@", row.pid, tty);
        return nil;
    }
    // While iTerm2's settings have the API on and the connection isn't made yet, it's made now, and the menu says so
    // rather than that the API is off.
    BOOL api = self.api.open;
    if (!api) [self connectAPI];
    self.refusals[tab] = alone || api ? nil : ITerm2APIOn() ? kConnecting : kSharedWindow;
    return tab;
}

- (NSString *)whyNotTypeIn:(NSString *)tab {
    return tab ? self.refusals[tab] : self.missedWhy;
}

// The way past the window rule is the Python API, turned on.
- (NSString *)wayPastIn:(NSString *)tab {
    return [self.refusals[tab] isEqualToString:kSharedWindow] ? kTurnOnAPI : nil;
}

- (void)takeWayPastIn:(NSString *)tab done:(void (^)(NSString *note, BOOL worked))done {
    [self turnAPI:YES done:done];
}

// Turns iTerm2's Python API on or off in its own Settings (ITerm2SetAPI), with iTerm2 in front, for a press on the
// button past the window rule or on its switch on the panel's back. Pressing there takes the Accessibility permission,
// which macOS is asked to offer while Whozmove hasn't it. `done` gets what the panel says next: that iTerm2 is asking
// (worked), that the API is on already and is being connected to (worked), or what's left for you to do there. Once the
// API is on, it's connected to as iTerm2 is asked which tab it shows, while it's in front.
- (void)turnAPI:(BOOL)on done:(void (^)(NSString *note, BOOL worked))done {
    pid_t pid = ITerm2Process();
    if (pid <= 0) {
        if (done) done(@"iTerm2 isn't running: open it, then try again", NO);
        return;
    }
    RunInITerm2(nil, @"activate");
    if (!MayUseAccessibility()) {
        PanelLog(@"iTerm2's Python API: its Settings need the Accessibility permission to be opened from here");
        if (done) done(@"Allow Whozmove in System Settings, Privacy & Security, Accessibility, then press it again", NO);
        return;
    }
    dispatch_async(self.settingsQueue, ^{
        BOOL already = NO;
        NSString *missed = ITerm2SetAPI(pid, on, &already);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (missed) {
                PanelLog(@"iTerm2's Python API: didn't find %@, so it's left to you there", missed);
                if (done) done(on ? @"Tick Enable Python API in iTerm2's Settings, General, Magic"
                                  : @"Untick Enable Python API in iTerm2's Settings, General, Magic", NO);
                return;
            }
            PanelLog(@"iTerm2's Python API: Enable Python API %@ in its Settings, to turn it %@",
                     already ? @"found so already" : @"pressed", on ? @"on" : @"off");
            if (!on || !done) return;
            if (already) {
                [self connectAPI];
                done(@"iTerm2's Python API is on: Whozmove is connecting to it, try again in a moment", YES);
            } else {
                done(@"iTerm2 is asking whether to turn on its Python API: answer there", YES);
            }
        });
    });
}

- (void)type:(NSString *)text inTab:(NSString *)tab {
    [self put:TypedText(text) times:1 inTab:tab];
}

- (void)press:(TerminalKey)key times:(NSInteger)times inTab:(NSString *)tab {
    [self put:KeyCharacters(key) times:times inTab:tab];
}

// Puts `keys` into a tab `times` times, 0.05s apart, as Ghostty's presses go. While a connection to iTerm2's Python API
// is open, each goes through it, into the session alone, past Broadcast Input; else through its scripting, which checks
// once first that the session is still alone in its window, then puts all of them in, as a part of a Shift+Tab count
// would land in another mode. Either way, nothing goes into a tab that refused keys since it was last looked for, so a
// command that's refused part-way stops there.
- (void)put:(NSString *)keys times:(NSInteger)times inTab:(NSString *)tab {
    if (!tab.length) return;
    if (self.refusals[tab]) {
        PanelLog(@"iTerm2 session %@ -> no keys typed: %@", tab, self.refusals[tab]);
        return;
    }
    if (IsSessionId(tab) && self.api.open) {
        for (NSInteger i = 0; i < times; i++) {
            if (i) [NSThread sleepForTimeInterval:0.05];
            ITerm2APIAnswer answer = [self.api send:keys toSession:tab];
            if (answer == ITerm2APITaken) continue;
            self.refusals[tab] = answer == ITerm2APISessionGone ? kTabGone : kNotTaken;
            PanelLog(@"iTerm2 session %@ -> keys not taken by its Python API: %@", tab, self.refusals[tab]);
            return;
        }
        return;
    }
    NSString *done = IsSessionId(tab)
        ? RunInITerm2([NSString stringWithFormat:@"set toType to %@\n", AppleScriptKeys(keys)], TypeScript(tab, times))
        : nil;
    if ([done isEqualToString:@"typed"]) return;
    if (!done) self.allowed = NO;
    self.refusals[tab] = [done isEqualToString:@"shared"] ? kSharedWindow : done ? kTabGone : kNotTaken;
    PanelLog(@"iTerm2 session %@ -> keys not typed: %@", tab, self.refusals[tab]);
}

// A command in a new tab, with iTerm2 started first if it isn't running. Until macOS has let Whozmove control iTerm2,
// that's asked first, and the tab opens once you've allowed it; each new tab asked for opens. The tab shows what runs
// in it, which names itself (Claude Code does), so `name` isn't needed. A tab that doesn't open takes its file away.
- (void)newTabIn:(NSString *)folder running:(NSString *)command named:(NSString *)name forward:(BOOL)forward
            done:(void (^)(NSString *why))done {
    NSString *shell = LoginShell(), *path = [TabFilesFolder() stringByAppendingPathComponent:
                                              [NSUUID.UUID.UUIDString stringByAppendingPathExtension:@"sh"]];
    void (^finish)(NSString *) = ^(NSString *why) {
        if (why) [NSFileManager.defaultManager removeItemAtPath:path error:nil];
        done(why);
    };
    NSString *program = TabProgram(path, shell);
    if (!program || !KeepTabCommands(TabCommands(path, folder, command, shell), path)) {
        PanelLog(@"new terminal session in %@ -> not in iTerm2: no file of commands for it at a path iTerm2 takes as "
                 @"it is (%@)", folder, path);
        return finish(@"Couldn't give iTerm2 what to run");
    }
    NSString *script = NewTabScript(program, forward);
    __weak typeof(self) weakSelf = self;
    void (^openWhenAllowed)(pid_t) = ^(pid_t pid) {
        if (pid <= 0) return finish(@"iTerm2 didn't start");
        if (weakSelf.allowed) return finish([weakSelf openTab:script in:folder]);
        [weakSelf ask:pid then:^(BOOL allowed, OSStatus answer) {
            ITerm2 *iterm2 = weakSelf;
            if (allowed) return finish([iterm2 openTab:script in:folder]);
            finish(iterm2.allowed ? @"iTerm2 quit before it opened a tab" : kNotAllowed);
        }];
    };
    pid_t pid = ITerm2Process();
    if (pid > 0) return openWhenAllowed(pid);
    NSURL *app = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:kITerm2AppId];
    if (!app) return finish(@"iTerm2 isn't on this Mac");
    NSWorkspaceOpenConfiguration *configuration = [NSWorkspaceOpenConfiguration configuration];
    configuration.activates = forward;
    [NSWorkspace.sharedWorkspace openApplicationAtURL:app configuration:configuration
                                    completionHandler:^(NSRunningApplication *started, NSError *error) {
        dispatch_async(dispatch_get_main_queue(), ^{
            if (!started) {
                PanelLog(@"new terminal session in %@ -> iTerm2 didn't start: %@", folder, error.localizedDescription);
                return openWhenAllowed(0);
            }
            NSDate *until = [NSDate dateWithTimeIntervalSinceNow:kStartingFor];
            [weakSelf once:started hasStarted:openWhenAllowed until:until];
        });
    }];
}

// An iTerm2 just started, once it has finished starting: `then` gets its process, on the main thread, or 0 for one that
// quit, or hasn't by `until`.
- (void)once:(NSRunningApplication *)app hasStarted:(void (^)(pid_t pid))then until:(NSDate *)until {
    if (app.finishedLaunching) return then(app.processIdentifier);
    if (app.terminated || until.timeIntervalSinceNow < 0) {
        PanelLog(@"iTerm2 didn't finish starting");
        return then(0);
    }
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.25 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf once:app hasStarted:then until:until];
    });
}

// Opens a new tab: nil once it has, else why not. It went through only if the script got to its end. One that failed
// may have lost Whozmove's leave to control iTerm2, so the next asks macOS again.
- (NSString *)openTab:(NSString *)script in:(NSString *)folder {
    if (RunInITerm2(nil, script)) {
        PanelLog(@"new terminal session in %@, in iTerm2", folder);
        return nil;
    }
    self.allowed = NO;
    PanelLog(@"new terminal session in %@ -> iTerm2 didn't open a tab for it", folder);
    return @"iTerm2 didn't open a tab for it";
}

// The panel asks this on each read of the rows while iTerm2 is in front, so the answer is waited for on a queue of
// iTerm2's own: the ttys of the sessions in its current window's current tab, and when the tab is split, the one with
// the keyboard. Each session's own terminal is found there too, as the first look at a process walks up its tree, a few
// system calls for each process there (kept afterwards: KeptSessionStart), and devices are compared as numbers. The tab
// marks the session with the keyboard, else the only one of these in it; none of them in it says it's certainly none;
// two of them, neither with the keyboard, can't be told apart. Its Python API is connected meanwhile, if it can be,
// once it's switched on in iTerm2 in front.
- (void)whichShows:(NSArray<Row *> *)rows done:(void (^)(Row *row))done {
    pid_t pid = ITerm2Process();
    if (pid <= 0 || self.asking) return;
    [self connectAPI];
    NSSet<NSNumber *> *apps = ITerm2Processes();
    NSMutableArray<NSNumber *> *pids = [NSMutableArray array];
    for (Row *row in rows) [pids addObject:@(row.pid)];
    self.asking = YES;
    dispatch_async(self.queue, ^{
        // Each row's place among them, by its session's terminal device.
        NSMutableDictionary<NSNumber *, NSNumber *> *sessionOn = [NSMutableDictionary dictionary];
        for (NSUInteger i = 0; i < pids.count; i++) {
            dev_t device = SessionTerminal(pids[i].intValue, apps);
            if (device != NODEV) sessionOn[@(device)] = @(i);
        }
        NSAppleEventDescriptor *tab =
            AppleEventProperty(kITerm2CurrentTab, AppleEventProperty(kITerm2CurrentWindow, nil));
        NSArray<NSString *> *inTab = AskEvery(pid, kITerm2SessionClass, kITerm2Tty, tab, 1);
        NSString *current = inTab.count > 1
            ? AskQuietly(pid, AppleEventProperty(kITerm2Tty, AppleEventProperty(kITerm2CurrentSession, tab)),
                         1).stringValue
            : inTab.firstObject;
        NSMutableArray<NSNumber *> *shown = [NSMutableArray array];
        for (NSString *tty in inTab) {
            NSNumber *at = sessionOn[@(TerminalAt(tty))];
            if (at) [shown addObject:at];
        }
        NSNumber *withKeyboard = current ? sessionOn[@(TerminalAt(current))] : nil;
        dispatch_async(dispatch_get_main_queue(), ^{
            self.asking = NO;
            if (!inTab.count) return;  // no answer, or no window
            self.allowed = YES;
            NSNumber *at = withKeyboard ?: (shown.count == 1 ? shown.firstObject : nil);
            if (at || !shown.count) done(at ? rows[at.unsignedIntegerValue] : nil);
        });
    });
}

#pragma mark On the panel's back

// iTerm2 on the panel's back: what Whozmove does with it, and macOS's Automation, which finding its tabs, typing into
// them and opening new ones needs.
- (NSArray<AppEntry *> *)appEntries {
    AppEntry *iterm = [AppEntry appWithId:self.appId name:self.name
                                     does:@"Lists the Claude Code sessions in its tabs and opens them, types the "
                                          @"panel's commands while a session waits at its prompt (with its Python "
                                          @"API off, only into a session alone in its window), and starts new "
                                          @"conversations in a new tab."
                                    order:30];
    iterm.permission = AppPermissionAutomation;
    iterm.permissionFor = @"Finds each session's tab, types into it, and opens new ones";
    // Its Python API, on as iTerm2's settings say, turned on or off in its Settings while it runs (turnAPI:).
    __weak typeof(self) weakSelf = self;
    AppSwitch *api = [AppSwitch switchWithKey:@"pythonAPI" title:@"Type into sessions that share a window"
                                         help:@"Turns on iTerm2's Python API in its Settings, which ask you first"
                                           on:^BOOL { return ITerm2APIOn(); }
                                          set:^(BOOL on) { [weakSelf turnAPI:on done:nil]; }];
    api.enabled = ^BOOL { return ITerm2Process() > 0; };
    iterm.switches = @[api];
    return @[iterm];
}

@end
