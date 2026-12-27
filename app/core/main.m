// main: starts Whozmove, or runs one of the print modes the tests check (PrintRun): --print-rows, --print-waits,
// --print-browsing, --print-edges, --print-edit-keys, --print-talking, --print-on-top, --print-file-reads,
// --print-started-as, --print-tool-limit, --print-other-apps, --print-ticked, --print-own-files and --print-routes here,
// and the modules' own.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "AppDelegate.h"
#import "Processes.h"
#import "OwnFiles.h"
#import "Signature.h"
#import "Allowed.h"
#import "Sealed.h"
#import "Keychain.h"
#import "Row.h"
#import "Files.h"
#import "Git.h"
#import "AppleEvents.h"
#import "AppleScript.h"
#import "Accessibility.h"
#import "Work.h"
#import "Core.h"
#import "Modules.h"
#import "Printing.h"
#import "Browser.h"
#import "EditKeys.h"
#import "Focus.h"
#import "PanelWindow.h"
#import "Talking.h"
#import "EdgeIcon.h"
#import "SideCat.h"
#import "Rows.h"
#import "FolderWatch.h"
#import "ProcessWatch.h"
#include <copyfile.h>
#include <sys/socket.h>
#include <sys/un.h>

// `Whozmove --print-rows`: the rows the panel would get for the home folder in $HOME, as JSON, then quit.
// tests/rows.sh runs it against a sample home and compares with a recorded copy, so any change to how rows
// are built shows.
static int PrintRows(Core *core) {
    return PrintJSON([SettledRows(core) valueForKey:@"json"]);
}

// `Whozmove --print-waits`: for each listed session, why its next steps and its Deploy would wait now (null when
// they wouldn't), as JSON, then quit. tests/rows.sh checks it: a step taken while another agent works in the same
// checkout would act on files half-way through a change.
static int PrintWaits(Core *core) {
    NSArray<Row *> *rows = SettledRows(core);
    NSMutableDictionary *waits = [NSMutableDictionary dictionary];
    for (Row *row in rows)
        if (row.sessionId) waits[row.sessionId] = WhyStepsWait(row, rows, @"These wait") ?: NSNull.null;
    return PrintJSON(waits);
}

// `Whozmove --print-browsing <folder>`: where each kind of address goes from sample setups of a Browser (the web, a
// site and its links out, a folder's pages with and without the web's parts), the folders too wide to show a page
// from, the store each name's sign-ins are kept in, and how a Browser introduces itself, then quit. tests/browser.sh
// runs it on a sample folder: a page that could reach what it shouldn't, or a name kept in another store (which would
// sign you out), shows there.
static int PrintBrowsing(NSArray<NSString *> *arguments) {
    if (arguments.count != 1) {
        fprintf(stderr, "--print-browsing takes a folder\n");
        return 2;
    }
    NSString *top = arguments[0];
    BrowserSetup *folder = [BrowserSetup folder:[NSURL fileURLWithPath:top isDirectory:YES]];
    if (!folder) {
        fprintf(stderr, "%s can't be a page's folder\n", top.UTF8String);
        return 2;
    }
    BrowserSetup *web = [BrowserSetup web], *site = [BrowserSetup web];
    site.sites = @[@"google.com"];
    site.linksOut = YES;
    BrowserSetup *prototype = [folder copy], *parts = [folder copy];
    prototype.linksOut = parts.linksOut = YES;
    parts.webParts = YES;
    NSArray *setups = @[web, site, folder, prototype, parts];
    printf("Setups: [1] the web; [2] the web, staying on google.com, links out; [3] a folder; [4] a folder, links\n"
           "out; [5] a folder, links out, with the web's parts\n");
    NSString *file = [@"file://" stringByAppendingString:[NSURL fileURLWithPath:top].path];
    // Each: what it is, its address, as the page or a frame, and pressed or not.
    NSArray<NSArray *> *cases = @[
        @[@"the folder's page", [file stringByAppendingString:@"/page.html"], @YES, @NO],
        @[@"a # link on the same page", [file stringByAppendingString:@"/page.html#top"], @YES, @YES],
        @[@"a hash route", [file stringByAppendingString:@"/page.html#/settings/2"], @YES, @YES],
        @[@"a file beside it", [file stringByAppendingString:@"/beside.html"], @YES, @YES],
        @[@"a file in a folder in it", [file stringByAppendingString:@"/sub/inner.html"], @YES, @YES],
        @[@"a file that isn't there yet", [file stringByAppendingString:@"/later.html"], @YES, @NO],
        @[@"../ out of the folder", [file stringByAppendingString:@"/../outside/secret.html"], @YES, @YES],
        @[@"../ out of it, by itself", [file stringByAppendingString:@"/../outside/secret.html"], @YES, @NO],
        @[@"a link in it leading out", [file stringByAppendingString:@"/link/secret.html"], @YES, @YES],
        @[@"a folder named like it", [file stringByAppendingString:@"-other/page.html"], @YES, @YES],
        @[@"a file elsewhere, pressed", @"file:///etc/hosts", @YES, @YES],
        @[@"about:blank, a frame", @"about:blank", @NO, @NO],
        @[@"about:srcdoc, a frame", @"about:srcdoc", @NO, @NO],
        @[@"about:blank, a window", @"about:blank", @YES, @NO],
        @[@"data:, a frame", @"data:text/html,<p>hi</p>", @NO, @NO],
        @[@"data:, as the page", @"data:text/html,<p>hi</p>", @YES, @NO],
        @[@"blob:, a frame", @"blob:null/6f2c1a5e-0000-4000-8000-000000000001", @NO, @NO],
        @[@"javascript:, pressed", @"javascript:void(0)", @YES, @YES],
        @[@"a site, as the page", @"https://mail.google.com/mail/u/0/", @YES, @NO],
        @[@"a site's link to itself, pressed", @"https://mail.google.com/mail/u/0/#inbox", @YES, @YES],
        @[@"a link to another of its sites", @"https://accounts.google.com/Logout", @YES, @YES],
        @[@"a link to another site, pressed", @"https://news.example.com/story", @YES, @YES],
        @[@"a sign-in going to another site", @"https://login.example.com/oauth", @YES, @NO],
        @[@"a plain http site", @"http://example.com/", @YES, @NO],
        @[@"a frame of another site", @"https://www.youtube.com/embed/abc", @NO, @NO],
        @[@"an email link, pressed", @"mailto:someone@example.com", @YES, @YES],
        @[@"an email link, by itself", @"mailto:someone@example.com", @YES, @NO],
        @[@"an app's own link, pressed", @"zoommtg://zoom.us/join?confno=1", @YES, @YES],
        @[@"an address with no kind", @"example.com", @YES, @YES],
    ];
    NSDictionary<NSNumber *, NSString *> *words = @{@(BrowserLoads): @"loads", @(BrowserRefuses): @"refused",
                                                    @(BrowserOpensOutside): @"outside", @(BrowserAsksOwner): @"asks"};
    printf("%-34s %-8s %-8s %-8s %-8s %-8s %s\n", "", "[1]", "[2]", "[3]", "[4]", "[5]", "address (page or frame,"
           " pressed)");
    for (NSArray *each in cases) {
        NSURL *address = [NSURL URLWithString:each[1]];
        BOOL page = [each[2] boolValue], pressed = [each[3] boolValue];
        printf("%-34s", [each[0] UTF8String]);
        for (BrowserSetup *setup in setups)
            printf(" %-8s", words[@(BrowserWhereTo(setup, address, page, pressed))].UTF8String);
        printf(" %s (%s%s)\n", [each[1] UTF8String], page ? "page" : "frame", pressed ? ", pressed" : "");
    }
    printf("Whether a page can be shown from each folder (no: the disk's top, your home folder or one holding it, or\n"
           "no folder):\n");
    NSString *home = Home();
    for (NSString *path in @[@"/", home, home.stringByDeletingLastPathComponent, top, @"/no/such/folder",
                             [top stringByAppendingPathComponent:@"page.html"]]) {
        BrowserSetup *setup = [BrowserSetup folder:[NSURL fileURLWithPath:path]];
        printf("  %s: %s\n", path.UTF8String, setup ? "yes" : "no");
    }
    printf("The store each name's sign-ins are kept in:\n");
    for (NSString *name in @[@"Mailbox", @"Daybook", @"mailbox", @""])
        printf("  \"%s\": %s\n", name.UTF8String, BrowserStoreFor(name).UUIDString.UTF8String ?: "nothing kept");
    BrowserSetup *plain = [BrowserSetup web];
    plain.asSafari = NO;
    printf("Introduced to sites as:\n  Safari: %s\n  Safari, not found: %s\n  WebKit's own: %s\n",
           BrowserIntroduction(web, @"26.2").UTF8String, BrowserIntroduction(web, nil).UTF8String,
           BrowserIntroduction(plain, @"26.2").UTF8String ?: "(its own words)");
    return 0;
}

