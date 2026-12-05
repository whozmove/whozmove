// Tracker: a ticket tracker Whozmove works with (Jira; Linear and Asana later), the same way for each. A tracker is a
// module that adopts Tracker; the module that gives sessions tickets finds the trackers through the core and talks to
// them only through this, so it never names one, and a tracker's facts (its addresses, its tools, its key's shape)
// stay in its own module. Every step a ticket can take comes from its tracker, for that ticket, each time.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>
#import "Ticket.h"

// How a tracker's sign-in stands: not signed in, waiting for you on its page in your browser, signed in (to one site or
// more), turned away by an admin, run out (sign in again), or kept where macOS asks you once before it gives it to
// this build of Whozmove (signIn: then asks it, as your press of Allow).
typedef NS_ENUM(NSInteger, TrackerSignIn) {
    TrackerSignedOut,
    TrackerSigningIn,
    TrackerSignedIn,
    TrackerSignInBlocked,
    TrackerSignInExpired,
    TrackerSignInAsksMac,
};

typedef void (^TicketsDone)(NSArray<Ticket *> *tickets, TrackerAnswer *answer);
typedef void (^TicketDone)(Ticket *ticket, TrackerAnswer *answer);

// Each `done` runs on the main thread; the work runs off it.
@protocol Tracker <NSObject>
// Its name as people see it ("Jira"), and whose sign-in it uses ("Atlassian").
@property (readonly) NSString *trackerName;
@property (readonly) NSString *signInName;
// How its sign-in stands, the sites it's signed in to, and why it stands so when that isn't signed in (in plain words).
@property (readonly) TrackerSignIn signInState;
@property (readonly) NSArray<NSString *> *sites;
// The sites it's signed in to, found first when they aren't known yet (as after Whozmove starts), then `done`.
- (void)findSites:(void (^)(NSArray<NSString *> *sites))done;
@property (readonly) NSString *signInWhy;
// What to ask an admin who has kept apps from signing in, in words to send them (Copy What to Ask).
@property (readonly) NSString *adminAsk;
// Signing in on its own page in your browser (or, while macOS asks first, asking it), and ending that, or signing out
// (forgetting what it kept).
- (void)signIn:(void (^)(TrackerSignIn state, NSString *why))done;
- (void)cancelSignIn;
- (void)signOut;
// Plain functions: the key in `text` when it's one of this tracker's keys or links (a link names its site, in *site),
// else nil; and a ticket's address, made from its site and key.
- (NSString *)keyIn:(NSString *)text site:(NSString **)site;
- (NSString *)linkFor:(NSString *)key site:(NSString *)site;
// The tickets you can see with these words in them (a key finds that one), across every board you're on.
- (void)search:(NSString *)words done:(TicketsDone)done;
// One ticket, now: where it stands, its parent, its groups and its next steps, with the fields each needs.
- (void)read:(NSString *)key site:(NSString *)site done:(TicketDone)done;
// One of its next steps, by the id it gave, with a note added as it goes and the fields it needs, each by its id with a
// value as TicketField describes (never the tracker's own shape); the ticket as it stands after. TrackerStepGone when
// the step isn't one of the ticket's now; TrackerEndRefused when the tracker turns the move away as it is (a field to
// fill in on the ticket first, or a move that isn't yours), with what it said, if it did, as `trackerSays`.
- (void)take:(NSString *)stepId of:(NSString *)key site:(NSString *)site note:(NSString *)note
      fields:(NSDictionary *)fields done:(TicketDone)done;
// A note on the ticket, as a comment.
- (void)addNote:(NSString *)note to:(NSString *)key site:(NSString *)site done:(void (^)(TrackerAnswer *answer))done;
// What a new ticket can be in `group`: {group, kind (what the tracker calls a group: project, team, board), types};
// TrackerEndNotFound when there's no such group you can make tickets in. And making one from a draft ({group, type,
// title, description, priority, parent}): the ticket as made, read; once it's made, always with its key and site, as
// done, even when it couldn't be read just then, so it's never made twice. TrackerEndRefused when the tracker turns
// the draft away as given; any end but those that stop before anything is made (a sign-in, macOS asking first, an
// admin, a request to slow down, no such group, or any answer marked `nothingMade`) counts as one that may have been
// made all the same. A draft may also
// carry `labels` (a list of words) and `assignToYou` (YES: assigned to the account signed in), which a tracker that
// takes them sets as it makes the ticket.
- (void)newTicketOptions:(NSString *)group site:(NSString *)site
                    done:(void (^)(NSDictionary *options, TrackerAnswer *answer))done;
- (void)create:(NSDictionary *)draft site:(NSString *)site done:(TicketDone)done;
@optional
// The fields a ticket like this one (its project, its type) takes one option of from a list, each with its options
// and their ids (TicketField's optionIds), so the ticket's own values (Ticket's `values`, from a read) can be matched
// to them: empty for none, nil with why when they couldn't be read.
- (void)optionFieldsOf:(Ticket *)ticket done:(void (^)(NSArray<TicketField *> *fields, TrackerAnswer *answer))done;
// Every ticket you can see, on each site it's signed in to, the most recently changed first, or only those changed
// since `since` when it's given: each as a search gives it, with its priority's place, its people, labels, links and
// when it changed, but no next steps; `more` on the answer when it was cut at the most the tracker reads at once.
- (void)everyTicketSince:(NSDate *)since done:(TicketsDone)done;
// One ticket as read, with its description (`about`) and the moves it was given (`moves`), who made each and when, but
// no next steps: whoever reads it whole doesn't move it by them.
- (void)readWhole:(NSString *)key site:(NSString *)site done:(TicketDone)done;
// The groups you can see on a site that tickets are kept in (Jira's projects), each with its id (what a ticket names
// it by: a Jira project's key) and its name, for picking where a project's tickets come from; empty for none.
- (void)groupsOn:(NSString *)site done:(void (^)(NSArray<TicketGroup *> *groups, TrackerAnswer *answer))done;
// The states a ticket in `group` can stand in that aren't done or dropped, each once, {id, name}, by the tracker's own
// id for it, which stays when it's renamed.
- (void)statesIn:(NSString *)group site:(NSString *)site
            done:(void (^)(NSArray<NSDictionary *> *states, TrackerAnswer *answer))done;
// Your own tickets in `group` that carry `label` and aren't done, only those in the state with the id `stateId` when
// it's given: the most pressing first, then the group's own order, a page at a time, each as a search gives it with
// its labels. The first page with `page` nil; the next with the `nextPage` its answer named (nil after the last).
// Never one assigned to someone else, or to no one.
- (void)yours:(NSString *)group label:(NSString *)label state:(NSString *)stateId site:(NSString *)site
        after:(NSString *)page done:(TicketsDone)done;
// The account signed in on a site, by the tracker's own id for it (TicketPerson's personId), to tell your tickets from
// others': read once a sign-in.
- (void)yourIdOn:(NSString *)site done:(void (^)(NSString *personId, TrackerAnswer *answer))done;
// Gives a ticket `label`, keeping the labels it has, and, with `assign`, assigns it to you when it's assigned to no
// one: the ticket as it stands after. TrackerEndRefused when it's assigned to someone else and `assign` was asked;
// nothing is sent when the labels it has can't be read.
- (void)label:(NSString *)key site:(NSString *)site with:(NSString *)label assignToYou:(BOOL)assign done:(TicketDone)done;
@end
