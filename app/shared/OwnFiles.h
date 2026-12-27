// OwnFiles: Whozmove's own files, checked against its signature by macOS before any of its pages loads from them.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <WebKit/WebKit.h>

// Why the app at `path` isn't as it was signed, in macOS's own words, or nil while it is: each file its signature names
// is there as it was, and no other, and so are the programs it carries (Contents/Helpers) and their files. With a
// `requirement` (SignerRequirement), it's by that signer too. What you put on an app (a tag, an icon of your own, a
// download's quarantine mark) changes none of this, and nothing goes online.
NSString *WhyNotAsSigned(NSString *path, NSString *requirement);
// The same of the app this is, where it was opened from: signed by whoever signed the code running, when that's a
// Developer ID, so a new version put in place while this one runs passes.
NSString *WhyOwnFilesChanged(void);

// Loads one of Whozmove's own pages (the panel's, its back's, the usage card's) once its files are as they were signed.
// While they aren't, it looks again each second for a few, as an update may be putting them in place; then it loads
// nothing and posts OwnFilesChanged, once. A load that ends without the page there (`ready`, asked each second, says
// whether it is) is made again, checked again, a few times. Asked for while it's still looking, it goes on with that.
// On the main thread.
void LoadOwnPage(WKWebView *view, NSURL *page, NSURL *folder, BOOL (^ready)(void));
// Posted on the main thread: what listens for the hooks and for sessions stops, and the app says why and quits.
extern NSString *const OwnFilesChanged;

// What one of those pages does as its web view asks whether to go to `url`, `page` being its own: each asks this, and
// does as it says.
typedef NS_ENUM(NSInteger, OwnPageMove) {
    OwnPageElsewhere,   // not its own page: it stays where it is
    OwnPageGoes,        // any other load of it: LoadOwnPage's own, which is never a Reload or a Back
    OwnPageLoadsAgain,  // Reload, in the menu a right-click brings up, or back to it: it stays, and loads by LoadOwnPage
};
// `type` tells LoadOwnPage's load, which is never a Reload or a Back, from those two.
OwnPageMove OwnPageMoveFor(NSURL *url, NSURL *page, WKNavigationType type);

// What LoadOwnPage does a second after a load, and each second until the page is there.
typedef NS_ENUM(NSInteger, OwnPageNext) {
    OwnPageIsThere,     // nothing more
    OwnPageOnItsWay,    // it looks again in a second
    OwnPageTriesAgain,  // the load ended without the page: it loads it again, its files checked
    OwnPageGivesUp,     // as many loads as it makes have ended so: it stops, until a load is asked for again
};
// `ready` is whether the page has loaded since it was asked for, `loading` whether its web view is loading, and `loads`
// how many loads have been made. WebKit says nothing of some loads it drops (a Reload just as one begins), only that
// it's loading no more, so this goes by that.
OwnPageNext OwnPageNextFor(BOOL ready, BOOL loading, int loads);