// `Whozmove --print-edges`: what the panel's edge does with sample panels and screens, then quit: the side the icons at
// its edge are on (EdgeSideFor), where the panel folds round Whozmove beside it (SideCatFoldAt), whether a two-finger
// swipe is the panel's and whether it flicks the panel (SwipeWay, SwipeFlicks), where a flicked panel goes and how much
// of it shows on its way (ParkedOrigin, ParkedShows), how far a swipe on Whozmove at the screen's edge pulls the panel
// back out, whether it then comes back, and how far it pushes Whozmove in (SwipePulled, PullBrings, SideCatPushed),
// which way what comes out of the folded cat goes, the room the window takes in for it, and where that takes a click
// (CatWayFor, CatRoomFrame, CatRoomTakes), and the room the window asks for to turn over, where macOS keeps it at the
// top of the screen and how far that moves it (TurnRoom, PageFrameIn), and how tall the header and the list may get on
// a screen and the open panel where it is, with room kept for what hangs below it and for the lines under the header
// (ListLimitFor, RoomFor), and how tall it opens out of the folded panel (OpenedHeight). tests/edges.sh compares it
// with a recorded copy.
static int PrintEdges(void) {
    NSRect screen = NSMakeRect(0, 0, 1440, 875), list = NSMakeRect(0, 0, 340, 600);
    printf("The side the icons are on, on a screen 1440 wide (its middle at 720, 40 either side before it changes):\n");
    struct { const char *what; CGFloat middle; NSString *current; } sides[] = {
        {"a panel at the left, at first", 200, nil}, {"at the right, at first", 1200, nil},
        {"its middle at 750, on the right", 750, @"right"}, {"…at 761", 761, @"right"},
        {"its middle at 690, on the left", 690, @"left"}, {"…at 679", 679, @"left"}};
    for (size_t i = 0; i < sizeof sides / sizeof *sides; i++)
        printf("  %s: %s\n", sides[i].what,
               EdgeSideFor(NSOffsetRect(list, sides[i].middle - 170, 0), screen, sides[i].current).UTF8String);
    printf("Where the folded glass's middle goes, from the list's top-left corner at (1000, 800), y running down:\n");
    struct { const char *what; NSPoint middle; CGFloat shift, lift; } folds[] = {
        {"the head 30 down at the panel's left edge, level", {1000, 770}, 0, 0},
        {"…dipped under the press, 2 up", {1000, 770}, 0, -2}, {"…turned 3.5 to the left", {1000, 770}, -3.5, 0},
        {"at the right edge, 9 out", {1349, 770}, 0, -2}};
    for (size_t i = 0; i < sizeof folds / sizeof *folds; i++) {
        NSPoint at = SideCatFoldAt(folds[i].middle, folds[i].shift, folds[i].lift, NSMakePoint(1000, 800));
        printf("  %s: (%.0f, %.0f)\n", folds[i].what, at.x, at.y);
    }
    printf("A two-finger swipe, the fingers gone so far (1 the panel's, -1 the list's, 0 too soon to say):\n");
    CGFloat swipes[][2] = {{3, 1}, {8, 1}, {-8, 3}, {8, 5}, {2, 9}, {0, -7}};
    for (size_t i = 0; i < sizeof swipes / sizeof *swipes; i++)
        printf("  %.0f across, %.0f down: %d\n", swipes[i][0], swipes[i][1], SwipeWay(swipes[i][0], swipes[i][1]));
    printf("Fingers lifting, at a speed in points a second, having gone so far across: whether they flick it:\n");
    CGFloat flicks[][2] = {{1200, 40}, {-1500, -60}, {500, 40}, {1200, -10}, {801, 5}};
    for (size_t i = 0; i < sizeof flicks / sizeof *flicks; i++)
        printf("  %.0f, gone %.0f: %s\n", flicks[i][0], flicks[i][1],
               SwipeFlicks(flicks[i][0], flicks[i][1]) ? "yes" : "no");
    NSRect room = NSMakeRect(0, 0, 1440, 875), panel = NSMakeRect(1000, 200, 340, 600);
    NSPoint right = ParkedOrigin(panel, room, YES), left = ParkedOrigin(panel, room, NO);
    printf("A panel at (1000, 200), 340 wide, flicked: to the right, to (%.0f, %.0f); to the left, to (%.0f, %.0f)\n",
           right.x, right.y, left.x, left.y);
    printf("How much shows on its way to the right, its left edge at 1000, 1100, 1270, 1355, 1440:");
    CGFloat lefts[] = {1000, 1100, 1270, 1355, 1440};
    for (size_t i = 0; i < sizeof lefts / sizeof *lefts; i++)
        printf(" %.3f", ParkedShows(NSMakeRect(lefts[i], 200, 340, 600), room));
    printf("\n");
    printf("Pulled back out, 300 from where it was, the fingers gone 0, 100, 300, 340, 600, 2000 toward the middle: "
           "out");
    CGFloat pulls[] = {0, 100, 300, 340, 600, 2000};
    for (size_t i = 0; i < sizeof pulls / sizeof *pulls; i++) printf(" %.1f", SwipePulled(pulls[i], 300));
    printf("\n");
    printf("Fingers lifting, the panel 340 wide, so far out, at a speed toward the middle: whether it comes back:\n");
    CGFloat lets[][2] = {{113, 200}, {114, 200}, {200, -799}, {200, -801}, {20, 801}, {20, 799}, {0, 1500}};
    for (size_t i = 0; i < sizeof lets / sizeof *lets; i++)
        printf("  %.0f out, at %.0f: %s\n", lets[i][0], lets[i][1],
               PullBrings(lets[i][0], 340, lets[i][1]) ? "yes" : "no");
    printf("Whozmove pushed into the edge, the fingers gone 0, 10, 30, 60, 150, 1000 toward it: in");
    CGFloat pushes[] = {0, 10, 30, 60, 150, 1000};
    for (size_t i = 0; i < sizeof pushes / sizeof *pushes; i++) printf(" %.1f", SideCatPushed(pushes[i]));
    printf("\n");
    printf("Which way what comes out of the folded cat goes, its glass 76 across on a screen 1440 by 875:\n");
    struct { const char *what; CGFloat x, y; } ways[] = {
        {"at the top right", 1340, 780}, {"at the top left", 20, 780}, {"at the bottom right", 1340, 20},
        {"at the bottom left", 20, 20}, {"in the middle, a little low", 682, 380},
        {"at the very top, half off", 600, 840}};
    for (size_t i = 0; i < sizeof ways / sizeof *ways; i++) {
        CatWay way = CatWayFor(NSMakeRect(ways[i].x, ways[i].y, 76, 76), room);
        printf("  %s: %s and %s, %.0f across, %.0f tall\n", ways[i].what, way.right ? "right" : "left",
               way.up ? "up" : "down", way.across, way.tall);
    }
    NSRect box = NSMakeRect(1300, 700, 102, 102);
    NSArray<NSValue *> *chats = @[[NSValue valueWithRect:NSMakeRect(950, 640, 340, 160)],
                                  [NSValue valueWithRect:NSMakeRect(950, 470, 340, 160)]];
    NSRect frame = CatRoomFrame(box, chats, 18);
    printf("The cat's square at (1300, 700) with two chats to its left, 340 by 160 each, 10 apart: the window is "
           "(%.0f, %.0f) %.0f by %.0f\n", frame.origin.x, frame.origin.y, frame.size.width, frame.size.height);
    printf("…and with none: (%.0f, %.0f) %.0f by %.0f\n", CatRoomFrame(box, @[], 18).origin.x,
           CatRoomFrame(box, @[], 18).origin.y, CatRoomFrame(box, @[], 18).size.width,
           CatRoomFrame(box, @[], 18).size.height);
    printf("A press there, 6 points round each chat taking it (else it goes through to what's under the panel):\n");
    struct { const char *what; CGFloat x, y; } presses[] = {
        {"on the first chat", 1100, 700}, {"on the second", 1000, 500}, {"between them", 1100, 635},
        {"4 left of the first", 946, 700}, {"10 left of it", 940, 700}, {"under both", 1100, 450}};
    for (size_t i = 0; i < sizeof presses / sizeof *presses; i++)
        printf("  %s: %s\n", presses[i].what,
               CatRoomTakes(NSMakePoint(presses[i].x, presses[i].y), chats, 6) ? "taken" : "goes through");
    // macOS keeps the window it turns in under the menu bar, so near the top of the screen's room it's lower than the
    // room asked for: the list stays where the panel is only when the page is placed by where the window is kept, and
    // placed by the room asked for, it would be as much lower.
    printf("Turning over, the panel 340 by 600 under the top of a screen whose room is 1440 by 875: the room the "
           "window asks for, where macOS keeps it, and the list's top-left on the screen as the turn starts, the page "
           "placed by where the window is kept, and by the room asked for:\n");
    struct { const char *what; CGFloat top; } turns[] = {
        {"16 under the top", 859}, {"at the very top", 875}, {"200 under the top", 675}};
    for (size_t i = 0; i < sizeof turns / sizeof *turns; i++) {
        NSRect panel = NSMakeRect(1084, turns[i].top - 600, 340, 600), room = TurnRoom(panel);
        NSRect window = NSOffsetRect(room, 0, MIN(0, NSMaxY(screen) - NSMaxY(room)));
        NSRect clip = NSOffsetRect(panel, -NSMinX(window), -NSMinY(window));
        // The list's top-left on the screen, in the window where it's kept, with the page placed by `by`.
        NSPoint (^listBy)(NSRect) = ^NSPoint(NSRect by) {
            NSRect page = PageFrameIn(NSMakePoint(NSMinX(panel), NSMaxY(panel)), NSHeight(panel), by, clip);
            return NSMakePoint(NSMinX(window) + NSMinX(clip) + NSMinX(page) + (NSWidth(page) - NSWidth(panel)) / 2,
                               NSMinY(window) + NSMinY(clip) + NSMinY(page) + NSHeight(panel));
        };
        NSPoint kept = listBy(window), asked = listBy(room);
        printf("  %s, the list at (%.0f, %.0f): (%.0f, %.0f) %.0f by %.0f, kept at (%.0f, %.0f); (%.0f, %.0f), "
               "(%.0f, %.0f)\n", turns[i].what, NSMinX(panel), NSMaxY(panel), NSMinX(room), NSMinY(room),
               NSWidth(room), NSHeight(room), NSMinX(window), NSMinY(window), kept.x, kept.y, asked.x, asked.y);
    }
    printf("The most the header and the list take, on screens whose room under the menu bar is so tall:\n");
    CGFloat screens[] = {600, 775, 875, 923, 945, 1080, 1164, 1415};
    for (size_t i = 0; i < sizeof screens / sizeof *screens; i++)
        printf("  %.0f: %.0f\n", screens[i], ListLimitFor(screens[i]));
    printf("How tall the open panel can grow, on a screen whose room starts 0 up, its top edge so high, with nothing "
           "hanging below it, and with a card 200 below it:\n");
    CGFloat tops[] = {929, 600, 470, 300, 200};
    for (size_t i = 0; i < sizeof tops / sizeof *tops; i++)
        printf("  %.0f: %.0f; %.0f\n", tops[i], RoomFor(tops[i], 0, 0, 0), RoomFor(tops[i], 0, 200, 0));
    printf("…on a screen whose room starts 70 up, above a Dock along its foot, its top edge at 929: %.0f; %.0f\n",
           RoomFor(929, 70, 0, 0), RoomFor(929, 70, 200, 0));
    // Dragged so low that the card's room would cut into the lines under the header, the card gives way first.
    printf("…with a card 200 below and a notice 101 tall under the header, its top edge so high (the notice whole, with "
           "the header and a row, where the screen has that much):\n");
    CGFloat lows[] = {600, 470, 300, 200};
    for (size_t i = 0; i < sizeof lows / sizeof *lows; i++)
        printf("  %.0f: %.0f\n", lows[i], RoomFor(lows[i], 0, 200, 101));
    // Folded at 741 on a 1415pt display, the cat taken to a 945pt screen: the page, told that screen's limit, asks 741.
    CGFloat there = RoomFor(929, 0, 200, 101);
    printf("Opening out of the folded panel, kept 741 tall as it folded on a screen 1415 tall, then taken to one 945 "
           "tall, its top at 929 with a card kept and a notice 101 tall: the page asking %.0f there, it opens at %.0f; "
           "had it not asked, at %.0f; and with nothing known, at %.0f\n", ListLimitFor(945) + 101,
           OpenedHeight(741, ListLimitFor(945) + 101, there), OpenedHeight(741, 0, there), OpenedHeight(0, 0, there));
    return 0;
}

// `Whozmove --print-edit-keys`: the edit each sample key does in a web view that has the keyboard, and that it does
// none in one that hasn't (EditFor), then quit. tests/keys.sh compares it with a recorded copy: a key left unmapped
// does nothing at all. Whether a view has the keyboard is DoEditKey's to say, from its window, which this doesn't run.
static int PrintEditKeys(void) {
    const NSEventModifierFlags cmd = NSEventModifierFlagCommand, shift = NSEventModifierFlagShift;
    // Each: the key's letter with what's held, and without it (bare) when that's another.
    struct { const char *what; NSString *key, *bare; NSEventModifierFlags mods; NSEventType type; BOOL typing; }
        keys[] = {
        {"⌘V", @"v", nil, cmd, NSEventTypeKeyDown, YES}, {"⌘C", @"c", nil, cmd, NSEventTypeKeyDown, YES},
        {"⌘X", @"x", nil, cmd, NSEventTypeKeyDown, YES}, {"⌘A", @"a", nil, cmd, NSEventTypeKeyDown, YES},
        {"⌘Z", @"z", nil, cmd, NSEventTypeKeyDown, YES}, {"⇧⌘Z", @"Z", @"z", cmd | shift, NSEventTypeKeyDown, YES},
        {"⌘V with Caps Lock on", @"V", nil, cmd | NSEventModifierFlagCapsLock, NSEventTypeKeyDown, YES},
        {"⌘V with fn still held (a dictation app's key)", @"v", nil, cmd | NSEventModifierFlagFunction,
         NSEventTypeKeyDown, YES},
        {"⌘V on a Russian layout (м without ⌘)", @"v", @"м", cmd, NSEventTypeKeyDown, YES},
        {"⌘V on Dvorak – QWERTY ⌘ (. without ⌘)", @"v", @".", cmd, NSEventTypeKeyDown, YES},
        {"⌘. on Dvorak (V's key on QWERTY)", @".", @".", cmd, NSEventTypeKeyDown, YES},
        {"⌘V let go", @"v", nil, cmd, NSEventTypeKeyUp, YES},
        {"⌘V, in a view without the keyboard", @"v", nil, cmd, NSEventTypeKeyDown, NO},
        {"⌘A, in a view without the keyboard", @"a", nil, cmd, NSEventTypeKeyDown, NO},
        {"⇧⌘V", @"V", @"v", cmd | shift, NSEventTypeKeyDown, YES},
        {"⌥⌘V", @"√", @"v", cmd | NSEventModifierFlagOption, NSEventTypeKeyDown, YES},
        {"⌃V", @"\x16", @"v", NSEventModifierFlagControl, NSEventTypeKeyDown, YES},
        {"v", @"v", nil, 0, NSEventTypeKeyDown, YES}, {"⌘W", @"w", nil, cmd, NSEventTypeKeyDown, YES},
        {"⌘Return", @"\r", nil, cmd, NSEventTypeKeyDown, YES}};
    printf("The edit each key does in a web view that has the keyboard:\n");
    for (size_t i = 0; i < sizeof keys / sizeof *keys; i++) {
        NSEvent *event = [NSEvent keyEventWithType:keys[i].type location:NSZeroPoint modifierFlags:keys[i].mods
                                         timestamp:0 windowNumber:0 context:nil characters:keys[i].key
                       charactersIgnoringModifiers:keys[i].bare ?: keys[i].key isARepeat:NO keyCode:0];
        SEL edit = EditFor(event, keys[i].typing);
        printf("  %s: %s\n", keys[i].what, edit ? NSStringFromSelector(edit).UTF8String : "none");
    }
    return 0;
}

