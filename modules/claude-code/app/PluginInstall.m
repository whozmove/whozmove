// PluginInstall: Whozmove's hooks put into Claude Code, as its plugin, and kept up to date there.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
//
// Claude Code runs the hooks from the folder they were added from (ClaudeCodeFacts.h): here PluginFolder, in Whozmove's
// own folder. The hooks this app carries go there first, then Claude Code is told with its own commands, run as the
// usage check runs `claude`. So a hook file changed there reaches open sessions at once, while hooks.json's wiring is
// as each session started. Nothing here edits Claude Code's settings itself. The copy also says which Whozmove its
// hooks answer to (hooks/panel-rule.json), from this program's own signature.
#import "PluginInstall.h"
#import <CommonCrypto/CommonDigest.h>
#import <stdio.h>
#include <unistd.h>
#import "ClaudeCommand.h"
#import "ClaudeCodeFacts.h"
#import "Files.h"
#import "Log.h"
#import "Processes.h"
#import "Signature.h"

// How long one `claude plugin` command may take: about half a second each, but one can fetch.
static const NSTimeInterval kCommandTime = 60;

NSString *PluginFolder(void) {
    return AppDir(@"plugin");
}

// The version a copy of the plugin says it is, which names its hooks' contents (plugin.sh).
static NSString *VersionOf(NSString *plugin) {
    NSString *manifest = [plugin stringByAppendingPathComponent:@".claude-plugin/plugin.json"];
    return AsText(AsRecord(ReadJSON(manifest))[@"version"]);
}

#pragma mark Which Whozmove the hooks answer to

// The rule in a copy of the plugin (hooks/whozmove_panel.py reads it).
static NSString *RuleIn(NSString *plugin) {
    return [plugin stringByAppendingPathComponent:@"hooks/panel-rule.json"];
}

NSDictionary *PanelRuleFor(NSDictionary *signature) {
    NSString *cdhash = AsText(signature[@"cdhash"]), *requirement = SignerRequirement(signature);
    if (!cdhash) return nil;
    return requirement ? @{@"cdhash": cdhash, @"requirement": requirement} : @{@"cdhash": cdhash};
}

// This program's own rule, asked of the system once: the code it runs stays the same while it runs.
static NSDictionary *OwnPanelRule(void) {
    static NSDictionary *rule;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ rule = PanelRuleFor(RunningSignature(getpid())); });
    return rule;
}

BOOL PanelRuleTakes(NSDictionary *rule, NSDictionary *own) {
    NSString *requirement = AsText(own[@"requirement"]);
    return [AsText(own[@"cdhash"]) isEqual:AsText(rule[@"cdhash"])]
        || (requirement && [requirement isEqual:AsText(rule[@"requirement"])]);
}

BOOL HooksTakePanel(void) {
    NSString *hooks = [PluginFolder() stringByAppendingPathComponent:@"hooks"];
    // Hooks without whozmove_panel.py have no rule to read.
    if (![NSFileManager.defaultManager fileExistsAtPath:[hooks stringByAppendingPathComponent:@"whozmove_panel.py"]])
        return YES;
    return PanelRuleTakes(AsRecord(ReadJSONKept(RuleIn(PluginFolder()))), OwnPanelRule());
}

// Eight hex digits of what a rule goes by: its requirement, so that builds by the same signer keep them, else the one
// build's cdhash.
static NSString *RuleMark(NSDictionary *rule) {
    NSString *by = AsText(rule[@"requirement"]) ?: AsText(rule[@"cdhash"]) ?: @"";
    NSData *data = [by dataUsingEncoding:NSUTF8StringEncoding];
    uint8_t hash[CC_SHA256_DIGEST_LENGTH];
    CC_SHA256(data.bytes, (CC_LONG)data.length, hash);
    return [NSString stringWithFormat:@"%02x%02x%02x%02x", hash[0], hash[1], hash[2], hash[3]];
}

static BOOL PutJSON(NSDictionary *value, NSString *path) {
    NSData *data = [NSJSONSerialization dataWithJSONObject:value options:NSJSONWritingPrettyPrinted
                        | NSJSONWritingSortedKeys | NSJSONWritingWithoutEscapingSlashes error:nil];
    return [data writeToFile:path atomically:YES];
}

// Puts the rule into a copy of the plugin, with `version` as that copy's version; with no rule, the copy has none.
static BOOL PutRule(NSString *plugin, NSDictionary *rule, NSString *version) {
    [NSFileManager.defaultManager removeItemAtPath:RuleIn(plugin) error:nil];
    if (!rule) return YES;
    NSString *manifest = [plugin stringByAppendingPathComponent:@".claude-plugin/plugin.json"];
    NSMutableDictionary *said = [AsRecord(ReadJSON(manifest)) mutableCopy];
    said[@"version"] = version;
    return said && PutJSON(rule, RuleIn(plugin)) && PutJSON(said, manifest);
}

