// Rows: the rows the panel shows, read when something they show may have changed, each second while a session works or
// you use an app that says which session it shows, and every few seconds otherwise: the sessions on their own queue,
// from the agents that run them and the hosts that keep them, then each module's part of every row, phase by phase on
// the main thread (RowPhase in Module.h); then they're sent to the page, whose clocks move on each second between.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

@class Core, Row;

// How long the rows go unread at most, in seconds, while nothing calls for a read: what has nothing to tell it shows
// within it. A session's process ending, paused or carried on tells it (ProcessWatch).
extern const NSTimeInterval kRowsIdleEvery;
// Whether the rows are read at this second's beat: something said they may have changed since the last read began
// (`signalled`), a session works (`working`), you've used an app that says which session it shows in the last few
// seconds (`inUse`), a folder they're read from can't be watched (`unwatched`), or kRowsIdleEvery has gone since the last
// read began (`sinceRead`, in seconds; less than none, the clock set back, counts as gone). Otherwise the beat only
// moves the page's clocks on. Plain, for the tests.
BOOL RowsReadDue(NSTimeInterval sinceRead, BOOL signalled, BOOL working, BOOL inUse, BOOL unwatched);
// The moments the rows are to be read at for what changes with time alone (readAt:), earliest first: those kept, with
// `asked` added (once), less those a read that began at `readFrom` has passed (0 for none began). A moment has come
// once the earliest is no later than now. Plain, for the tests.
NSArray<NSNumber *> *RowsMoments(NSArray<NSNumber *> *kept, NSTimeInterval asked, NSTimeInterval readFrom);
BOOL RowsMomentCame(NSArray<NSNumber *> *moments, NSTimeInterval now);

@interface Rows : NSObject
- (instancetype)initWithCore:(Core *)core;
// From now on, each second: the modules' ticks, and the rows read and sent when RowsReadDue says, else the page's clocks
// moved on.
- (void)start;
// Reads the rows and sends them, now, or once the read that's out is back: for a press, or what should show at once.
- (void)refresh;
// Reads the rows at the next second's beat: something a row shows may have changed (a request came or went, a
// module's own read found something new). Main thread only.
- (void)readSoon;
// Reads the rows at the first beat once `when` (seconds since 1970) has come: something a row or a notice shows changes
// then with time alone (a notice that goes after a minute, a look-up that's due). Every moment asked for is kept until
// a read has begun at or after it, so one asked for later is never lost to an earlier one. Main thread only.
- (void)readAt:(NSTimeInterval)when;
// How many times a read was asked for at once (refresh) and at the next second (readSoon), whether or not the page was
// there to take it: a print run checks a press reads the rows, as it has no page.
@property (readonly) NSUInteger refreshesAsked, readsSoonAsked;
// The page has loaded, at the start or again: the next rows go to it whole, whatever went before.
- (void)pageLoaded;
// Reads them without sending them (a print run's): `done` gets them, or nil.
- (void)read:(void (^)(NSArray<Row *> *rows))done;
// The rows as the last read had them, by session id: what the panel acts on when a row is pressed.
@property (readonly, copy) NSDictionary<NSString *, Row *> *byId;
@end