// `Whozmove --print-talking <file>…`: for each JSON file, by its name, why a recording counts as talking to an agent
// (Talking's whyCounts:then:rows:), or null when it doesn't, from {recording, then, rows}: the recording process, what
// was in front as it began, and the sessions listed, each {sessionId, pid}. tests/rows.sh compares it with a recorded
// copy.
static int PrintTalking(Core *core, NSArray<NSString *> *files) {
    NSMutableDictionary *found = [NSMutableDictionary dictionary];
    for (NSString *file in files) {
        NSData *data = [NSData dataWithContentsOfFile:file] ?: NSData.data;
        NSDictionary *sample = AsRecord([NSJSONSerialization JSONObjectWithData:data options:0 error:nil]);
        NSMutableArray<Row *> *rows = [NSMutableArray array];
        for (id fields in AsList(sample[@"rows"]))
            if (AsRecord(fields)) [rows addObject:[[Row alloc] initWithFields:fields]];
        found[file.lastPathComponent.stringByDeletingPathExtension] =
            [core.talking whyCounts:AsRecord(sample[@"recording"]) ?: @{} then:AsRecord(sample[@"then"]) ?: @{}
                               rows:rows] ?: NSNull.null;
    }
    return PrintJSON(found);
}

// A window as CGWindowListCopyWindowInfo lists it, of process `pid`, at `layer`, with its alpha and its place.
static NSDictionary *SampleWindow(pid_t pid, int layer, double alpha, CGRect bounds) {
    return @{(__bridge NSString *)kCGWindowOwnerPID: @(pid), (__bridge NSString *)kCGWindowLayer: @(layer),
             (__bridge NSString *)kCGWindowAlpha: @(alpha),
             (__bridge NSString *)kCGWindowBounds: CFBridgingRelease(CGRectCreateDictionaryRepresentation(bounds))};
}

// `Whozmove --print-on-top`: for sample windows on the screen, whether a terminal's window is on top
// (FrontWindowOnTop), then quit. A press on the row of the session its tab shows leaves it be only then; otherwise
// the terminal is told to show the tab, which brings its window up. tests/rows.sh compares it with a recorded copy.
static int PrintOnTop(void) {
    const pid_t terminal = 100, other = 200, own = 300;
    const CGRect front = CGRectMake(100, 100, 800, 600), beside = CGRectMake(1000, 100, 400, 400);
    struct { const char *what; NSArray *windows; } cases[] = {
        {"alone", @[SampleWindow(terminal, 0, 1, front)]},
        {"under another app's window", @[SampleWindow(other, 0, 1, CGRectMake(200, 150, 400, 400)),
                                         SampleWindow(terminal, 0, 1, front)]},
        {"with another app's window above it, beside it", @[SampleWindow(other, 0, 1, beside),
                                                           SampleWindow(terminal, 0, 1, front)]},
        {"over another app's window", @[SampleWindow(terminal, 0, 1, front), SampleWindow(other, 0, 1, beside)]},
        {"under Whozmove's own windows", @[SampleWindow(own, 3, 1, CGRectMake(150, 150, 300, 600)),
                                           SampleWindow(own, 0, 1, CGRectMake(150, 150, 1, 1)),
                                           SampleWindow(terminal, 0, 1, front)]},
        {"under the menu bar and another app's window that floats over every app",
         @[SampleWindow(other, 24, 1, CGRectMake(0, 0, 1440, 25)),
           SampleWindow(other, 3, 1, CGRectMake(200, 150, 400, 400)), SampleWindow(terminal, 0, 1, front)]},
        {"under a window that can't be seen", @[SampleWindow(other, 0, 0, CGRectMake(0, 0, 1440, 900)),
                                                SampleWindow(terminal, 0, 1, front)]},
        {"with its own window that floats over every app on top, over another app's window",
         @[SampleWindow(terminal, 3, 1, CGRectMake(0, 25, 1440, 875)), SampleWindow(other, 0, 1, beside),
           SampleWindow(terminal, 0, 1, front)]},
        {"with only its window that floats over every app on the screen",
         @[SampleWindow(terminal, 3, 1, CGRectMake(0, 25, 1440, 875)), SampleWindow(other, 0, 1, beside)]},
        {"with no window on the screen", @[SampleWindow(other, 0, 1, beside)]},
        {"in a list macOS couldn't give", @[]}};
    for (size_t i = 0; i < sizeof cases / sizeof *cases; i++)
        printf("%s: %s\n", cases[i].what, FrontWindowOnTop(cases[i].windows, terminal, own) ? "yes" : "no");
    return 0;
}

// `Whozmove --print-other-apps`: what each way Whozmove acts on another app gives from a home that isn't your own (a
// test's), and what panel.log says: nothing is pressed, typed or sent, so a test or a print run never drives your apps.
// Each is aimed at Whozmove itself, or at no element, so nothing else would be touched even if one did act. It refuses
// your own home, where they would act. tests/rows.sh compares it with a recorded copy.
static int PrintOtherApps(void) {
    if (HomeIsYourOwn()) {
        fprintf(stderr, "--print-other-apps acts on other apps from your own home: give it a throwaway one\n");
        return 2;
    }
    // The log starts empty, in a folder of its own: made with a plain write, which any sandbox a test runs in allows.
    [NSFileManager.defaultManager createDirectoryAtPath:AppDir(nil) withIntermediateDirectories:YES attributes:nil
                                                  error:nil];
    FILE *log = fopen(AppDir(@"panel.log").fileSystemRepresentation, "w");
    if (log) fclose(log);
    pid_t own = getpid();
    OSStatus status = noErr;
    NSString *script = RunAppleScript(@"return 1");
    NSAppleEventDescriptor *sent = SendAppleEvent(own, kAECoreSuite, kAEGetData, nil, nil, 2, &status);
    printf("RunAppleScript: %s\n", script ? script.UTF8String : "nothing");
    printf("SendAppleEvent: %s, status %d\n", sent ? "an answer" : "nothing", (int)status);
    printf("AskQuietly: %s\n", AskQuietly(own, AppleEventProperty(pName, nil), 2) ? "an answer" : "nothing");
    printf("AutomationPermission: %d\n", (int)AutomationPermission(own, NO));
    // No element at all: one that acted would only be told its argument is wrong (-25201), not refused (-25211).
    printf("PressElement: %d\n", (int)PressElement(NULL, kAXRaiseAction));
    printf("SetElementAttribute: %d\n", (int)SetElementAttribute(NULL, kAXFrontmostAttribute, kCFBooleanTrue));
    // An empty event (kCGEventNull), which needs no window server to make and does nothing if posted.
    CGEventRef empty = CGEventCreate(NULL);
    printf("PostEventTo: %s\n", PostEventTo(own, empty) ? "posted" : "nothing");
    CFRelease(empty);
    NSString *logged = [NSString stringWithContentsOfFile:AppDir(@"panel.log") encoding:NSUTF8StringEncoding error:nil];
    NSString *said = @"Whozmove pressed, typed, opened and sent nothing in other apps: this run's home isn't your own";
    NSUInteger times = 0;
    for (NSString *line in [logged componentsSeparatedByString:@"\n"])
        if ([line hasSuffix:said]) times++;
    printf("panel.log says \"%s\": %lu time%s\n", said.UTF8String, (unsigned long)times, times == 1 ? "" : "s");
    return 0;
}

// `Whozmove --print-file-reads`: a file read every second (ReadJSONKept, ReadTextKept), written, rewritten and read in
// turn, so it's seen to be read again only once it has changed (its size, or only its date), never kept while it can't
// be read (caught half-written) or once it's gone; and a file's date from stat (FileModifiedAt). In a folder of the
// home in $HOME, so it refuses to run in your own. tests/rows.sh compares it with a recorded copy.
static int PrintFileReads(void) {
    if (HomeIsYourOwn()) {
        fprintf(stderr, "--print-file-reads writes files in $HOME: run it with a throwaway HOME, as tests/rows.sh "
                        "does\n");
        return 2;
    }
    NSString *folder = [Home() stringByAppendingPathComponent:@"file-reads"];
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil
                                                  error:nil];
    NSString *path = [folder stringByAppendingPathComponent:@"record.json"];
    __block double at = 1700000000;
    void (^write)(NSString *) = ^(NSString *text) {
        [text writeToFile:path atomically:NO encoding:NSUTF8StringEncoding error:nil];
        struct timeval times[2] = {{(time_t)at, 0}, {(time_t)at, 0}};
        utimes(path.fileSystemRepresentation, times);
        at += 1;
    };
    void (^say)(NSString *, id) = ^(NSString *what, id read) {
        id n = AsRecord(read)[@"n"];
        printf("%s: %s\n", what.UTF8String, n ? [n description].UTF8String : "nothing");
    };
    write(@"{\"n\": 1}");
    id first = ReadJSONKept(path);
    say(@"written", first);
    printf("read again, unchanged: %s\n", ReadJSONKept(path) == first ? "the same, not read again" : "read again");
    write(@"{\"n\": 22}");
    say(@"rewritten, a new size", ReadJSONKept(path));
    write(@"{\"n\": 33}");
    say(@"rewritten, the same size, a new date", ReadJSONKept(path));
    write(@"{\"n\": 4");
    say(@"caught half-written", ReadJSONKept(path));
    write(@"{\"n\": 44}");
    say(@"written whole", ReadJSONKept(path));
    [NSFileManager.defaultManager removeItemAtPath:path error:nil];
    say(@"gone", ReadJSONKept(path));
    write(@"ref: refs/heads/main\n");
    printf("text: %s", ReadTextKept(path).UTF8String ?: "nothing\n");
    write(@"ref: refs/heads/topic\n");
    printf("text rewritten: %s", ReadTextKept(path).UTF8String ?: "nothing\n");
    printf("its date: %.0f\n", FileModifiedAt(path));
    printf("a missing file's date: %.0f\n", FileModifiedAt([folder stringByAppendingPathComponent:@"none"]));
    [NSFileManager.defaultManager removeItemAtPath:folder error:nil];
    return 0;
}

