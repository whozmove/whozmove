// Pulling: what starting tickets for you decides, as plain functions, so the tests check every case without the app.
// What's kept (each project's Jira project and status, and this Mac's mark), the words a new ticket and Give to Whozmove
// are given, and the Now line, each from facts the module gathers. Nothing here names a tracker: its name comes with
// the facts.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// The label that makes a ticket start by itself, as you write it on the ticket: pulling's word alone.
extern NSString *const kPullingLabel;

// What's kept, read back and checked: {mac: {id}, projects: {folder: {tracker, site, group, groupName, status: {id,
// name} or none}}}, each project only by an absolute folder, with a tracker, a site and a group, and a status only with
// both its id (digits) and its name; this Mac's id only as four to eight lower-case letters and digits. Anything else
// is left out.
NSDictionary *PullingChecked(id json);
NSDictionary *PullingRead(NSString *path);
// Kept where only you can read it (0600, in a folder only you can open). NO when it couldn't be written.
BOOL PullingWrite(NSString *path, NSDictionary *kept);
// A new id for this Mac's mark: four letters and digits, random, never from the Mac's hardware or your account.
NSString *PullingNewMacId(void);
// This Mac as its mark names it: its kind ("Mac mini", "MacBook Air"), from macOS's model identifier ("Macmini9,1"), or
// "Mac" for one whose identifier doesn't say; never its own name, which is often its owner's.
NSString *PullingMacKind(NSString *modelIdentifier);
// The mark's words as the help line says them: "Mac mini (7f3a)".
NSString *PullingMarkName(NSString *kind, NSString *macId);

// What a new ticket a conversation makes in a project is given, and what its card says first (TicketMarks): assigned
// to you and labelled, saying it starts by itself where the project starts tickets (`starting`).
NSDictionary *PullingMarks(BOOL starting);

// Give to Whozmove, on the new conversation card with a ticket on it: {line, button, act, warn, busy}, the button nil
// where it's not offered, and what it does (act: give, ask to read it again, signIn). Yours and labelled already, it
// says when it starts (PullingGiven). The facts: {key, holder: you | none | other, holderName, labelled, picked (a
// project here takes tickets from the ticket's Jira project), takenBy (that project's name, the card's own first),
// starting (that project is Trusted), projectName (the card's), group (the ticket's Jira project's key), failed (why a
// press couldn't label it), signIn (that it was the sign-in), working, reading (its ticket is being read), unread (why
// it couldn't be read)}.
NSDictionary *PullingGiveSays(NSDictionary *facts);

// What the card says once Give to Whozmove has labelled the ticket, from the same facts: when it starts.
NSString *PullingGiven(NSDictionary *facts);

// The Now line on a project's page: {said, ok, button, act, tickets}, the first reason nothing would start, with its
// way forward (act: signIn, trust, readAgain, gearOn, usage, list, openTicket, newThere, showHolder), else what would
// start next, or that nothing waits; `tickets` once it's your tickets that say, which is when they're read. The facts:
// {name, tracker, signedIn, trusted, picked, projectsUnread (why your projects couldn't be read), gearOff (Usage Gear
// off in Settings), unmeasured (on, your usage not measured yet), noGear, room, limit, waitingOnYou, reading, unread,
// next: {key, where, why, heldBy, heldEnded}, more}.
NSDictionary *PullingNow(NSDictionary *facts);

// Picking a Jira project for a project's tickets, before you press Change: {before, after, keep}.
NSDictionary *PullingFromBeforeAfter(NSString *projectName, NSString *was, NSString *now, NSString *markName);
