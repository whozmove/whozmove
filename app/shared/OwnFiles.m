// OwnFiles: Whozmove's own files, checked against its signature by macOS before any of its pages loads from them.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "OwnFiles.h"
#include <Security/Security.h>
#include <objc/runtime.h>
#include <unistd.h>
#import "Log.h"
#import "Signature.h"

NSString *const OwnFilesChanged = @"WhozmoveOwnFilesChanged";

// How many times a page looks before it gives up, a second apart: an update takes the old files away and copies the
// new ones in, which is over well within this.
static const int kLooks = 10;
// How many loads it makes of a page that isn't there after them, so one that never loads isn't tried for ever.
static const int kLoads = 5;

NSString *WhyNotAsSigned(NSString *path, NSString *requirement) {
    SecStaticCodeRef code = NULL;
    SecRequirementRef wanted = NULL;
    OSStatus status = SecStaticCodeCreateWithPath((__bridge CFURLRef)[NSURL fileURLWithPath:path], kSecCSDefaultFlags,
                                                  &code);
    if (status == errSecSuccess && requirement)
        status = SecRequirementCreateWithString((__bridge CFStringRef)requirement, kSecCSDefaultFlags, &wanted);
    // The ordinary check covers the app's own files, and takes a program it carries by its signature alone:
    // kSecCSCheckNestedCode checks that program and its files too. The strict check is for how an app is built, which is
    // build.sh's and the release's to see to.
    if (status == errSecSuccess)
        status = SecStaticCodeCheckValidity(code, kSecCSCheckNestedCode | kSecCSNoNetworkAccess, wanted);
    if (code) CFRelease(code);
    if (wanted) CFRelease(wanted);
    if (status == errSecSuccess) return nil;
    return CFBridgingRelease(SecCopyErrorMessageString(status, NULL))
        ?: [NSString stringWithFormat:@"macOS's error %d", (int)status];
}

NSString *WhyOwnFilesChanged(void) {
    // The code running stays the same while it runs, so its signer is asked for once.
    static NSString *signer;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ signer = SignerRequirement(RunningSignature(getpid())); });
    return WhyNotAsSigned(NSBundle.mainBundle.bundlePath, signer);
}

// Set on a web view while LoadOwnPage is looking at it: one look a second is enough however often it's asked, and two
// loads at once would end each other.
static const char kLooking;

static void Load(WKWebView *view, NSURL *page, NSURL *folder, BOOL (^ready)(void), int looks, int loads);

// A timer, not a block on the main queue: the alert that may come of it runs the queue itself, which a block still
// running would hold up.
static void InASecond(WKWebView *view, void (^then)(WKWebView *view)) {
    __weak WKWebView *weakView = view;
    [NSTimer scheduledTimerWithTimeInterval:1 repeats:NO block:^(NSTimer *timer) {
        if (weakView) then(weakView);
    }];
}

static void Watch(WKWebView *view, NSURL *page, NSURL *folder, BOOL (^ready)(void), int loads) {
    InASecond(view, ^(WKWebView *view) {
        OwnPageNext next = OwnPageNextFor(ready(), view.loading, loads);
        if (next == OwnPageOnItsWay) return Watch(view, page, folder, ready, loads);
        if (next == OwnPageTriesAgain) return Load(view, page, folder, ready, kLooks, loads);
        objc_setAssociatedObject(view, &kLooking, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        if (next == OwnPageGivesUp)
            LogProblem([NSString stringWithFormat:@"%@ didn't load, asked %d times", page.lastPathComponent, loads]);
    });
}

static void Load(WKWebView *view, NSURL *page, NSURL *folder, BOOL (^ready)(void), int looks, int loads) {
    NSString *why = WhyOwnFilesChanged();
    if (!why) {
        [view loadFileURL:page allowingReadAccessToURL:folder];
        Watch(view, page, folder, ready, loads + 1);
        return;
    }
    if (looks > 1) {
        InASecond(view, ^(WKWebView *view) { Load(view, page, folder, ready, looks - 1, loads); });
        return;
    }
    static BOOL told;
    if (told) return;
    told = YES;
    LogProblem([@"Whozmove's own files aren't as they were signed, so no page loads: " stringByAppendingString:why]);
    [NSNotificationCenter.defaultCenter postNotificationName:OwnFilesChanged object:nil];
}

void LoadOwnPage(WKWebView *view, NSURL *page, NSURL *folder, BOOL (^ready)(void)) {
    if (objc_getAssociatedObject(view, &kLooking)) return;
    objc_setAssociatedObject(view, &kLooking, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    Load(view, page, folder, ready, kLooks, 0);
}

OwnPageMove OwnPageMoveFor(NSURL *url, NSURL *page, WKNavigationType type) {
    if (!url.isFileURL || ![url.URLByStandardizingPath.path isEqualToString:page.URLByStandardizingPath.path])
        return OwnPageElsewhere;
    return type == WKNavigationTypeReload || type == WKNavigationTypeBackForward ? OwnPageLoadsAgain : OwnPageGoes;
}

OwnPageNext OwnPageNextFor(BOOL ready, BOOL loading, int loads) {
    if (ready) return OwnPageIsThere;
    if (loading) return OwnPageOnItsWay;
    return loads < kLoads ? OwnPageTriesAgain : OwnPageGivesUp;
}