// `Whozmove --print-sealed <step>…` runs each step in turn, as one copy of the panel would, against the switches kept
// in files in $HOME's Whozmove folder (allowed/<session>.json), sealed (app/shared/Sealed.h) under the key in the
// Keychain's stand-in file there, and says what each did, with switches of its own (Allowed's printingSwitches): one
// kept for the conversation (convA) and one for the process (procB), each saying when its module is told it went on
// or off. A step is words: `row <session> <pid>` (a sample session), `on` and `off <session> <key>` (your press),
// `ask <session> <key>` (why it's off for an ask, or "on"), `menu <session> <key>` (the mode menu's line for it, whether
// it's greyed, whether another app changed it, for the row's line, and what Turn Back On offers), `back <session>`
// (your press of Turn Back On), `leave <session>` (your press of Leave Them Off), `has <session> <key>` (whether it keeps a record, for a module's own file), `tamper <session>` (another program rewrites
// the file where it lies, its seal left on, or writes it new where there's none), `put <session>` (another program puts back the copy of its file kept in
// $HOME/kept, seal and all), `keychain <change>` (the Keychain's stand-in: `refuse`, the entry an earlier build's, so a
// change from now is refused, as a Keychain that won't take one does, and the next copy is asked about, as a build of
// another team is; `others`, readable by other apps; `stuck`, an entry that can't be cleared without asking; `locked`
// and `unlocked`; `gone`, taken away), `key` (where the key stands), `look` (the key looked at again at once, as it is
// each minute while it waits), `entries` (the names the stand-in keeps entries under) and `list` (the rows are
// listed). Each copy reads the key afresh, as Whozmove does at each start, so a run after
// the shell edited the files is a restart. It refuses your own home. tests/sealed.sh runs it.
static int PrintSealed(Core *core, NSArray<NSString *> *arguments) {
    if (HomeIsYourOwn()) {
        fprintf(stderr, "--print-sealed acts on Whozmove's folder in $HOME: give it a throwaway home folder\n");
        return 2;
    }
    [NSFileManager.defaultManager createDirectoryAtPath:AppDir(nil) withIntermediateDirectories:YES
                                             attributes:@{NSFilePosixPermissions: @0700} error:nil];
    NSMutableArray<Row *> *rows = [NSMutableArray array];
    NSMutableArray<SessionSwitch *> *standIns = [NSMutableArray array];
    for (NSArray *one in @[@[@"convA", @"Switch A", @(SwitchLastsConversation)],
                           @[@"procB", @"Switch B", @(SwitchLastsProcess)]]) {
        SessionSwitch *each = [SessionSwitch switchWithKey:one[0] title:one[1] line:@"A stand-in"
                                                     lasts:(SwitchLasts)[one[2] integerValue]];
        NSString *key = one[0];
        each.changed = ^(NSString *sessionId, BOOL on) {
            printf("told: %s %s %s\n", key.UTF8String, sessionId.UTF8String, on ? "on" : "off");
        };
        [standIns addObject:each];
    }
    core.allowed.printingSwitches = standIns;
    NSArray *keyWords = @[@"in hand", @"waiting", @"not here"];
    Row *(^rowOf)(NSString *) = ^Row *(NSString *sessionId) {
        for (Row *row in rows)
            if ([row.sessionId isEqual:sessionId]) return row;
        return nil;
    };
    // What a new key told the owners (SealedKeyCameNotification, on the main thread) has run by the next step.
    void (^settle)(void) = ^{
        [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    };
    for (NSString *step in arguments) {
        NSArray<NSString *> *w = [step componentsSeparatedByString:@" "];
        NSString *what = w[0], *sessionId = w.count > 1 ? w[1] : nil, *key = w.count > 2 ? w[2] : nil;
        Row *row = rowOf(sessionId);
        printf("> %s\n", step.UTF8String);
        if ([what isEqual:@"row"] && w.count >= 3) {
            Row *made = [[Row alloc] initWithFields:@{@"sessionId": sessionId, @"pid": @(w[2].intValue)}];
            if (row) [rows removeObject:row];
            [rows addObject:made];
        } else if (([what isEqual:@"on"] || [what isEqual:@"off"]) && row && key) {
            printf("%s\n", [core.allowed set:key for:row on:[what isEqual:@"on"]] ? what.UTF8String : "not changed");
        } else if ([what isEqual:@"ask"] && row && key) {
            printf("%s\n", ([core.allowed whyOff:key for:row] ?: @"on").UTF8String);
        } else if ([what isEqual:@"menu"] && row && key) {
            BOOL greyed = NO;
            NSString *line = [core.allowed sealLineFor:row key:key greyed:&greyed];
            NSString *back = [Allowed namesOf:[core.allowed waitingFor:row]];
            printf("line: %s; greyed: %s; row: %s; Turn Back On: %s\n", (line ?: @"its own").UTF8String,
                   greyed ? "yes" : "no", [core.allowed changedByAnotherApp:row] ? "changed by another app" : "nothing",
                   back.length ? back.UTF8String : "none");
            settle();
        } else if ([what isEqual:@"leave"] && row) {
            printf("%s\n", [core.allowed leaveOff:row] ? "left off" : "nothing to leave");
        } else if ([what isEqual:@"back"] && row) {
            NSString *why = nil;
            NSArray *brought = [core.allowed bringBack:row why:&why];
            printf("%s\n", brought.count ? [Allowed namesOf:brought].UTF8String : (why ?: @"nothing").UTF8String);
        } else if ([what isEqual:@"has"] && sessionId && key) {
            printf("%s\n", [core.allowed has:key session:sessionId] ? "a record" : "none");
        } else if ([what isEqual:@"tamper"] && sessionId) {
            // Another program changes the file where it lies: the same file, so its seal stays on it.
            NSString *path = [AppDir(@"allowed") stringByAppendingPathComponent:
                              [sessionId stringByAppendingPathExtension:@"json"]];
            NSData *forged = [@"{\"convA\":{\"at\":2},\"procB\":{\"at\":2}}" dataUsingEncoding:NSUTF8StringEncoding];
            NSFileHandle *file = [NSFileHandle fileHandleForUpdatingAtPath:path];
            [file truncateFileAtOffset:0];
            [file writeData:forged];
            [file closeFile];
            // None there: written new, as another program writing one would.
            BOOL made = !file && [forged writeToFile:path atomically:NO];
            printf("%s\n", file ? "rewritten" : made ? "written" : "no file");
        } else if ([what isEqual:@"put"] && sessionId) {
            // Another program puts back a copy of the file it kept, its seal (an extended attribute) and all.
            NSString *name = [sessionId stringByAppendingPathExtension:@"json"];
            NSString *kept = [[Home() stringByAppendingPathComponent:@"kept"] stringByAppendingPathComponent:name];
            NSString *path = [AppDir(@"allowed") stringByAppendingPathComponent:name];
            BOOL put = copyfile(kept.fileSystemRepresentation, path.fileSystemRepresentation, NULL,
                                COPYFILE_ALL | COPYFILE_UNLINK) == 0;
            printf("%s\n", put ? "put back" : "no copy kept");
        } else if ([what isEqual:@"keychain"] && sessionId) {
            // The Keychain's stand-in, changed as macOS or another program would change the real one.
            NSString *path = KeychainStandInPath(), *service = @"Whozmove: what you've allowed", *change = sessionId;
            NSMutableDictionary *all = [[NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:path]
                                         options:NSJSONReadingMutableContainers error:nil] mutableCopy];
            NSMutableArray *(^list)(NSString *) = ^NSMutableArray *(NSString *name) {
                NSMutableArray *kept = [all[name] mutableCopy] ?: [NSMutableArray array];
                all[name] = kept;
                return kept;
            };
            if ([change isEqual:@"refuse"]) {
                [list(@"asks") addObject:service];
                NSMutableDictionary *builds = [all[@"builds"] mutableCopy] ?: [NSMutableDictionary dictionary];
                builds[service] = @"an earlier build";
                all[@"builds"] = builds;
            } else if ([change isEqual:@"others"]) {
                [list(@"others") addObject:service];
            } else if ([change isEqual:@"locked"]) {
                [list(@"locked") addObject:service];
            } else if ([change isEqual:@"unlocked"]) {
                [list(@"locked") removeObject:service];
            } else if ([change isEqual:@"stuck"]) {
                // The entry under the first name can't be cleared without asking, and macOS asks to read it too.
                all[@"stuck"] = @{service: @[@"seal"]};
            } else if ([change isEqual:@"gone"]) {
                [all removeObjectForKey:service];
            }
            NSData *json = all ? [NSJSONSerialization dataWithJSONObject:all options:0 error:nil] : nil;
            printf("%s\n", [json writeToFile:path atomically:YES] ? change.UTF8String : "no stand-in");
        } else if ([what isEqual:@"key"]) {
            printf("%s\n", [keyWords[SealedKeyNow()] UTF8String]);
            settle();
        } else if ([what isEqual:@"look"]) {
            // As a minute's wait would: the key looked at again.
            SealedLookNow();
            printf("%s\n", [keyWords[SealedKeyNow()] UTF8String]);
            settle();
        } else if ([what isEqual:@"entries"]) {
            NSDictionary *all = [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:KeychainStandInPath()]
                                                                options:0 error:nil];
            NSMutableArray *names = [NSMutableArray array];
            for (NSString *service in @[@"Whozmove: what you've allowed"])
                for (NSString *account in [AsRecord(all[service]).allKeys sortedArrayUsingSelector:@selector(compare:)])
                    [names addObject:[NSString stringWithFormat:@"%@ / %@", service, account]];
            printf("%s\n", names.count ? [names componentsJoinedByString:@", "].UTF8String : "none");
        } else if ([what isEqual:@"list"]) {
            [core.allowed rowsListed:rows];
        } else {
            printf("not a step\n");
        }
        fflush(stdout);
    }
    return 0;
}

