// GuardHold: a message you send with a key in it, held back while Keys' Hold back messages with keys is on.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "GuardHold.h"
#import <CommonCrypto/CommonHMAC.h>
#import "Row.h"

// How long a held message may be sent again to go anyway, and how long its row says it's held: 2 minutes.
static const NSTimeInterval kSendAnywayWithin = 120;
// How near the hold the record hook's note of your last message may be to be the held one's, in ms: it runs beside
// the guard hook, so it may write just before or after it.
static const double kHeldPromptNear = 5000;

// A message's fingerprint with its session (the same message in another session is another), keyed with a secret
// made as the app starts, so it says nothing of the message even to one who guesses it.
static NSString *Fingerprint(NSData *secret, NSString *sessionId, NSString *text) {
    NSData *bytes = [[NSString stringWithFormat:@"%@\n%@", sessionId, text] dataUsingEncoding:NSUTF8StringEncoding];
    unsigned char hash[CC_SHA256_DIGEST_LENGTH];
    CCHmac(kCCHmacAlgSHA256, secret.bytes, secret.length, bytes.bytes, bytes.length, hash);
    NSMutableString *hex = [NSMutableString string];
    for (int i = 0; i < CC_SHA256_DIGEST_LENGTH; i++) [hex appendFormat:@"%02x", hash[i]];
    return hex;
}

// The keys a hold is for, each its kind and masked form, as the hook and the row say them.
static NSString *KeysSaid(NSArray<NSDictionary *> *keys) {
    NSMutableArray *each = [NSMutableArray array];
    for (NSDictionary *key in keys)
        [each addObject:[key[@"masked"] length] ? [NSString stringWithFormat:@"%@ (%@)", key[@"kind"], key[@"masked"]]
                                                 : key[@"kind"] ?: @"a key"];
    return [each componentsJoinedByString:@", "];
}

// The two ways on, the safer first, with the window in minutes from its one constant.
static NSString *WaysOn(void) {
    return [NSString stringWithFormat:@"Take the key out and send it again, or send it unchanged within %.0f minutes to "
                                      @"send it anyway.", kSendAnywayWithin / 60];
}

NSString *GuardHeldNote(NSArray<NSDictionary *> *keys) {
    return [NSString stringWithFormat:@"Held back: it has a key in it, %@. %@", KeysSaid(keys), WaysOn()];
}

NSString *GuardHeldReason(NSArray<NSDictionary *> *keys) {
    return [NSString stringWithFormat:@"Whozmove held this back: it has a key in it, %@. %@", KeysSaid(keys), WaysOn()];
}

BOOL GuardGoesAnyway(double heldAt, double now) {
    return heldAt > 0 && now >= heldAt && now - heldAt <= kSendAnywayWithin;
}

@interface GuardHold ()
@property (copy) NSString *flag;
// By fingerprint, when each held message was held (s since 1970); and by session, its last hold: {at, note}.
@property (strong) NSMutableDictionary<NSString *, NSNumber *> *held;
@property (strong) NSMutableDictionary<NSString *, NSDictionary *> *bySession;
@property (strong) NSData *secret;                     // the fingerprints' key, this launch's own
@end

@implementation GuardHold
@synthesize keysIn = _keysIn, sentAnyway = _sentAnyway;

- (instancetype)initWithFlag:(NSString *)flag {
    if (!(self = [super init])) return nil;
    self.flag = flag;
    self.held = [NSMutableDictionary dictionary];
    self.bySession = [NSMutableDictionary dictionary];
    uint8_t random[32];
    arc4random_buf(random, sizeof random);
    self.secret = [NSData dataWithBytes:random length:sizeof random];
    return self;
}