#pragma mark Putting them in

// The copy Claude Code reads, made again from `hooks` when its version differs or it has gone (which also clears the
// "failed to load" Claude Code lists a plugin with while its folder is missing), or `again` (Try Again): copied beside
// it, then swapped in, so Claude Code never reads half of one. Whozmove's folder is yours alone, as Claude Code's own
// is. Its hooks are dated as they go in, not as they were built, which a copy keeps: SessionHasHookPart goes by when a
// part went in. A copy already of that version whose rule names another build's cdhash has only that file replaced.
// Nil once it's there, else why not.
static NSString *CopyHooks(NSString *hooks, BOOL again) {
    NSString *plugin = PluginFolder(), *built = VersionOf(hooks);
    if (!built) return @"This copy of Whozmove carries no hooks";
    // Claude Code takes an update only for a new version, so the version goes by the rule too.
    NSDictionary *rule = OwnPanelRule();
    NSString *want = rule ? [NSString stringWithFormat:@"%@.%@", built, RuleMark(rule)] : built;
    if (!again && [VersionOf(plugin) isEqualToString:want]) {
        // Builds signed by the same team share a version. The rule names this one's cdhash, which the hooks check at
        // once, without asking codesign.
        if (rule && ![AsText(AsRecord(ReadJSON(RuleIn(plugin)))[@"cdhash"]) isEqual:rule[@"cdhash"]]
            && !PutJSON(rule, RuleIn(plugin)))
            return @"Couldn't put the hooks in Whozmove's folder";
        return nil;
    }
    NSFileManager *files = NSFileManager.defaultManager;
    [files createDirectoryAtPath:AppDir(nil) withIntermediateDirectories:YES
                      attributes:@{NSFilePosixPermissions: @0700} error:nil];
    NSString *beside = [plugin stringByAppendingString:@".new"];
    [files removeItemAtPath:beside error:nil];
    if (![files copyItemAtPath:hooks toPath:beside error:nil] || !PutRule(beside, rule, want))
        return @"Couldn't copy the hooks into Whozmove's folder";
    BOOL swapped = [files fileExistsAtPath:plugin]
        ? renamex_np(beside.fileSystemRepresentation, plugin.fileSystemRepresentation, RENAME_SWAP) == 0
        : rename(beside.fileSystemRepresentation, plugin.fileSystemRepresentation) == 0;
    [files removeItemAtPath:beside error:nil];  // the copy that was there before, once swapped
    if (!swapped) return @"Couldn't put the hooks in Whozmove's folder";
    NSString *placed = [plugin stringByAppendingPathComponent:@"hooks"];
    for (NSString *name in [files contentsOfDirectoryAtPath:placed error:nil])
        [files setAttributes:@{NSFileModificationDate: NSDate.date}
                ofItemAtPath:[placed stringByAppendingPathComponent:name] error:nil];
    PanelLog(@"plugin: hooks %@ copied into Whozmove's folder", want);
    return nil;
}

// One `claude plugin` command, briefly, with what `claude` runs with (ClaudeEnvironment): {status, out, timedOut}, or
// nil if it couldn't start. `errors` puts what it says on its error output into `out` too.
static NSDictionary *Claude(NSString *claude, NSArray<NSString *> *arguments, NSDictionary *environment, BOOL errors) {
    NSDictionary *run = RunBriefly(claude, arguments, environment, kCommandTime, 256 * 1024, errors);
    PanelLog(@"plugin: claude %@ -> %@", [arguments componentsJoinedByString:@" "],
             !run ? @"didn't start" : [run[@"timedOut"] boolValue] ? @"too slow" : run[@"status"]);
    return run;
}

static BOOL Succeeded(NSDictionary *run) {
    return run && ![run[@"timedOut"] boolValue] && [run[@"status"] intValue] == 0;
}

// What a command that didn't work said last: the last line of what it printed that isn't empty, as the line shows it.
static NSString *LastLine(NSDictionary *run) {
    if (!run) return @"Claude Code didn't start";
    if ([run[@"timedOut"] boolValue]) return @"Claude Code took too long to answer";
    NSString *text = [[NSString alloc] initWithData:run[@"out"] encoding:NSUTF8StringEncoding] ?: @"";
    for (NSString *line in [text componentsSeparatedByString:@"\n"].reverseObjectEnumerator) {
        NSString *said = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (said.length) return Clip(said, 200);
    }
    return [NSString stringWithFormat:@"Claude Code stopped with %@", run[@"status"]];
}