// `Whozmove --print-ticked <step>…` runs each step in turn, as one copy of the panel would, against the switches in
// ticked.json in $HOME's Whozmove folder, and says what each did, with switches of its own (Allowed's
// printingSwitches): three kept while Whozmove runs (runA, runB, runC) and two kept for a folder (keptOne, keptTwo). A
// step is words: `row <session> <pid> [member] [twice] [in=<folder>]` (a sample session: its team's lead unless it's a
// member, open in a second place if it's `twice`, working in that folder; a row named again is replaced), `block` and
// `unblock <session>` (it may not hold a switch kept for its folder, or may again), `held <session>` (which session
// each switch kept for its folder was ticked in), `askfrom <session> <key> <pid>` (why it's off for an ask from that
// process), `start` (this copy begins, reading ticked.json into what waits), `on` and `off <session> <key>` (your press
// on a switch), `count <session> <key>` (it answered for you), `list` (the rows are listed), `back <session>` (what
// Turn Back On would bring back, and why not, before the press), `bring <session>` (your press on Turn Back On), `ask
// <session> <key>` (why the switch is off), `show`, `file`, `lock` and `unlock` (Whozmove's folder can't be written, or
// can again), `quit` and `restart` (the copy ends as a Quit or a restart ends it). Without `start` nothing is written,
// as in any print run. It refuses your own home. tests/ticked.sh runs it.
static int PrintTicked(Core *core, NSArray<NSString *> *arguments) {
    if (HomeIsYourOwn()) {
        fprintf(stderr, "--print-ticked acts on Whozmove's folder in $HOME: give it a throwaway home folder\n");
        return 2;
    }
    NSFileManager *files = NSFileManager.defaultManager;
    [files createDirectoryAtPath:AppDir(nil) withIntermediateDirectories:YES
                      attributes:@{NSFilePosixPermissions: @0700} error:nil];
    NSString *ticked = AppDir(@"ticked.json");
    NSMutableArray<Row *> *rows = [NSMutableArray array];
    // The switches it tries, its own, so these rules are tried apart from any module's checks: three kept while
    // Whozmove runs and two kept for a folder, which a session `block`ed can't hold, each shown only on a lead's row.
    NSMutableSet<NSString *> *blocked = [NSMutableSet set];
    NSString *(^whyNot)(Row *) = ^NSString *(Row *row) {
        if (row.pid <= 0) return @"The session isn't running";
        if (row.alsoOpen.count) return @"Open in more than one place";
        if ([blocked containsObject:row.sessionId ?: @""]) return @"Another session runs in its folder";
        return nil;
    };
    NSMutableArray<SessionSwitch *> *standIns = [NSMutableArray array];
    for (NSArray<NSString *> *one in @[@[@"runA", @"Switch A"], @[@"runB", @"Switch B"], @[@"runC", @"Switch C"],
                                       @[@"keptOne", @"Kept One"], @[@"keptTwo", @"Kept Two"]]) {
        BOOL kept = [one[0] hasPrefix:@"kept"];
        SessionSwitch *each = [SessionSwitch switchWithKey:one[0] title:one[1] line:@"A stand-in"
                                                     lasts:kept ? SwitchLastsWorkspace : SwitchLastsWhileRunning];
        each.shown = ^BOOL(Row *row) { return [row.team[@"role"] isEqual:@"lead"]; };
        each.hiddenSays = @"this session isn't its team's lead";
        each.whyNot = whyNot;
        if (kept) each.workspace = ^NSString *(Row *row) { return row.cwd.length ? row.cwd : nil; };
        [standIns addObject:each];
    }
    core.allowed.printingSwitches = standIns;
    Row *(^rowOf)(NSString *) = ^Row *(NSString *sessionId) {
        for (Row *row in rows)
            if ([row.sessionId isEqual:sessionId]) return row;
        return nil;
    };
    for (NSString *step in arguments) {
        NSArray<NSString *> *w = [step componentsSeparatedByString:@" "];
        NSString *what = w[0], *sessionId = w.count > 1 ? w[1] : nil, *key = w.count > 2 ? w[2] : nil;
        Row *row = rowOf(sessionId);
        printf("> %s\n", step.UTF8String);
        if ([what isEqual:@"row"] && w.count >= 3) {
            Row *made = [[Row alloc] initWithFields:@{@"sessionId": sessionId, @"pid": @(w[2].intValue)}];
            made.team = @{@"role": [w containsObject:@"member"] ? @"member" : @"lead"};
            if ([w containsObject:@"twice"]) made.alsoOpen = @[@{@"entrypoint": @"cli"}];
            for (NSString *word in w)
                if ([word hasPrefix:@"in="]) made.cwd = [word substringFromIndex:3];
            Row *was = rowOf(sessionId);
            if (was) [rows removeObject:was];
            [rows addObject:made];
        } else if (([what isEqual:@"block"] || [what isEqual:@"unblock"]) && sessionId) {
            if ([what isEqual:@"block"]) [blocked addObject:sessionId];
            else [blocked removeObject:sessionId];
        } else if ([what isEqual:@"held"] && row) {
            for (SessionSwitch *each in core.allowed.switches) {
                NSDictionary *ticked = [core.allowed tickedIn:each.key for:row];
                if (ticked) printf("%s: ticked in %s\n", each.key.UTF8String, [ticked[@"session"] UTF8String]);
            }
        } else if ([what isEqual:@"start"]) {
            printf("waiting: %ld\n", (long)[core.allowed keepTickedAt:ticked]);
        } else if (([what isEqual:@"on"] || [what isEqual:@"off"]) && row && key) {
            printf("%s\n", [core.allowed set:key for:row on:[what isEqual:@"on"]] ? what.UTF8String : "not changed");
        } else if ([what isEqual:@"count"] && key) {
            [core.allowed countUp:key session:sessionId];
        } else if ([what isEqual:@"list"]) {
            [core.allowed rowsListed:rows];
        } else if ([what isEqual:@"bring"] && row) {
            NSString *why = nil;
            NSArray<SessionSwitch *> *brought = [core.allowed bringBack:row why:&why];
            if (!brought.count) printf("refused: %s\n", why.UTF8String);
            for (SessionSwitch *each in brought)
                printf("on: %s, %ld\n", each.title.UTF8String, (long)[core.allowed count:each.key session:sessionId]);
        } else if ([what isEqual:@"leave"] && row) {
            printf("%s\n", [core.allowed leaveOff:row] ? "left off" : "nothing to leave");
        } else if ([what isEqual:@"back"] && row) {
            // What Turn Back On would say before the press: what waits, what one press brings back, and why not.
            NSArray<SessionSwitch *> *waiting = [core.allowed waitingFor:row];
            NSString *why = nil;
            NSArray<SessionSwitch *> *able = [core.allowed bringableFor:row among:waiting why:&why];
            NSMutableArray<NSString *> *keys = [NSMutableArray array];
            for (SessionSwitch *each in able) [keys addObject:each.key];
            printf("waiting %lu, brings back [%s], why: %s\n", (unsigned long)waiting.count,
                   [keys componentsJoinedByString:@" "].UTF8String, (why ?: @"none").UTF8String);
        } else if ([what isEqual:@"askfrom"] && row && key && w.count > 3) {
            printf("%s\n", ([core.allowed whyOff:key for:row from:w[3].intValue] ?: @"on").UTF8String);
        } else if ([what isEqual:@"ask"] && row && key) {
            printf("%s\n", ([core.allowed whyOff:key for:row] ?: @"on").UTF8String);
        } else if ([what isEqual:@"show"]) {
            NSDictionary *written = AsRecord(ReadJSON(ticked)) ?: @{};
            for (Row *each in rows) {
                NSMutableArray *on = [NSMutableArray array], *waiting = [NSMutableArray array];
                for (SessionSwitch *one in core.allowed.switches)
                    if ([core.allowed isOn:one.key for:each])
                        [on addObject:[NSString stringWithFormat:@"%@ %ld", one.key,
                                       (long)[core.allowed count:one.key session:each.sessionId]]];
                // A waiting switch's count is the file's: it is only in the file until it is brought back.
                NSDictionary *records = AsRecord(written[each.sessionId]);
                NSArray<SessionSwitch *> *offered = [core.allowed waitingFor:each];
                for (SessionSwitch *one in offered)
                    [waiting addObject:[NSString stringWithFormat:@"%@ %ld", one.key,
                                        (long)AsNumber(AsRecord(records[one.key])[@"count"]).integerValue]];
                NSString *item = offered.count ? [@", item: Turn Back On " stringByAppendingString:
                                                  [Allowed namesOf:offered]] : @"";
                // Kept for its folder but off for it now: the menu's dash, which stops keeping it.
                NSMutableArray *keptOff = [NSMutableArray array];
                for (SessionSwitch *one in core.allowed.switches)
                    if ([core.allowed keptFolder:one.key for:each] && ![core.allowed isOn:one.key for:each])
                        [keptOff addObject:one.key];
                NSString *kept = keptOff.count ? [NSString stringWithFormat:@", kept but off [%@]",
                                                  [keptOff componentsJoinedByString:@", "]] : @"";
                printf("%s: on [%s], waiting [%s]%s%s\n", each.sessionId.UTF8String,
                       [on componentsJoinedByString:@", "].UTF8String,
                       [waiting componentsJoinedByString:@", "].UTF8String, item.UTF8String, kept.UTF8String);
            }
        } else if ([what isEqual:@"file"]) {
            printf("ticked.json: %s\n", [files fileExistsAtPath:ticked] ? "there" : "gone");
            NSDictionary *attributes = [files attributesOfItemAtPath:ticked error:nil];
            if (attributes) printf("mode: %o\n", (unsigned)(attributes.filePosixPermissions & 0777));
        } else if ([what isEqual:@"lock"] || [what isEqual:@"unlock"]) {
            [files setAttributes:@{NSFilePosixPermissions: [what isEqual:@"lock"] ? @0500 : @0700}
                    ofItemAtPath:AppDir(nil) error:nil];
        } else if ([what isEqual:@"quit"] || [what isEqual:@"restart"]) {
            [core.allowed endRun:[what isEqual:@"restart"]];
        } else {
            fprintf(stderr, "no such step: %s\n", step.UTF8String);
            return 2;
        }
    }
    return 0;
}

// What a program started as `--print-started-as child <pid>` says of itself: "the panel's" when macOS counts the same
// process responsible for it as for the print run that started it (`pid`, that one), so it runs with the permissions
// given to the panel; "Whozmove Helper's" when that's the helper it started through, so it runs with the folders
// allowed the helper; else "its own".
static int PrintStartedAsChild(NSArray<NSString *> *arguments) {
    pid_t panels = arguments.count > 1 ? (pid_t)arguments[1].intValue : 0;
    pid_t its = ProcessResponsibleFor(getpid());
    const char *whose = !panels || !its ? "macOS doesn't say" : its == panels ? "the panel's"
        : [ProcessPath(its).lastPathComponent isEqualToString:@"Whozmove Helper"] ? "Whozmove Helper's" : "its own";
    printf("%s\n", whose);
    return 0;
}

// `Whozmove --print-started-as sockets`: the helper's copy, started by this app itself (so the program at the other end
// is Whozmove, and its parent), runs a program only when its descriptor 3 is a socket pair, the one Whozmove makes for
// each start: never a connection to a socket this app listens on (as a program it started could make to hook.sock),
// nor the end this app's listener accepted (as a program listening where this app connects would hold). Each asks it to
// make a file, and says whether the file is there. In the home in $HOME; tests/rows.sh checks it.
static int PrintStartedAsSockets(void) {
    // Named from inside the home, as a socket's path can't be longer than 103 bytes.
    NSString *made = [Home() stringByAppendingPathComponent:@"print-started-as-ran"];
    if (chdir(Home().fileSystemRepresentation) != 0) {
        printf("couldn't go into the home (%s)\n", strerror(errno));
        return 0;
    }
    struct sockaddr_un address = {.sun_family = AF_UNIX, .sun_path = "listening.sock"};
    unlink(address.sun_path);
    int listener = socket(AF_UNIX, SOCK_STREAM, 0);
    if (listener < 0 || bind(listener, (struct sockaddr *)&address, sizeof address) != 0 || listen(listener, 2) != 0) {
        printf("couldn't listen on a socket (%s)\n", strerror(errno));
        return 0;
    }
    void (^ask)(NSString *, int) = ^(NSString *how, int report) {
        [NSFileManager.defaultManager removeItemAtPath:made error:nil];
        int ended = HelperEndsWith(report, @[@"/usr/bin/touch", made]);
        BOOL ran = [NSFileManager.defaultManager fileExistsAtPath:made];
        printf("%s: %d, %s\n", how.UTF8String, ended, ran ? "and it ran it" : "and nothing ran");
    };
    int connected = socket(AF_UNIX, SOCK_STREAM, 0);
    int accepted = connected >= 0 && connect(connected, (struct sockaddr *)&address, sizeof address) == 0
        ? accept(listener, NULL, NULL) : -1;
    if (accepted < 0) {
        printf("couldn't connect to it (%s)\n", strerror(errno));
        return 0;
    }
    ask(@"a connection to a socket Whozmove listens on", connected);
    ask(@"the end Whozmove's listener accepted", accepted);
    int pair[2];
    if (socketpair(AF_UNIX, SOCK_STREAM, 0, pair) == 0) {
        ask(@"a socket pair Whozmove made", pair[1]);
        close(pair[0]);
        close(pair[1]);
    }
    close(connected);
    close(accepted);
    close(listener);
    unlink(address.sun_path);
    [NSFileManager.defaultManager removeItemAtPath:made error:nil];
    return 0;
}