// The flag there while holding is on, and only then. Never as it's made: a print or helper run of Whozmove makes one
// too, beside the running app, and would take the app's flag away while its switch is on.
- (void)putFlag:(BOOL)holding {
    NSFileManager *files = NSFileManager.defaultManager;
    if (holding) {
        [files createDirectoryAtPath:self.flag.stringByDeletingLastPathComponent withIntermediateDirectories:YES
                          attributes:nil error:nil];
        [files createFileAtPath:self.flag contents:NSData.data attributes:nil];
    } else {
        [files removeItemAtPath:self.flag error:nil];
    }
}

- (void)start {
    [self putFlag:self.keysIn != nil];
}

- (void (^)(NSString *, void (^)(NSArray<NSDictionary *> *)))keysIn {
    @synchronized (self) { return _keysIn; }
}

- (void (^)(NSString *))sentAnyway {
    @synchronized (self) { return _sentAnyway; }
}

- (void)setSentAnyway:(void (^)(NSString *))sentAnyway {
    @synchronized (self) { _sentAnyway = [sentAnyway copy]; }
}

- (void)setKeysIn:(void (^)(NSString *, void (^)(NSArray<NSDictionary *> *)))keysIn {
    // Holding stops: a message still in its window can now be sent unchecked, so Keys takes it as sent.
    NSMutableArray<NSString *> *open = [NSMutableArray array];
    @synchronized (self) {
        _keysIn = [keysIn copy];
        if (!keysIn) {
            double now = NSDate.date.timeIntervalSince1970;
            for (NSString *session in self.bySession)
                if (GuardGoesAnyway([self.bySession[session][@"at"] doubleValue] / 1000, now)) [open addObject:session];
            [self.held removeAllObjects];
            [self.bySession removeAllObjects];
        }
    }
    void (^sent)(NSString *) = self.sentAnyway;
    for (NSString *session in [open sortedArrayUsingSelector:@selector(compare:)]) if (sent) sent(session);
    [self putFlag:keysIn != nil];
}

- (void)keysToHold:(NSString *)text session:(NSString *)sessionId done:(void (^)(NSArray<NSDictionary *> *))done {
    void (^keysIn)(NSString *, void (^)(NSArray *)) = self.keysIn;
    if (!keysIn || !text.length) return done(@[]);
    NSString *print = Fingerprint(self.secret, sessionId, text);
    NSTimeInterval now = NSDate.date.timeIntervalSince1970;
    @synchronized (self) {
        for (NSString *each in self.held.allKeys)
            if (!GuardGoesAnyway(self.held[each].doubleValue, now)) [self.held removeObjectForKey:each];
        // Sent again, unchanged, within the window: it goes, and its hold is forgotten.
        if (self.held[print]) {
            [self.held removeObjectForKey:print];
            [self.bySession removeObjectForKey:sessionId];
            print = nil;
        }
    }
    if (!print) {
        // Keys hears it went, so what it found only in that session's held messages is no longer said never sent.
        void (^sent)(NSString *) = self.sentAnyway;
        if (sent) sent(sessionId);
        return done(@[]);
    }
    keysIn(text, ^(NSArray *keys) {
        if (keys.count) @synchronized (self) {
            self.held[print] = @(now);
            self.bySession[sessionId] = @{@"at": @(now * 1000), @"note": GuardHeldNote(keys)};
        }
        done(keys.count ? keys : @[]);
    });
}

- (void)showOn:(Row *)row {
    NSDictionary *hold;
    @synchronized (self) { hold = row.sessionId ? self.bySession[row.sessionId] : nil; }
    double at = [hold[@"at"] doubleValue], now = NSDate.date.timeIntervalSince1970 * 1000;
    if (!hold || !GuardGoesAnyway(at / 1000, now / 1000)) return;
    row.keysHeld = @{@"note": hold[@"note"], @"at": @(at)};
    // The record hook took the held message for your last one, and the session for thinking about it: neither is so.
    if (row.lastPromptAt && fabs(row.lastPromptAt.doubleValue - at) <= kHeldPromptNear) {
        row.lastPrompt = nil;
        row.lastPromptAt = nil;
        row.activity = nil;
        row.activityAt = nil;
    }
}
@end
