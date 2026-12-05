// Helper: Whozmove Helper's copy in Whozmove's folder, put in place, checked before each start, and why it can't be
// used.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "Helper.h"
#include <copyfile.h>
#include <errno.h>
#include <stdio.h>
#include <sys/stat.h>
#include <unistd.h>
#include <Security/Security.h>
#import "Files.h"
#import "Log.h"

// Every program the app starts, but one that keeps Whozmove's permissions, starts through Whozmove Helper
// (app/helper/main.c): Whozmove starts the helper as its own (StartsAsItsOwn), and the helper starts the program as
// the helper's and waits for it. So macOS asks for a folder (Documents, Desktop, Downloads, a drive) in the helper's
// name, once, and the program and all it starts read only the folders you allowed the helper; Apple's own programs,
// git among them, can't ask for themselves. macOS judges a program inside Whozmove's own bundle as Whozmove, so the
// helper never runs from there: a copy of the one this build carries is kept in Whozmove's folder, put in place when
// it's missing or isn't that one, and checked before each start: nothing on its way a symbolic link, its signature
// whole, and its code hash the carried helper's. A copy that can't be used isn't run: the program starts as its own
// directly, with no permissions of Whozmove's or the helper's, and HelperProblem says why for the line under the
// header. Processes.m does the starting.

static NSString *const kHelperName = @"Whozmove Helper";

// The helper this build carries: in its bundle, or beside the program (a test's bare build). nil for none.
static NSString *CarriedHelper(void) {
    NSString *bundled = [NSBundle.mainBundle.bundlePath
        stringByAppendingPathComponent:[@"Contents/Helpers" stringByAppendingPathComponent:
                                        [kHelperName stringByAppendingPathExtension:@"app"]]];
    NSString *beside = [NSBundle.mainBundle.executablePath.stringByDeletingLastPathComponent
        stringByAppendingPathComponent:kHelperName];
    struct stat info;
    if (lstat(bundled.fileSystemRepresentation, &info) == 0 && S_ISDIR(info.st_mode)) return bundled;
    if (lstat(beside.fileSystemRepresentation, &info) == 0 && S_ISREG(info.st_mode)) return beside;
    return nil;
}

// The program inside a helper, a bundle or a program of its own.
static NSString *HelperProgramIn(NSString *helper) {
    return [helper.pathExtension isEqualToString:@"app"]
        ? [helper stringByAppendingPathComponent:[@"Contents/MacOS" stringByAppendingPathComponent:kHelperName]]
        : helper;
}

// What the copy's files are now, by lstat (never following a link): its folders, its program, Info.plist and its
// signature's record, each by device, file number, size and change times, which no program can set back. The same
// answer later means nothing there changed since it was checked; nil while anything on the way is a symbolic link.
static NSString *HelperStamp(NSString *copy) {
    NSMutableArray<NSString *> *paths = [NSMutableArray arrayWithObject:copy];
    if ([copy.pathExtension isEqualToString:@"app"])
        for (NSString *inside in @[@"Contents", @"Contents/MacOS", @"Contents/Info.plist",
                                   @"Contents/_CodeSignature", @"Contents/_CodeSignature/CodeResources"])
            [paths addObject:[copy stringByAppendingPathComponent:inside]];
    [paths addObject:HelperProgramIn(copy)];
    NSMutableString *stamp = [NSMutableString string];
    for (NSString *path in paths) {
        struct stat info;
        if (lstat(path.fileSystemRepresentation, &info) != 0 || S_ISLNK(info.st_mode)) return nil;
        [stamp appendFormat:@"%d:%llu:%lld:%ld.%ld:%ld.%ld;", info.st_dev, info.st_ino, info.st_size,
                            info.st_mtimespec.tv_sec, info.st_mtimespec.tv_nsec, info.st_ctimespec.tv_sec,
                            info.st_ctimespec.tv_nsec];
    }
    return stamp;
}

// A signed helper's code hash, once its whole signature checks out, strictly; nil otherwise.
static NSData *HelperHash(NSString *helper) {
    SecStaticCodeRef code = NULL;
    if (SecStaticCodeCreateWithPath((__bridge CFURLRef)[NSURL fileURLWithPath:helper], kSecCSDefaultFlags, &code))
        return nil;
    NSData *hash = nil;
    CFDictionaryRef info = NULL;
    if (SecStaticCodeCheckValidity(code, kSecCSStrictValidate | kSecCSCheckAllArchitectures, NULL) == errSecSuccess
        && SecCodeCopySigningInformation(code, kSecCSDefaultFlags, &info) == errSecSuccess) {
        id unique = ((__bridge NSDictionary *)info)[(__bridge NSString *)kSecCodeInfoUnique];
        if ([unique isKindOfClass:NSData.class]) hash = [unique copy];
    }
    if (info) CFRelease(info);
    CFRelease(code);
    return hash;
}