// `Whozmove --print-started-as`: starts this program again as `--print-started-as child` through each of the ways the
// app starts programs (Processes.h), through /bin/sh as the program it starts, and as a filter git status runs in a
// checkout of its own (a repo's filter.NAME.clean), and prints what each says of itself (PrintStartedAsChild): each is
// Whozmove Helper's, but the one started keeping the panel's permissions, which is the panel's. In a folder of the
// home in $HOME, so it refuses to run in your own. tests/rows.sh compares it with a recorded copy.
static int PrintStartedAs(NSArray<NSString *> *arguments) {
    if (arguments.firstObject && [arguments.firstObject isEqual:@"child"]) return PrintStartedAsChild(arguments);
    if (HomeIsYourOwn()) {
        fprintf(stderr, "--print-started-as writes files in $HOME: run it with a throwaway HOME, as tests/rows.sh "
                        "does\n");
        return 2;
    }
    if (arguments.firstObject && [arguments.firstObject isEqual:@"sockets"]) return PrintStartedAsSockets();
    pid_t panels = ProcessResponsibleFor(getpid());
    if (!panels) {
        printf("macOS doesn't say which process a program runs as\n");
        return 0;
    }
    NSString *me = ProcessPath(getpid());
    NSArray *child = @[@"--print-started-as", @"child", @(panels).stringValue];
    NSString *(^said)(NSData *) = ^NSString *(NSData *out) {
        NSString *text = [[NSString alloc] initWithData:out ?: NSData.data encoding:NSUTF8StringEncoding];
        text = [text stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        return text.length ? text : @"(nothing)";
    };
    void (^print)(NSString *, NSString *) = ^(NSString *how, NSString *answer) {
        printf("%s: %s\n", how.UTF8String, answer.UTF8String);
    };
    print(@"RunTool", said(RunTool(me, child, nil)[@"out"]));
    print(@"RunBriefly", said(RunBriefly(me, child, nil, 10, 4096, NO)[@"out"]));
    __block NSData *answer = nil;
    RunConversation(me, child, nil, nil, NSData.data, ^BOOL(NSData *line) {
        answer = line;
        return YES;
    }, 10, nil);
    print(@"RunConversation", said(answer));
    for (int keeps = 0; keeps < 2; keeps++) {
        __block NSData *fed = nil;
        RunFeeding(me, child, nil, ^NSData * { return nil; }, ^(NSData *line) { fed = line; }, 10, NO, keeps);
        print(keeps ? @"RunFeeding, keeping the panel's permissions" : @"RunFeeding", said(fed));
    }
    NSString *folder = [Home() stringByAppendingPathComponent:@"print-started-as"];
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil
                                                  error:nil];
    NSString *log = [folder stringByAppendingPathComponent:@"detached.txt"];
    dispatch_semaphore_t ended = dispatch_semaphore_create(0);
    pid_t detached = SpawnDetached(me, child, nil, log, ^{ dispatch_semaphore_signal(ended); });
    BOOL done = detached && !dispatch_semaphore_wait(ended, dispatch_time(DISPATCH_TIME_NOW, 10 * NSEC_PER_SEC));
    print(@"SpawnDetached", done ? said([NSData dataWithContentsOfFile:log]) : @"(didn't end)");
    print(@"started by /bin/sh", said(RunBriefly(@"/bin/sh", @[@"-c", @"\"$0\" --print-started-as child \"$1\"", me,
                                                               @(panels).stringValue], nil, 10, 4096, NO)[@"out"]));
    // A checkout whose own settings name a clean filter: git status runs it on a file whose date has changed since
    // git last looked, to tell whether its contents have. The filter writes what it says to a file, and passes the
    // contents through unchanged, as a filter must.
    NSString *repo = [folder stringByAppendingPathComponent:@"checkout"];
    NSString *filtered = [folder stringByAppendingPathComponent:@"filter.txt"];
    [NSFileManager.defaultManager createDirectoryAtPath:repo withIntermediateDirectories:YES attributes:nil error:nil];
    NSString *file = [repo stringByAppendingPathComponent:@"notes.txt"];
    [@"* filter=x\n" writeToFile:[repo stringByAppendingPathComponent:@".gitattributes"] atomically:YES
                        encoding:NSUTF8StringEncoding error:nil];
    [@"made up\n" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:nil];
    NSString *filter = [NSString stringWithFormat:@"'%@' --print-started-as child %d > '%@'; cat", me, panels,
                                                  filtered];
    BOOL ready = [RunGit(@[@"-C", repo, @"init", @"-q"])[@"status"] intValue] == 0
        && [RunGit(@[@"-C", repo, @"config", @"filter.x.clean", filter])[@"status"] intValue] == 0
        && [RunGit(@[@"-C", repo, @"add", @"notes.txt"])[@"status"] intValue] == 0;
    [NSFileManager.defaultManager removeItemAtPath:filtered error:nil];
    struct timeval later[2] = {{1700000000, 0}, {1700000000, 0}};
    utimes(file.fileSystemRepresentation, later);
    BOOL looked = ready && [RunGit(@[@"-C", repo, @"status", @"--porcelain"])[@"status"] intValue] == 0;
    print(@"a checkout's filter, as git status runs it",
          looked ? said([NSData dataWithContentsOfFile:filtered]) : @"(git didn't run)");
    return 0;
}

// Stands in for a web view and the page it shows: it only notes what it's asked to load, and starts nothing of
// WebKit's. Each load takes `takes` seconds, but for the first `drops`, which end at once with nothing said.
@interface NotingView : NSObject
@property (assign) NSTimeInterval takes;
@property (assign) int drops, loads;
@property (assign, getter=isLoading) BOOL loading;  // named as WKWebView's is
@property (assign) BOOL ready;
@end

@implementation NotingView
- (WKNavigation *)loadFileURL:(NSURL *)page allowingReadAccessToURL:(NSURL *)folder {
    int load = ++self.loads;
    if (load <= self.drops) return nil;
    self.loading = YES;
    [NSTimer scheduledTimerWithTimeInterval:self.takes repeats:NO block:^(NSTimer *timer) {
        if (!self.loading || self.loads != load) return;
        self.loading = NO;
        self.ready = YES;
    }];
    return nil;
}

- (void)load:(NSURL *)page {
    self.ready = NO;
    __weak typeof(self) weakSelf = self;
    LoadOwnPage((WKWebView *)self, page, page.URLByDeletingLastPathComponent, ^{ return weakSelf.ready; });
}

// Reload, as WebKit takes one: what was loading ends with nothing said, and the page is asked where it goes.
- (void)reload:(NSURL *)page {
    self.loading = NO;
    if (OwnPageMoveFor(page, page, WKNavigationTypeReload) == OwnPageLoadsAgain) [self load:page];
}
@end

// `drops`: what loads that end without their page come to (LoadOwnPage), all at once, and OwnPageNextFor's cases.
static int PrintDroppedLoads(NSURL *page) {
    NotingView *reload = [NotingView new], *twice = [NotingView new], *slow = [NotingView new], *never = [NotingView new];
    twice.drops = 2;
    slow.takes = 2.5;
    never.drops = 5;
    for (NotingView *view in @[reload, twice, slow, never]) [view load:page];
    [reload reload:page];
    [reload reload:page];
    void (^wait)(NSTimeInterval) = ^(NSTimeInterval seconds) {
        [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:seconds]];
    };
    void (^print)(const char *, NotingView *) = ^(const char *what, NotingView *view) {
        printf("%s: %s after %d load%s\n", what, view.ready ? "there" : "not there", view.loads,
               view.loads == 1 ? "" : "s");
    };
    wait(7);
    print("Reload picked twice just as it begins", reload);
    print("dropped twice", twice);
    print("slow", slow);
    print("dropped every time", never);
    [never reload:page];
    wait(0.5);
    print("Reload picked then", never);
    const char *says[] = {[OwnPageIsThere] = "nothing more", [OwnPageOnItsWay] = "it looks again",
                          [OwnPageTriesAgain] = "it loads again", [OwnPageGivesUp] = "it stops"};
    struct { const char *what; BOOL ready, loading; int loads; } cases[] = {
        {"there", YES, NO, 1}, {"there, and loading", YES, YES, 1}, {"there at the last load", YES, NO, 5},
        {"loading", NO, YES, 1}, {"loading for the last time", NO, YES, 5}, {"not there", NO, NO, 1},
        {"not there after four", NO, NO, 4}, {"not there after five", NO, NO, 5}};
    for (size_t i = 0; i < sizeof cases / sizeof *cases; i++)
        printf("%s: %s\n", cases[i].what, says[OwnPageNextFor(cases[i].ready, cases[i].loading, cases[i].loads)]);
    return 0;
}

// `Whozmove --print-own-files`: whether the app this is, as it is on disk now, is as it was signed (WhyOwnFilesChanged);
// with `at <app>…`, whether each of those is, by its name (WhyNotAsSigned), and whether it would pass as another
// signer's, reading them and starting none; with `load`, it says "ready", waits for a line to read, then says what two
// of its pages asked for at once come to (LoadOwnPage), which can take ten seconds; with `drops`, what loads that
// end without their page come to; with `moves`, where a page goes as each kind of load is asked for (OwnPageMoveFor);
// with `words`, what it says when it was changed, or moved. It shows nothing and writes only a line in $HOME's
// panel.log, so it refuses your own home. tests/own-files.sh runs it.
static int PrintOwnFiles(NSArray<NSString *> *arguments) {
    if (HomeIsYourOwn()) {
        fprintf(stderr, "--print-own-files writes in Whozmove's folder in $HOME: give it a throwaway home folder\n");
        return 2;
    }
    if ([arguments.firstObject isEqual:@"words"]) {
        for (NSNumber *gone in @[@NO, @YES])
            printf("%s: %s\n", gone.boolValue ? "moved" : "changed",
                   [[FilesChangedWords(gone.boolValue) componentsJoinedByString:@" / "]
                       stringByAppendingString:@" [Quit]"].UTF8String);
        return 0;
    }
    if ([arguments.firstObject isEqual:@"moves"]) {
        NSURL *page = [NSURL fileURLWithPath:@"/sample/panel/panel.html"];
        struct { const char *what; NSURL *url; WKNavigationType type; } asked[] = {
            {"its own load", page, WKNavigationTypeOther},
            {"Reload", page, WKNavigationTypeReload},
            {"back to it", page, WKNavigationTypeBackForward},
            {"a link to it", page, WKNavigationTypeLinkActivated},
            {"another file", [NSURL fileURLWithPath:@"/sample/panel/other.html"], WKNavigationTypeOther},
            {"a file of its name elsewhere, by Reload", [NSURL fileURLWithPath:@"/other/panel.html"],
             WKNavigationTypeReload},
            {"a link to a site", [NSURL URLWithString:@"https://example.com/panel.html"], WKNavigationTypeLinkActivated}};
        const char *moves[] = {[OwnPageElsewhere] = "stays", [OwnPageGoes] = "goes",
                               [OwnPageLoadsAgain] = "stays, and loads again, checked"};
        for (size_t i = 0; i < sizeof asked / sizeof *asked; i++)
            printf("%s: it %s\n", asked[i].what, moves[OwnPageMoveFor(asked[i].url, page, asked[i].type)]);
        return 0;
    }
    if ([arguments.firstObject isEqual:@"at"]) {
        for (NSUInteger i = 1; i < arguments.count; i++) {
            NSString *app = arguments[i];
            NSString *another = SignerRequirement(@{@"valid": @YES, @"developerID": @YES, @"team": @"A1B2C3D4E5",
                                                    @"identifier": @"com.whozmove.sample"});
            printf("%s: %s; as another signer's: %s\n", app.lastPathComponent.stringByDeletingPathExtension.UTF8String,
                   (WhyNotAsSigned(app, nil) ?: @"as it was signed").UTF8String,
                   WhyNotAsSigned(app, another) ? "no" : "yes");
        }
        return 0;
    }
    if (!arguments.count) {
        printf("%s\n", (WhyOwnFilesChanged() ?: @"as it was signed").UTF8String);
        return 0;
    }
    NSURL *page = [NSBundle.mainBundle.resourceURL URLByAppendingPathComponent:@"panel/panel.html"];
    if ([arguments.firstObject isEqual:@"drops"]) return PrintDroppedLoads(page);
    printf("ready\n");
    fflush(stdout);
    getchar();
    __block int told = 0;
    [NSNotificationCenter.defaultCenter addObserverForName:OwnFilesChanged object:nil queue:nil
                                                usingBlock:^(NSNotification *note) { told++; }];
    NSArray<NotingView *> *views = @[[NotingView new], [NotingView new]];
    for (NotingView *view in views) [view load:page];
    BOOL atOnce = views[0].loads && views[1].loads;
    NSDate *until = [NSDate dateWithTimeIntervalSinceNow:30];
    while (!(views[0].loads && views[1].loads) && !told && until.timeIntervalSinceNow > 0)
        [NSRunLoop.mainRunLoop runMode:NSDefaultRunLoopMode beforeDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    // Long enough for the other page's last look.
    [NSRunLoop.mainRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.5]];
    int loaded = views[0].ready + views[1].ready;
    printf("%d of 2 pages loaded%s, said %d time%s%s%s\n", loaded,
           !loaded ? "" : atOnce ? " at once" : " once it was whole again", told, told == 1 ? "" : "s",
           told ? ": " : "", told ? FilesChangedWords(OpenedFromIsGone())[0].UTF8String : "");
    return 0;
}

// `Whozmove --print-tool-limit`: a tool that never stops writing (yes), run as git is (RunToolWithin) with a twentieth
// of a second, is stopped in time however fast its output comes; so little time keeps what it writes meanwhile small.
// tests/rows.sh checks it.
static int PrintToolLimit(void) {
    NSDate *started = NSDate.date;
    NSDictionary *ran = RunToolWithin(@"/usr/bin/yes", @[], nil, nil, 0.05);
    NSTimeInterval took = -started.timeIntervalSinceNow;
    printf("a tool that never stops writing, given a twentieth of a second: %s\n",
           !ran ? "didn't start" : took < 5 && [ran[@"status"] intValue] != 0 && [ran[@"timedOut"] boolValue]
               ? "stopped in time" : "not stopped");
    return 0;
}