// Claude Code's plugins, from `claude plugin list --json` (checked with 2.1.302): a list of entries, each with its id,
// version and whether it's enabled, and `errors` while it can't load. Read from the first [ to the last ], so a line it
// prints around the list can't hide it. Nil when that can't be read.
static NSArray<NSDictionary *> *Listed(NSDictionary *run) {
    if (!Succeeded(run)) return nil;
    NSData *out = run[@"out"];
    NSData *open = [@"[" dataUsingEncoding:NSUTF8StringEncoding];
    NSData *close = [@"]" dataUsingEncoding:NSUTF8StringEncoding];
    NSRange from = out.length ? [out rangeOfData:open options:0 range:NSMakeRange(0, out.length)]
                              : NSMakeRange(NSNotFound, 0);
    NSRange to = out.length ? [out rangeOfData:close options:NSDataSearchBackwards range:NSMakeRange(0, out.length)]
                            : NSMakeRange(NSNotFound, 0);
    if (from.location == NSNotFound || to.location == NSNotFound || to.location < from.location) return nil;
    NSData *list = [out subdataWithRange:NSMakeRange(from.location, NSMaxRange(to) - from.location)];
    NSArray *entries = AsList([NSJSONSerialization JSONObjectWithData:list options:0 error:nil]);
    if (!entries) return nil;
    NSMutableArray *plugins = [NSMutableArray array];
    for (id entry in entries)
        if (AsRecord(entry)) [plugins addObject:entry];
    return plugins;
}

// Try Again puts it all in again from the start: the hooks copied whatever their version, then, where Claude Code lists
// the plugin, its marketplace and the plugin brought up to date, so Claude Code reads them again, and its list asked
// once more for what it says now.
NSDictionary *ConnectPlugin(NSString *answer, BOOL before, NSString *hooks, NSString *path) {
    BOOL again = [answer isEqualToString:@"retry"];
    NSString *why = CopyHooks(hooks, again);
    if (why) return @{@"state": @"failed", @"detail": why};
    NSString *want = VersionOf(PluginFolder());
    NSArray<NSString *> *candidates = ClaudeCandidates(path);
    if (!candidates.count) return @{@"state": @"noCommand"};
    NSDictionary *environment = ClaudeEnvironment(path);
    // The first `claude` that lists its plugins: one that can't (too old, broken) gives way to the next, as for the
    // usage check.
    NSString *claude = nil;
    NSArray<NSDictionary *> *plugins = nil;
    NSDictionary *first = nil;
    for (NSString *each in candidates) {
        NSDictionary *run = Claude(each, PluginListArguments(), environment, NO);
        plugins = Listed(run);
        if (plugins) {
            claude = each;
            break;
        }
        if (!first) first = Claude(each, PluginListArguments(), environment, YES);  // again, for what it says
    }
    if (!claude) return @{@"state": @"failed", @"detail": LastLine(first)};

    NSDictionary *mine = nil;
    BOOL another = NO;
    for (NSDictionary *plugin in plugins) {
        NSString *pluginId = AsText(plugin[@"id"]);
        if ([pluginId isEqualToString:kWhozmovePlugin]) mine = plugin;
        else if ([pluginId hasPrefix:[kWhozmoveMarketplace stringByAppendingString:@"@"]]) another = YES;
    }
    if (!mine) {
        // A copy of Whozmove's plugin from a marketplace of your own is left as it is, with no second one beside it.
        if (another) {
            PanelLog(@"plugin: another marketplace's whozmove is installed, so it's left as it is");
            return @{@"state": @"ready"};
        }
        // Taken out since it was put in: left out, unless you ask for it back on the line.
        if (before && ![answer isEqualToString:@"addBack"]) return @{@"state": @"removed"};
        NSDictionary *run = Claude(claude, PluginMarketplaceAddArguments(PluginFolder()), environment, YES);
        if (Succeeded(run)) run = Claude(claude, PluginInstallArguments(), environment, YES);
        if (!Succeeded(run)) return @{@"state": @"failed", @"detail": LastLine(run)};
        return @{@"state": @"added"};
    }
    BOOL turnedOn = NO;
    if (![mine[@"enabled"] isEqual:@YES]) {
        if (![answer isEqualToString:@"turnOn"]) return @{@"state": @"turnedOff"};
        NSDictionary *run = Claude(claude, PluginEnableArguments(), environment, YES);
        if (!Succeeded(run)) return @{@"state": @"failed", @"detail": LastLine(run)};
        turnedOn = YES;
    }
    if (again || ![AsText(mine[@"version"]) isEqualToString:want]) {
        NSDictionary *run = Claude(claude, PluginMarketplaceUpdateArguments(), environment, YES);
        if (Succeeded(run)) run = Claude(claude, PluginUpdateArguments(), environment, YES);
        if (!Succeeded(run)) return @{@"state": @"failed", @"detail": LastLine(run)};
        if (!again) return @{@"state": turnedOn ? @"added" : @"updated"};
        for (NSDictionary *plugin in Listed(Claude(claude, PluginListArguments(), environment, NO)) ?: @[])
            if ([AsText(plugin[@"id"]) isEqualToString:kWhozmovePlugin]) mine = plugin;
    }
    NSString *error = AsText(AsList(mine[@"errors"]).firstObject);
    if (error) return @{@"state": @"failed", @"detail": Clip(error, 200)};
    return @{@"state": turnedOn || again ? @"added" : @"ready"};
}

