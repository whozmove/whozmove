// DesktopConversations: Claude Desktop's conversation files.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

@interface DesktopConversations : NSObject
// Every conversation Claude Desktop keeps, running or not, as the fields the panel uses: its own, and `startedFrom`,
// the own id of the conversation it was started from (ClaudeDesktopStartedFrom). Read on the session list's queue only.
- (NSArray<NSDictionary *> *)all;
@end

// The session a conversation was started from, by the id its row goes by: that conversation's Claude Code session id
// (`cliSessionId`), else its own, as a row without one is listed. Nil when it names none (`startedFrom`), one Claude
// Desktop doesn't keep, or its own row. `byOwnId` is every conversation `all` gives, by its own id.
NSString *DesktopStartedBy(NSDictionary *conversation, NSDictionary<NSString *, NSDictionary *> *byOwnId);