// `Whozmove --print-git-folder-named <dir> <file>…`: the git folder each sample .git file names (GitFolderNamed), as
// if it were in <dir>, by the file's name, or that it names none; nothing it names is looked at. tests/rows.sh checks
// it.
static int PrintGitFolderNamed(NSArray<NSString *> *arguments) {
    NSString *dir = arguments.firstObject ?: @"";
    for (NSUInteger i = 1; i < arguments.count; i++) {
        NSString *text = [NSString stringWithContentsOfFile:arguments[i] encoding:NSUTF8StringEncoding error:nil];
        printf("%s: %s\n", arguments[i].lastPathComponent.UTF8String,
               (GitFolderNamed(text, dir) ?: @"names none").UTF8String);
    }
    return 0;
}

// `Whozmove --print-read-due`: whether the rows are read at a second's beat (RowsReadDue), for each case: something
// said they may have changed, a session working, an app that says which session it shows in use, a folder that can't
// be watched, or the time since the last read, and none of them. tests/rows.sh compares it with a recorded copy.
static int PrintReadDue(void) {
    struct { const char *what; NSTimeInterval since; BOOL signalled, working, inUse, unwatched; } cases[] = {
        {"nothing, 1s after the last read", 1, NO, NO, NO, NO},
        {"nothing, 4s after", 4, NO, NO, NO, NO},
        {"nothing, 4.6s after (the beat's give)", 4.6, NO, NO, NO, NO},
        {"nothing, 5s after", 5, NO, NO, NO, NO},
        {"nothing, a minute after (the Mac woke)", 60, NO, NO, NO, NO},
        {"nothing, the clock set back", -30, NO, NO, NO, NO},
        {"a folder changed, or a module asked, 1s after", 1, YES, NO, NO, NO},
        {"a session working", 1, NO, YES, NO, NO},
        {"one waiting on you (not working)", 1, NO, NO, NO, NO},
        {"a key or click with a terminal in front", 1, NO, NO, YES, NO},
        {"a key or click with another app in front", 1, NO, NO, NO, NO},
        {"a folder that can't be watched", 1, NO, NO, NO, YES},
    };
    printf("Read again after %.0fs at most while nothing calls for it.\n", kRowsIdleEvery);
    for (size_t i = 0; i < sizeof cases / sizeof cases[0]; i++)
        printf("%s: %s\n", cases[i].what,
               RowsReadDue(cases[i].since, cases[i].signalled, cases[i].working, cases[i].inUse, cases[i].unwatched)
                   ? "read" : "clocks only");
    // The moments asked for (readAt:), as RowsMoments keeps them, and whether one has come at 70.
    struct { const char *what; NSArray<NSNumber *> *kept; NSTimeInterval asked, readFrom; } moments[] = {
        {"none kept, 100 asked for", @[], 100, 0},
        {"100 kept, 60 asked for", @[@100], 60, 0},
        {"60 kept, 100 asked for", @[@60], 100, 0},
        {"60 kept, 60 asked for again", @[@60], 60, 0},
        {"60 and 100 kept, a read begun at 65", @[@60, @100], 0, 65},
        {"60 kept, a read begun at 60", @[@60], 0, 60},
        {"100 kept, a read begun at 65, 50 asked for", @[@100], 50, 65},
        {"none", @[], 0, 0}};
    for (size_t i = 0; i < sizeof moments / sizeof moments[0]; i++) {
        NSArray<NSNumber *> *kept = RowsMoments(moments[i].kept, moments[i].asked, moments[i].readFrom);
        printf("moments, %s: %s, %s at 70\n", moments[i].what,
               kept.count ? [[kept valueForKey:@"stringValue"] componentsJoinedByString:@" and "].UTF8String : "none",
               RowsMomentCame(kept, 70) ? "read" : "not read");
    }
    return 0;
}

// `Whozmove --print-tools-asks`: what each sample result of asking xcode-select comes to (DeveloperToolsAnswerFrom):
// couldn't ask, no developer tools, or a git found; how long to wait before asking again after 0 to 8 asks in a row
// that couldn't ask (DeveloperToolsAskAgainAfter); and, on a made-up clock with no waiting, when the asks come as
// DeveloperToolsGit decides them (DeveloperToolsAskDue, DeveloperToolsFailuresAfter): for a Mac whose first ask
// couldn't run, one whose asks couldn't until macOS said none are installed, and a helper that never answers. The
// sample folders are in $HOME, so it refuses to run in your own. tests/rows.sh compares it with a recorded copy.
static int PrintToolsAsks(void) {
    if (HomeIsYourOwn()) {
        fprintf(stderr, "--print-tools-asks writes files in $HOME: run it with a throwaway HOME, as tests/rows.sh "
                        "does\n");
        return 2;
    }
    NSFileManager *files = NSFileManager.defaultManager;
    NSString *bare = [Home() stringByAppendingPathComponent:@"tools-asks/bare"];
    NSString *installed = [Home() stringByAppendingPathComponent:@"tools-asks/installed"];
    NSString *git = [installed stringByAppendingPathComponent:@"usr/bin/git"];
    [files createDirectoryAtPath:bare withIntermediateDirectories:YES attributes:nil error:nil];
    [files createDirectoryAtPath:git.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil
                           error:nil];
    [@"#!/bin/sh\n" writeToFile:git atomically:NO encoding:NSUTF8StringEncoding error:nil];
    [files setAttributes:@{NSFilePosixPermissions: @0755} ofItemAtPath:git error:nil];
    NSData *(^said)(NSString *) = ^NSData *(NSString *text) {
        return [[text stringByAppendingString:@"\n"] dataUsingEncoding:NSUTF8StringEncoding];
    };
    struct { const char *what; NSDictionary *run; } samples[] = {
        {"the run couldn't start", nil},
        {"the run said nothing in time", @{@"status": @137, @"out": NSData.data, @"timedOut": @YES}},
        {"it was stopped by a signal (status 137)", @{@"status": @137, @"out": NSData.data, @"timedOut": @NO}},
        {"Whozmove Helper lost track of it (status 127)", @{@"status": @127, @"out": NSData.data, @"timedOut": @NO}},
        {"it exited with status 2 and no output", @{@"status": @2, @"out": NSData.data, @"timedOut": @NO}},
        {"it named a folder that isn't absolute", @{@"status": @0, @"out": said(@"Developer"), @"timedOut": @NO}},
        {"it named a folder with no git", @{@"status": @0, @"out": said(bare), @"timedOut": @NO}},
        {"it named a folder with a git", @{@"status": @0, @"out": said(installed), @"timedOut": @NO}},
    };
    static const char *const words[] = {"couldn't ask", "no developer tools", "found its git"};
    for (size_t i = 0; i < sizeof samples / sizeof samples[0]; i++) {
        ToolsAnswer answer = DeveloperToolsAnswerFrom(samples[i].run, NULL);
        printf("%s: %s\n", samples[i].what, words[answer]);
    }
    for (NSInteger failures = 0; failures <= 8; failures++)
        printf("asked again after %ld ask%s in a row that couldn't ask: %.0fs\n", (long)failures,
               failures == 1 ? "" : "s", DeveloperToolsAskAgainAfter(failures));
    // When the asks come, second by second, as DeveloperToolsGit decides them (DeveloperToolsAskDue, and
    // DeveloperToolsFailuresAfter for the count), each coming to the next of `answers`, the last one repeating.
    void (^asks)(const char *, NSArray<NSNumber *> *, NSInteger) = ^(const char *what, NSArray<NSNumber *> *answers,
                                                                    NSInteger count) {
        NSMutableArray<NSString *> *said = [NSMutableArray array];
        NSTimeInterval start = 1000, askedAt = 0;  // the Mac's uptime, never 0 once it runs
        NSInteger failures = 0;
        for (NSTimeInterval now = start; said.count < (NSUInteger)count; now++) {
            if (!DeveloperToolsAskDue(askedAt, now, failures)) continue;
            askedAt = now;
            ToolsAnswer answer = (ToolsAnswer)answers[MIN(said.count, answers.count - 1)].integerValue;
            failures = DeveloperToolsFailuresAfter(failures, answer);
            [said addObject:[NSString stringWithFormat:@"%.0fs %s", now - start, words[answer]]];
        }
        printf("%s: %s\n", what, [said componentsJoinedByString:@", "].UTF8String);
    };
    asks("a first ask that couldn't run, then the tools found", @[@(ToolsAnswerNotAsked), @(ToolsAnswerFound)], 2);
    asks("three that couldn't, then none installed, which holds", @[@(ToolsAnswerNotAsked), @(ToolsAnswerNotAsked),
                                                                     @(ToolsAnswerNotAsked), @(ToolsAnswerNone)], 6);
    asks("a helper that never answers", @[@(ToolsAnswerNotAsked)], 8);
    return 0;
}

// `Whozmove --print-press-reads FILE`: whether each press in FILE reads the rows at once, at the next second or not
// at all, as with nothing at work they're otherwise read only every few seconds (RowsReadDue). FILE has a press a line,
// as JSON: what it is (`what`), and the message's `type` and fields (`message`), as the page sends it; the test names
// them, so the core only routes and counts. Each is for a session that isn't listed, so it changes nothing; the rows
// count what's asked of them, as a print run has no page to read them for. tests/rows.sh checks it.
static int PrintPressReads(Core *core, NSArray<NSString *> *arguments) {
    NSString *text = arguments.count == 1 ? [NSString stringWithContentsOfFile:arguments[0]
                                                                      encoding:NSUTF8StringEncoding error:nil] : nil;
    if (!text) return 2;
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        if (!line.length) continue;
        NSData *data = [line dataUsingEncoding:NSUTF8StringEncoding];
        NSDictionary *press = AsRecord([NSJSONSerialization JSONObjectWithData:data options:0 error:nil]);
        NSString *what = AsText(press[@"what"]), *type = AsText(press[@"type"]);
        NSDictionary *message = AsRecord(press[@"message"]);
        if (!what || !type || !message) {
            printf("not a press: %s\n", line.UTF8String);
            continue;
        }
        NSUInteger now = core.rows.refreshesAsked, soon = core.rows.readsSoonAsked;
        BOOL routed = [core.modules route:type message:message];
        printf("%s: %s\n", what.UTF8String,
               !routed ? "no module takes it"
               : core.rows.refreshesAsked > now ? "the rows read at once"
               : core.rows.readsSoonAsked > soon ? "the rows read at the next second"
               : "not read for it");
    }
    return 0;
}

