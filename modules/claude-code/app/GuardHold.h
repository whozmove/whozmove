// GuardHold: a message you send with a key in it, held back while Keys' Hold back messages with keys is on: the flag
// the guard hook looks for before it starts Python, the time in which the same message sent again goes anyway (only its
// fingerprint kept, in memory, never the message), and what the session's row says while one is held.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

@class Row;

@interface GuardHold : NSObject
// The flag the guard hook looks for, at `flag`: there while holding is on. Making one leaves the flag as it is.
- (instancetype)initWithFlag:(NSString *)flag;
// As the app launches: the flag put as Keys has said so far, so one left by a Whozmove that quit while holding goes,
// and one Keys asked for before this stays.
- (void)start;
// What finds the keys in a message (AgentGuard's keysIn), or nil to stop holding: the flag goes with it, and each
// session with a message still in its window is told as sent anyway, as it may now go unchecked.
@property (copy) void (^keysIn)(NSString *text, void (^done)(NSArray<NSDictionary *> *keys));
// Told a session's id, from any thread, when a message held back there goes anyway (AgentGuard's sentAnyway).
@property (copy) void (^sentAnyway)(NSString *sessionId);
// For the hook line: the keys to hold a message back for, given to `done` from any thread, an empty list to let it go.
// The same message sent again in its window (GuardGoesAnyway) goes anyway. Each is checked as it comes: Keys answers
// one that comes while another is being checked at once, by its shapes alone (AgentGuard's keysIn). No thread waits
// for it.
- (void)keysToHold:(NSString *)text session:(NSString *)sessionId done:(void (^)(NSArray<NSDictionary *> *keys))done;
// What a session's row says while its message is held, for as long as it can be sent anyway (Row's keysHeld), with the
// held message never shown as the last one sent, nor the session thinking about it. From any thread.
- (void)showOn:(Row *)row;
@end

// What a hold says on its row, and what Claude Code shows of it (the guard hook's reason, which the hook line carries),
// by the keys it held for: each key's kind and masked form, then the two ways on, its window in minutes from the one
// constant here.
NSString *GuardHeldNote(NSArray<NSDictionary *> *keys);
NSString *GuardHeldReason(NSArray<NSDictionary *> *keys);
// Whether a message held at `heldAt` goes anyway when sent again at `now` (both in seconds since 1970): within the
// window (kSendAnywayWithin, the one place it's set), and never before it was held. The row says it's held as long.
BOOL GuardGoesAnyway(double heldAt, double now);