#pragma mark Which sessions have a part of the hooks

// Since when the hooks in Whozmove's folder have had each part, as first seen there (the app's own defaults; the
// switch part's key is as it was before there were others).
static NSString *const kHookPartSince[] = {
    [HookPartSwitches] = @"switchHookSince",
    [HookPartDontWait] = @"dontWaitHookSince",
    [HookPartHookLine] = @"hookLineSince",
    [HookPartApprovePlan] = @"approvePlanSince",
    [HookPartBetweenSteps] = @"betweenStepsHookSince",
};

// The file in the hooks put in place that has the part, if it has it now. Asked for each running row on every read, so
// each file is read again only once it has changed (ReadJSONKept, ReadTextKept).
static NSString *FileWithPart(HookPart part) {
    NSString *hooks = [PluginFolder() stringByAppendingPathComponent:@"hooks"];
    if (part == HookPartSwitches || part == HookPartBetweenSteps) {
        NSString *path = [hooks stringByAppendingPathComponent:@"hooks.json"];
        NSString *event = part == HookPartSwitches ? @"PreModelSwitch" : @"PostToolBatch";
        return AsRecord(AsRecord(ReadJSONKept(path))[@"hooks"])[event] ? path : nil;
    }
    NSString *path = [hooks stringByAppendingPathComponent:@"whozmove-claude-permission.py"];
    NSString *text = ReadTextKept(path);
    NSString *marker = part == HookPartDontWait ? @"\nDONT_WAIT = "
        : part == HookPartApprovePlan ? @"\nAPPROVE_PLAN = " : @"\nHOOK_LINE = ";
    return [text containsString:marker] ? path : nil;
}

// The hooks are dated as they're put in place (CopyHooks), so the time of the first copy with the part the app sees is
// when that part went in; a later copy's time is kept back from it.
BOOL SessionHasHookPart(pid_t pid, HookPart part, BOOL remember) {
    NSUserDefaults *defaults = NSUserDefaults.standardUserDefaults;
    NSString *key = kHookPartSince[part], *path = FileWithPart(part);
    if (!path) {
        if (remember) [defaults removeObjectForKey:key];
        return NO;
    }
    NSDate *placed = [NSFileManager.defaultManager attributesOfItemAtPath:path error:nil].fileModificationDate;
    double since = remember ? [defaults doubleForKey:key] : 0;
    if (placed && (!since || placed.timeIntervalSince1970 < since)) {
        since = placed.timeIntervalSince1970;
        if (remember) [defaults setDouble:since forKey:key];
    }
    long long started = ProcessStartedAt(pid);  // microseconds since 1970
    return since > 0 && started > 0 && started / 1e6 > since;
}

BOOL HookPartInPlace(HookPart part) {
    return FileWithPart(part) != nil;
}

NSString *HooksStamp(void) {
    NSString *folder = ClaudeDir(kClaudeCodePlugins);
    double installed = FileModifiedAt([folder stringByAppendingPathComponent:kClaudeCodeInstalledPlugins]);
    if (!installed) return nil;
    double marketplaces = FileModifiedAt([folder stringByAppendingPathComponent:kClaudeCodeKnownMarketplaces]);
    // The settings files say whether it's on, but they're never read for it: when they were written is enough, as
    // they hold other things that are no one else's business.
    double settings = FileModifiedAt(ClaudeDir(kClaudeCodeSettings));
    double machine = FileModifiedAt(MachineFile(kClaudeCodeManagedSettings));
    return [NSString stringWithFormat:@"%f %f %f %f", installed, marketplaces, settings, machine];
}