// `Whozmove --print-folder-watch`: which watched folders an event macOS tells reaches (FoldersReached), one in a folder,
// in one inside it, beside it, about a folder as a whole, dropped; that a folder that isn't there counts as watched,
// with nothing in it to read, and is counted once it's made. Then, in a folder of the home in $HOME, a file written is
// counted; where macOS's file system events can't be had (the tests' sandbox), it says so on stderr, which isn't
// compared. tests/rows.sh compares the rest.
static int PrintFolderWatch(void) {
    if (HomeIsYourOwn()) {
        fprintf(stderr, "--print-folder-watch writes files in $HOME: run it with a throwaway HOME, as tests/rows.sh "
                        "does\n");
        return 2;
    }
    NSDictionary<NSString *, NSArray<NSString *> *> *watched = @{
        @"/sample/registry": @[@"/sample/registry"],
        @"/sample/link/records": @[@"/sample/link/records", @"/sample/real/records"],
    };
    struct { const char *what; NSString *path; FSEventStreamEventFlags flags; } events[] = {
        {"a file in the registry", @"/sample/registry", kFSEventStreamEventFlagNone},
        {"a folder inside the registry", @"/sample/registry/old", kFSEventStreamEventFlagNone},
        {"a folder beside it, its name starting the same", @"/sample/registry-old", kFSEventStreamEventFlagNone},
        {"the records, by their real path", @"/sample/real/records", kFSEventStreamEventFlagNone},
        {"the folder above both, as a whole", @"/sample", kFSEventStreamEventFlagMustScanSubDirs},
        {"the folder above both, a file in it", @"/sample", kFSEventStreamEventFlagNone},
        {"the registry moved away", @"/sample/registry", kFSEventStreamEventFlagRootChanged},
        {"events macOS dropped", @"/elsewhere", kFSEventStreamEventFlagKernelDropped},
    };
    for (size_t i = 0; i < sizeof events / sizeof events[0]; i++) {
        NSArray *reached = [FoldersReached(watched, events[i].path, events[i].flags).allObjects
                            sortedArrayUsingSelector:@selector(compare:)];
        printf("%s: %s\n", events[i].what, reached.count ? [reached componentsJoinedByString:@", "].UTF8String : "none");
    }
    NSString *folder = [Home() stringByAppendingPathComponent:@"folder-watch"];
    NSString *missing = [Home() stringByAppendingPathComponent:@"folder-watch-none"];
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES attributes:nil
                                                  error:nil];
    StartFolderWatch();
    WatchFolders(@"print", [NSSet setWithArray:@[folder, missing]]);
    BOOL (^waitFor)(BOOL (^)(void)) = ^BOOL(BOOL (^done)(void)) {
        for (int i = 0; i < 100 && !done(); i++)
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        return done();
    };
    BOOL watching = waitFor(^BOOL { return FolderWatched(folder); });
    printf("a folder that isn't there: %s\n", FolderWatched(missing) ? "watched, nothing in it to read" : "not watched");
    NSUInteger missingBefore = FolderChanges(missing);
    [NSFileManager.defaultManager createDirectoryAtPath:missing withIntermediateDirectories:YES attributes:nil error:nil];
    WatchFolders(@"print", [NSSet setWithArray:@[folder, missing]]);
    BOOL came = waitFor(^BOOL { return FolderChanges(missing) > missingBefore; });
    printf("…made after the watch began, and asked for again: %s\n", came ? "counted, so it's read" : "not counted");
    [NSFileManager.defaultManager removeItemAtPath:missing error:nil];
    if (!watching) {
        fprintf(stderr, "macOS's file system events can't be had here: the live check is skipped\n");
    } else {
        NSUInteger before = FolderChanges(folder);
        [@"{}" writeToFile:[folder stringByAppendingPathComponent:@"record.json"] atomically:NO
                  encoding:NSUTF8StringEncoding error:nil];
        BOOL told = waitFor(^BOOL { return FolderChanges(folder) > before; });
        fprintf(stderr, "a file written in a watched folder: %s\n", told ? "counted" : "not counted within 10s");
        if (!told) return 1;
    }
    [NSFileManager.defaultManager removeItemAtPath:folder error:nil];
    return 0;
}

// `Whozmove --print-process-watch PID`: that a process watched (WatchProcesses) is counted when it's paused, carried on
// and ended, and that one asked for after it ended is counted once. PID is a `sleep` the test started for it, and only
// that: it's checked to be one before it's sent anything. It's paused with SIGSTOP, where Ctrl+Z sends SIGTSTP: a
// test's process has no terminal of its own, and the kernel drops SIGTSTP for one (an orphaned process group), so it
// would never pause. Either way the kernel tells the signal, and the process is then stopped, which is what's counted.
// tests/rows.sh compares it with a recorded copy.
static int PrintProcessWatch(NSArray<NSString *> *arguments) {
    if (HomeIsYourOwn()) {
        fprintf(stderr, "--print-process-watch pauses and ends a process: run it with a throwaway HOME, as tests/rows.sh "
                        "does\n");
        return 2;
    }
    // Only a sleep the same shell started just before this run: one the test started for it, never anyone else's (a
    // script waiting out a deploy), even one with the same name.
    pid_t pid = arguments.count == 1 ? (pid_t)arguments[0].intValue : 0;
    if (pid <= 0 || ![ProcessPath(pid).lastPathComponent isEqualToString:@"sleep"] || ProcessParent(pid) != getppid()) {
        fprintf(stderr, "--print-process-watch takes the pid of a sleep its own shell started for it\n");
        return 2;
    }
    BOOL (^waitFor)(NSUInteger) = ^BOOL(NSUInteger past) {
        for (int i = 0; i < 50 && ProcessEvents() <= past; i++)
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
        return ProcessEvents() > past;
    };
    NSSet *watched = [NSSet setWithObject:@(pid)];
    WatchProcesses(@"print", watched);
    NSUInteger before = ProcessEvents();
    printf("watched, nothing done to it: %s\n", waitFor(before) ? "counted" : "not counted");
    struct { const char *what; int signal; } steps[] = {
        {"paused, as Ctrl+Z in its terminal pauses a session", SIGSTOP}, {"carried on, as fg does", SIGCONT},
        {"ended", SIGTERM}};
    for (size_t i = 0; i < sizeof steps / sizeof steps[0]; i++) {
        before = ProcessEvents();
        kill(pid, steps[i].signal);
        printf("%s: %s\n", steps[i].what, waitFor(before) ? "counted" : "not counted within 5s");
    }
    before = ProcessEvents();
    WatchProcesses(@"print", watched);
    printf("asked for again once ended: %s\n", ProcessEvents() > before ? "counted again" : "not counted again");
    WatchProcesses(@"print", [NSSet set]);
    before = ProcessEvents();
    WatchProcesses(@"later", watched);
    BOOL counted = waitFor(before);
    NSUInteger once = ProcessEvents();
    WatchProcesses(@"later", watched);
    printf("asked for first after it ended: %s\n", !counted ? "not counted"
           : waitFor(once) ? "counted more than once" : "counted once");
    return 0;
}

// The print modes main.m runs itself, by flag, until each moves into the module it tests.
static NSDictionary<NSString *, PrintMode> *CorePrintModes(void) {
    return @{
        @"--print-rows": ^(Core *core, NSArray *a) { return PrintRows(core); },
        @"--print-waits": ^(Core *core, NSArray *a) { return PrintWaits(core); },
        @"--print-browsing": ^(Core *core, NSArray *a) { return PrintBrowsing(a); },
        @"--print-edges": ^(Core *core, NSArray *a) { return PrintEdges(); },
        @"--print-edit-keys": ^(Core *core, NSArray *a) { return PrintEditKeys(); },
        @"--print-talking": ^(Core *core, NSArray *a) { return PrintTalking(core, a); },
        @"--print-on-top": ^(Core *core, NSArray *a) { return PrintOnTop(); },
        @"--print-file-reads": ^(Core *core, NSArray *a) { return PrintFileReads(); },
        @"--print-started-as": ^(Core *core, NSArray *a) { return PrintStartedAs(a); },
        @"--print-tool-limit": ^(Core *core, NSArray *a) { return PrintToolLimit(); },
        @"--print-own-files": ^(Core *core, NSArray *a) { return PrintOwnFiles(a); },
        @"--print-git-folder-named": ^(Core *core, NSArray *a) { return PrintGitFolderNamed(a); },
        @"--print-read-due": ^(Core *core, NSArray *a) { return PrintReadDue(); },
        @"--print-tools-asks": ^(Core *core, NSArray *a) { return PrintToolsAsks(); },
        @"--print-folder-watch": ^(Core *core, NSArray *a) { return PrintFolderWatch(); },
        @"--print-process-watch": ^(Core *core, NSArray *a) { return PrintProcessWatch(a); },
        @"--print-press-reads": ^(Core *core, NSArray *a) { return PrintPressReads(core, a); },
        @"--print-other-apps": ^(Core *core, NSArray *a) { return PrintOtherApps(); },
        @"--print-ticked": ^(Core *core, NSArray *a) { return PrintTicked(core, a); },
        @"--print-sealed": ^(Core *core, NSArray *a) { return PrintSealed(core, a); },
        @"--print-routes": ^(Core *core, NSArray *a) { return 0; },  // PrintRun runs it, before checking for clashes
    };
}

// Whatever two claim: the messages and print modes two modules claim (Modules), and any of the core's own print
// modes a module claims too.
static NSArray<NSString *> *Clashes(Core *core) {
    NSMutableArray *clashes = [core.modules.clashes mutableCopy];
    NSDictionary *own = CorePrintModes();
    for (NSString *flag in core.modules.printModeOwners)
        if (own[flag])
            [clashes addObject:[NSString stringWithFormat:@"print mode %@: core, %@", flag,
                                                         core.modules.printModeOwners[flag]]];
    return clashes;
}

// `Whozmove --print-routes`: who answers each of the page's messages and who has each print mode, the core or a module,
// and whatever two claim, as JSON, then quit. tests/checks.sh holds them against the messages the page sends.
static int PrintRoutes(Core *core) {
    NSMutableDictionary *printModes = [core.modules.printModeOwners mutableCopy];
    for (NSString *flag in CorePrintModes()) printModes[flag] = printModes[flag] ?: @"core";
    return PrintJSON(@{@"routes": core.modules.routes, @"printModes": printModes, @"clashes": Clashes(core)});
}

// A print run, for the tests: the mode `flag` names, from the module that has it or from here, given the arguments
// after the flag. Every module is made, as the app makes them, but none starts. Anything two claim fails every run but
// the routes', which says what.
static int PrintRun(NSString *flag, NSArray<NSString *> *arguments) {
    // What it prints mustn't depend on the Mac it runs on: a file the whole Mac shares is read from $HOME, macOS's
    // own record of what apps may do among them, as Full Disk Access is told by.
    MachineFilesInHome = YES;
    Core *core = [Core forPrinting];
    if ([flag isEqual:@"--print-routes"]) return PrintRoutes(core);
    NSArray<NSString *> *clashes = Clashes(core);
    for (NSString *clash in clashes) fprintf(stderr, "Claimed twice: %s\n", clash.UTF8String);
    if (clashes.count) return 1;
    PrintMode mode = [core.modules printMode:flag];
    if (mode) return mode(core, arguments);
    PrintMode own = CorePrintModes()[flag];
    if (own) return own(core, arguments);
    fprintf(stderr, "There's no print mode %s\n", flag.UTF8String);
    return 2;
}

// A helper run: one of the app's own one-file jobs, from the module that has it, given the arguments after the flag.
// The app runs it as a process of its own; it's never for the tests (print runs are). Every module is made, as for a
// print run, but none starts, and anything two claim fails it.
static int HelperRunFor(NSString *flag, NSArray<NSString *> *arguments) {
    Core *core = [Core forPrinting];
    NSArray<NSString *> *clashes = Clashes(core);
    for (NSString *clash in clashes) fprintf(stderr, "Claimed twice: %s\n", clash.UTF8String);
    if (clashes.count) return 1;
    HelperRun run = [core.modules helperRun:flag];
    if (run) return run(core, arguments);
    fprintf(stderr, "There's no helper run %s\n", flag.UTF8String);
    return 2;
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        NSArray<NSString *> *arguments = NSProcessInfo.processInfo.arguments;
        // A helper run's flag is the first argument that starts with --helper-, looked for first; a print run's, the
        // first that starts with --print-. The ones after it are its own.
        NSUInteger helper = [arguments indexOfObjectPassingTest:^BOOL(NSString *argument, NSUInteger i, BOOL *stop) {
            return i > 0 && [argument hasPrefix:@"--helper-"];
        }];
        if (helper != NSNotFound)
            return HelperRunFor(arguments[helper],
                                [arguments subarrayWithRange:NSMakeRange(helper + 1, arguments.count - helper - 1)]);
        NSUInteger at = [arguments indexOfObjectPassingTest:^BOOL(NSString *argument, NSUInteger i, BOOL *stop) {
            return i > 0 && [argument hasPrefix:@"--print-"];
        }];
        if (at != NSNotFound)
            return PrintRun(arguments[at], [arguments subarrayWithRange:NSMakeRange(at + 1, arguments.count - at - 1)]);
        NSApplication *app = NSApplication.sharedApplication;
        // launchd starts the panel at login; a second copy (opened from Finder, say) bows out.
        for (NSRunningApplication *other in
                 [NSRunningApplication runningApplicationsWithBundleIdentifier:NSBundle.mainBundle.bundleIdentifier])
            if (other.processIdentifier != getpid()) return 0;
        app.activationPolicy = NSApplicationActivationPolicyAccessory;
        AppDelegate *delegate = [AppDelegate new];
        app.delegate = delegate;
        [app run];
    }
    return 0;
}