// Puts a fresh copy of the carried helper in place of `copy`, whatever is there (a link included, never followed):
// made beside it under a name of its own, its contents and modes only (no extended attributes: a download's
// quarantine mark stays with the app), then swapped in at once. YES once it's there.
static BOOL PutHelperInPlace(NSString *carried, NSString *copy) {
    NSString *folder = copy.stringByDeletingLastPathComponent;
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES
                                             attributes:@{NSFilePosixPermissions: @0700} error:nil];
    NSString *fresh = [folder stringByAppendingPathComponent:
                       [NSString stringWithFormat:@".%@.%d", copy.lastPathComponent, getpid()]];
    [NSFileManager.defaultManager removeItemAtPath:fresh error:nil];
    if (copyfile(carried.fileSystemRepresentation, fresh.fileSystemRepresentation, NULL,
                 COPYFILE_DATA | COPYFILE_STAT | COPYFILE_RECURSIVE | COPYFILE_NOFOLLOW) != 0) {
        LogProblem([NSString stringWithFormat:@"Whozmove Helper couldn't be copied into Whozmove's folder (%s)",
                    strerror(errno)]);
        [NSFileManager.defaultManager removeItemAtPath:fresh error:nil];
        return NO;
    }
    struct stat info;
    BOOL there = lstat(copy.fileSystemRepresentation, &info) == 0;
    int moved = there ? renamex_np(fresh.fileSystemRepresentation, copy.fileSystemRepresentation, RENAME_SWAP)
                      : rename(fresh.fileSystemRepresentation, copy.fileSystemRepresentation);
    if (moved != 0) LogProblem([NSString stringWithFormat:@"Whozmove Helper couldn't be put in place (%s)",
                                strerror(errno)]);
    // After a swap, what was there before is under the fresh one's name.
    [NSFileManager.defaultManager removeItemAtPath:fresh error:nil];
    if (moved == 0) PanelLog(@"Whozmove Helper put in place in Whozmove's folder");
    return moved == 0;
}

// The helper's state, under its lock: the carried helper's code hash, the copy's stamp when it last checked out, why
// it can't be used (nil while it can), whether that's this copy of Whozmove's own (it carries none, or a broken one),
// and whether the copy refused to run a program (a build whose own signature doesn't match its helper's), which holds
// until Try Again.
static NSObject *gHelperLock;
static NSData *gCarriedHash;
static NSString *gHelperChecked, *gHelperProblem;
static BOOL gHelperRefused, gHelperCarriedBad, gHelperAwaitsRestart;

// Whether this copy of Whozmove's own program has been replaced on disk since it started (an update put in place, to
// take over at the next start): the helper checks the Whozmove that starts it against its files, so it would refuse
// every program until then. Told by the program file's device and number, noted the first time this is asked (as the
// app starts, PutHelperInPlaceNow).
static BOOL AppReplacedOnDisk(void) {
    static dev_t device;
    static ino_t number;
    static dispatch_once_t once;
    const char *program = NSBundle.mainBundle.executablePath.fileSystemRepresentation;
    dispatch_once(&once, ^{
        struct stat info;
        if (stat(program, &info) == 0) {
            device = info.st_dev;
            number = info.st_ino;
        }
    });
    struct stat now;
    return number && (stat(program, &now) != 0 || now.st_dev != device || now.st_ino != number);
}

static NSObject *HelperLock(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{ gHelperLock = [NSObject new]; });
    return gHelperLock;
}

static void HelperCantBeUsed(NSString *why) {
    if (![gHelperProblem isEqualToString:why])
        LogProblem([@"Whozmove Helper can't be used: " stringByAppendingString:why]);
    gHelperProblem = why;
    gHelperChecked = nil;
}

// The copy's program, checked, to start a program through; nil when it can't be used (HelperProblem says why). A copy
// that doesn't check out is put in place again, once each time.
NSString *HelperToRun(void) {
    @synchronized (HelperLock()) {
        if (gHelperRefused) return nil;
        if (AppReplacedOnDisk()) {
            gHelperAwaitsRestart = YES;
            HelperCantBeUsed(@"a new version of Whozmove is in place, waiting for it to restart");
            return nil;
        }
        NSString *carried = CarriedHelper();
        if (!gCarriedHash && carried) gCarriedHash = HelperHash(carried);
        gHelperCarriedBad = !gCarriedHash;
        if (!carried) {
            HelperCantBeUsed(@"this copy of Whozmove doesn't carry it");
            return nil;
        }
        if (!gCarriedHash) {
            HelperCantBeUsed(@"the one this copy of Whozmove carries isn't signed as it should be");
            return nil;
        }
        NSString *copy = AppDir(carried.lastPathComponent);
        NSString *stamp = HelperStamp(copy);
        if (stamp && [stamp isEqualToString:gHelperChecked]) return HelperProgramIn(copy);
        for (int attempt = 0; attempt < 2; attempt++) {
            NSString *before = HelperStamp(copy);
            if (before && [HelperHash(copy) isEqual:gCarriedHash] && [HelperStamp(copy) isEqualToString:before]) {
                gHelperChecked = before;
                gHelperProblem = nil;
                return HelperProgramIn(copy);
            }
            if (attempt == 0 && !PutHelperInPlace(carried, copy)) break;
        }
        HelperCantBeUsed(@"its copy in Whozmove's folder couldn't be put in place");
        return nil;
    }
}

void PutHelperInPlaceNow(void) {
    HelperToRun();
}

NSString *HelperProblem(void) {
    @synchronized (HelperLock()) {
        return gHelperProblem;
    }
}

BOOL HelperNeedsWhozmoveAgain(void) {
    @synchronized (HelperLock()) {
        return gHelperProblem && gHelperCarriedBad && !gHelperAwaitsRestart;
    }
}

BOOL HelperAwaitsRestart(void) {
    @synchronized (HelperLock()) {
        return gHelperProblem && gHelperAwaitsRestart;
    }
}

void HelperTryAgain(void) {
    @synchronized (HelperLock()) {
        gHelperRefused = NO;
        gCarriedHash = nil;
        gHelperChecked = nil;
        gHelperProblem = nil;
    }
    HelperToRun();
}

void HelperRanNothing(int startError) {
    @synchronized (HelperLock()) {
        gHelperRefused = YES;
        HelperCantBeUsed(startError > 0 ? [NSString stringWithFormat:@"it didn't start (%s)", strerror(startError)]
                         : startError == HelperNoSandbox
                             ? @"macOS refused the sandbox that stops programs controlling other apps"
                             : @"it refused to run a program for this copy of Whozmove");
    }
}
