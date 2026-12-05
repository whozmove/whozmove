// Sealed: files whose seal says only Whozmove wrote them, under a key kept in its own Keychain entry.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "Sealed.h"
#import "Files.h"
#import "Keychain.h"
#import "Log.h"
#import <CommonCrypto/CommonHMAC.h>
#import <Security/Security.h>
#include <fcntl.h>
#include <sys/stat.h>
#include <sys/xattr.h>
#include <unistd.h>

NSString *const SealedKeyCameNotification = @"SealedKeyCame";

// The entry's name, as Keychain Access shows it, and the names a key may be kept under: the first, unless an entry
// there couldn't be cleared quietly, when the next is used.
static NSString *const kService = @"Whozmove: what you've allowed";
static NSArray<NSString *> *Accounts(void) {
    return @[@"seal", @"seal 2", @"seal 3", @"seal 4"];
}
// The extended attribute the seal is kept in, and what the HMAC starts with, so a seal of this kind is never taken for
// another HMAC the same key could make.
static const char *const kAttribute = "com.whozmove.seal";
static NSString *const kSealedAs = @"Whozmove seal 1";
static const NSUInteger kKeyLength = 32;
// How long a waiting key is left before it's looked at again.
static const NSTimeInterval kLookAgainAfter = 60;

// The key and where it stands, under one lock: read from any queue.
static NSObject *gLock;
static BOOL gTheApp, gLooked, gNewKeyThisRun;
// When this run's new key was made (as a file's status-change time is kept, which no program can set back), and how
// many keys this run has made, so a key that comes back after a wait is told apart from a new one.
static struct timespec gNewKeyAt;
static NSUInteger gKeysMade;
static NSData *gKey;
// The name the key in hand is kept under (Accounts).
static NSString *gAccount;
static SealedKey gState = SealedKeyNotHere;
static NSTimeInterval gLookedAt;
// The files logged as changed or unchecked, with what each was then (its size and date), so each is logged once
// until it changes again.
static NSMutableDictionary<NSString *, NSString *> *gLogged;
// The seal Whozmove last gave each file, by its name (NameOf), kept beside the key in its Keychain entry: a program
// running as you can put an older copy of a file back, seal and all, but can't read or change that entry unseen, so the
// copy counts for nothing. A file the entry doesn't name counts for nothing either, as Whozmove took it away.
static NSMutableDictionary<NSString *, NSString *> *gLatest;
// The files taken away while the entry couldn't be told (the key not in hand): refused for the rest of this run, and
// taken off the entry once the key is in hand.
static NSMutableSet<NSString *> *gTakenAway;
// The files taken away in this run, by name, whatever the key since: one put back counts as changed, never as unchecked,
// even after a new key.
static NSMutableSet<NSString *> *gRemovedThisRun;
// What the entry keeps after the key: {"latest": {name: seal}}.
static NSString *const kLatestField = @"latest";

static NSObject *Lock(void) {
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        gLock = [NSObject new];
        gLogged = [NSMutableDictionary dictionary];
        gLatest = [NSMutableDictionary dictionary];
        gTakenAway = [NSMutableSet set];
        gRemovedThisRun = [NSMutableSet set];
    });
    return gLock;
}

// The entry's secret as it stands: the key, then the latest seals, less the files taken away. Under the lock.
static NSData *EntryNow(void) {
    NSMutableDictionary *latest = [gLatest mutableCopy];
    for (NSString *name in gTakenAway) [latest removeObjectForKey:name];
    NSMutableData *entryBytes = [gKey mutableCopy];
    [entryBytes appendData:[NSJSONSerialization dataWithJSONObject:@{kLatestField: latest}
                                                       options:NSJSONWritingSortedKeys error:nil]];
    return entryBytes;
}

// Takes the key and the latest seals from the entry's secret: NO, taking nothing, for one Whozmove didn't write.
// Under the lock.
static BOOL TakeEntry(NSData *entryBytes) {
    if (entryBytes.length <= kKeyLength) return NO;
    NSData *rest = [entryBytes subdataWithRange:NSMakeRange(kKeyLength, entryBytes.length - kKeyLength)];
    NSDictionary *record = [NSJSONSerialization JSONObjectWithData:rest options:0 error:nil];
    NSDictionary *latest = [record isKindOfClass:NSDictionary.class] ? record[kLatestField] : nil;
    if (![latest isKindOfClass:NSDictionary.class]) return NO;
    for (id name in latest)
        if (![name isKindOfClass:NSString.class] || ![latest[name] isKindOfClass:NSString.class]) return NO;
    gKey = [entryBytes subdataWithRange:NSMakeRange(0, kKeyLength)];
    gLatest = [latest mutableCopy];
    return YES;
}

// What was taken away is off the entry now. Under the lock.
static void TakenAwayTold(void) {
    for (NSString *name in gTakenAway) [gLatest removeObjectForKey:name];
    [gTakenAway removeAllObjects];
}

// The entry changed to say what's latest now, quietly: only an entry this build keeps and is given without asking.
// Refused (the Keychain locked since, or the entry not this build's to change), the key counts as waiting: nothing
// sealed counts, what's taken away is told once it's in hand again, and it's looked at again each minute. Under the
// lock, with the key in hand.
static BOOL TellEntry(void) {
    if (gAccount && KeychainUpdateQuietly(kService, gAccount, EntryNow())) {
        TakenAwayTold();
        return YES;
    }
    gState = SealedKeyWaiting;
    gLookedAt = NSDate.timeIntervalSinceReferenceDate;
    PanelLog(@"seal: the Keychain didn't take what Whozmove saved last, so nothing sealed counts until it does");
    return NO;
}

// Where a new key is kept, and a save waits for it: off the main thread, one at a time.
static dispatch_queue_t Queue(void) {
    static dispatch_queue_t queue;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ queue = dispatch_queue_create("Whozmove: seal", DISPATCH_QUEUE_SERIAL); });
    return queue;
}

// Whether this run may use a keychain at all: the app's own, or any run in a throwaway home, which Keychain.m keeps to
// its stand-in file there. A print run in your own home never does.
static BOOL UsesAKeychain(void) {
    return gTheApp || KeychainStandInPath() != nil;
}

static NSData *RandomKey(void) {
    NSMutableData *key = [NSMutableData dataWithLength:kKeyLength];
    return SecRandomCopyBytes(kSecRandomDefault, kKeyLength, key.mutableBytes) == errSecSuccess ? key : nil;
}

static void KeyCame(void);

// Keeps a new key's entry in the Keychain, quietly: every entry under Whozmove's names is cleared first, where that
// asks nothing, and the key kept under the first name that's free, so one that can't be cleared is left beside it.
// Nothing here can bring up macOS's box. NO, with the problem logged, when none is free, or the Keychain didn't take it.
static BOOL KeepNewEntry(NSData *entryBytes) {
    NSString *free = nil;
    for (NSString *account in Accounts())
        if (KeychainForgetQuietly(kService, account) && !free) free = account;
    if (!free) {
        PanelLog(@"seal: none of the Keychain's entries for what you've allowed could be cleared");
        return NO;
    }
    __block BOOL kept = NO;
    KeychainQuietly(^{ kept = KeychainKeepAfresh(kService, free, entryBytes); });
    if (kept) @synchronized (Lock()) { gAccount = free; }
    return kept;
}

// A new key, in hand at once, in place of none or one that can't be used: so every file sealed before counts as
// unchecked (SealedRead), for its owner to offer back: those changed before it was made, never one written since. Only
// while no key is in hand in this run, so at most once a launch: nothing can make Whozmove start afresh again and again. It's kept in the Keychain off the main thread (KeepNewEntry); a save made meanwhile waits for it, on
// the same queue, and one the Keychain didn't take seals nothing: the save finds the entry can't be told (TellEntry),
// so the key waits. Every owner is told once it's in hand. Under the lock.
static void MakeNewKey(BOOL replacing) {
    NSData *key = RandomKey();
    gNewKeyThisRun = YES;
    if (!key) {
        gState = SealedKeyWaiting;
        LogProblem(@"Couldn't make the key Whozmove seals what you've allowed with");
        return;
    }
    gKey = key;
    gState = SealedKeyInHand;
    gAccount = nil;
    gKeysMade++;
    clock_gettime(CLOCK_REALTIME, &gNewKeyAt);
    [gLatest removeAllObjects];
    [gTakenAway removeAllObjects];
    PanelLog(replacing ? @"seal: the key kept in the Keychain couldn't be used, so a new one was made, and what was "
                         @"sealed before is offered back"
                       : @"seal: a new key made");
    // Kept with what's latest (nothing yet).
    NSData *entryBytes = EntryNow();
    void (^keep)(void) = ^{
        BOOL kept = KeepNewEntry(entryBytes);
        PanelLog(kept ? @"seal: the new key kept in the Keychain"
                      : @"seal: the new key kept for this run only, as the Keychain didn't take it");
    };
    // The stand-in is a file in the throwaway home, written at once, so a print run that ends straight after keeps it.
    if (KeychainStandInPath()) keep();
    else dispatch_async(Queue(), keep);
    KeyCame();
}

// Looks for the key under each of Whozmove's names, quietly, and takes the first that macOS gives without asking and
// that Whozmove wrote. Any look or read that fails (the Keychain locked, at login say) leaves it waiting, never
// replaced. Otherwise, with none to take, the key this run holds is kept there again, or, with none in hand yet, a new
// key is made. Under the lock.
static void Look(void) {
    gLooked = YES;
    gLookedAt = NSDate.timeIntervalSinceReferenceDate;
    if (!UsesAKeychain()) {
        gState = SealedKeyNotHere;
        return;
    }
    BOOL failed = NO, found = NO;
    for (NSString *account in Accounts()) {
        KeychainFound look = KeychainLook(kService, account);
        if (look == KeychainFoundNone) continue;
        if (look == KeychainFoundFailed) {
            failed = YES;
            continue;
        }
        found = YES;
        // Other apps can read it: never used.
        if (look != KeychainFoundIt) continue;
        KeychainFound read = KeychainFoundNone;
        NSData *entryBytes = KeychainReadQuietly(kService, account, &read);
        if (read == KeychainFoundIt && TakeEntry(entryBytes)) {
            gAccount = account;
            gState = SealedKeyInHand;
            // What was taken away while it wasn't in hand is told now.
            if (gTakenAway.count) TellEntry();
            return;
        }
        if (read == KeychainFoundFailed) failed = YES;
    }
    if (failed) {
        gState = SealedKeyWaiting;
        return;
    }
    // The key this run holds, its entry gone, changed or never kept: kept there again, the same key, so every file it
    // sealed still counts. Only a run with none in hand yet makes a new one.
    if (gKey) {
        BOOL kept = KeepNewEntry(EntryNow());
        if (kept) TakenAwayTold();
        gState = kept ? SealedKeyInHand : SealedKeyWaiting;
        PanelLog(kept ? @"seal: the key's entry in the Keychain was gone or couldn't be used, so the key was kept there "
                        @"again"
                      : @"seal: the key couldn't be kept in the Keychain, so nothing sealed counts until it can be");
        return;
    }
    MakeNewKey(found);
}

void SealedUseTheKeychain(void) {
    @synchronized (Lock()) {
        gTheApp = YES;
        Look();
    }
}

SealedKey SealedKeyNow(void) {
    @synchronized (Lock()) {
        BOOL first = !gLooked;
        SealedKey before = gState;
        NSUInteger made = gKeysMade;
        if (first || (gState == SealedKeyWaiting && NSDate.timeIntervalSinceReferenceDate - gLookedAt > kLookAgainAfter))
            Look();
        // The key back in hand after a wait (the Keychain unlocked, say): every owner is told, so what waited on it
        // comes back. (A new key tells them itself.)
        if (!first && before == SealedKeyWaiting && gState == SealedKeyInHand && gKeysMade == made) KeyCame();
        return gState;
    }
}

// The key, while it's in hand.
static NSData *Key(void) {
    @synchronized (Lock()) {
        return SealedKeyNow() == SealedKeyInHand ? gKey : nil;
    }
}

// The file's name as the seal covers it: its place in Whozmove's folder (allowed/<id>.json), so a file copied over
// another's doesn't match; its whole path, for one kept anywhere else. The paths are taken as given (every owner makes
// them with AppDir), never standardized: that drops a leading /private only where the result is there on disk, so a
// file's name would differ before its first save and after it.
static NSString *NameOf(NSString *path) {
    NSString *folder = [AppDir(nil) stringByAppendingString:@"/"];
    return [path hasPrefix:folder] ? [path substringFromIndex:folder.length] : path;
}

// The seal of a file's bytes, as text: the HMAC in hex.
static NSData *SealOf(NSData *key, NSString *path, NSData *bytes) {
    CCHmacContext context;
    CCHmacInit(&context, kCCHmacAlgSHA256, key.bytes, key.length);
    for (NSString *part in @[kSealedAs, NameOf(path)]) {
        NSData *text = [part dataUsingEncoding:NSUTF8StringEncoding];
        CCHmacUpdate(&context, text.bytes, text.length);
        CCHmacUpdate(&context, "", 1);
    }
    CCHmacUpdate(&context, bytes.bytes, bytes.length);
    unsigned char digest[CC_SHA256_DIGEST_LENGTH];
    CCHmacFinal(&context, digest);
    NSMutableData *hex = [NSMutableData dataWithCapacity:sizeof digest * 2];
    for (size_t i = 0; i < sizeof digest; i++) {
        char two[3];
        snprintf(two, sizeof two, "%02x", digest[i]);
        [hex appendBytes:two length:2];
    }
    return hex;
}

// Says once, by its name, that a file counts for nothing, until it changes again: never what's in it. `older`: its seal
// is Whozmove's, but not the one it gave the file last, so it's an older copy put back.
static void LogOnce(NSString *path, SealedState state, BOOL older, struct stat *info) {
    NSString *now = [NSString stringWithFormat:@"%ld %d %lld.%ld %ld", (long)state, older, (long long)info->st_size,
                     (long)info->st_mtimespec.tv_sec, (long)info->st_mtimespec.tv_nsec];
    @synchronized (Lock()) {
        if ([gLogged[path] isEqualToString:now]) return;
        gLogged[path] = now;
    }
    PanelLog(older ? @"seal: %@ isn't the copy Whozmove saved last, so what it allows doesn't count"
             : state == SealedUnchecked ? @"seal: %@ was sealed before the key was new, so what it allows is offered "
                                          @"back, not counted"
                                        : @"seal: %@ was changed by another app, so what it allows doesn't count",
             NameOf(path));
}

NSData *SealedRead(NSString *path, SealedState *state) {
    SealedState none;
    if (!state) state = &none;
    *state = SealedNone;
    if (!path.length) return nil;
    // The bytes and the seal from one open file, so neither can be swapped between the two reads; a link isn't followed.
    // What's in the file's place isn't a file Whozmove wrote (a link, a folder, one far too big): changed. One that
    // couldn't be read just now (too many files open, its permissions changed, a short read) can't be checked, so it
    // counts as waiting, and is left as it is.
    int fd = open(path.fileSystemRepresentation, O_RDONLY | O_NOFOLLOW | O_CLOEXEC);
    if (fd < 0) {
        if (errno != ENOENT) *state = errno == ELOOP ? SealedChanged : SealedWaiting;
        return nil;
    }
    struct stat info;
    NSMutableData *bytes = nil;
    BOOL ours = fstat(fd, &info) == 0 && S_ISREG(info.st_mode) && info.st_size < 16 * 1024 * 1024;
    if (ours) {
        bytes = [NSMutableData dataWithLength:(NSUInteger)info.st_size];
        ssize_t got = info.st_size ? pread(fd, bytes.mutableBytes, bytes.length, 0) : 0;
        if (got != (ssize_t)info.st_size) bytes = nil;
    }
    char seal[128];
    ssize_t length = bytes ? fgetxattr(fd, kAttribute, seal, sizeof seal, 0, 0) : -1;
    close(fd);
    if (!bytes) {
        *state = ours ? SealedWaiting : SealedChanged;
        return nil;
    }
    NSData *key = Key();
    if (!key) {
        *state = SealedWaiting;
        return bytes;
    }
    NSData *expected = SealOf(key, path, bytes);
    if (length == (ssize_t)expected.length && timingsafe_bcmp(seal, expected.bytes, expected.length) == 0) {
        // Whozmove's seal, so it counts only as the copy Whozmove saved last: one it took away, or saved again since,
        // is an older copy put back.
        NSString *name = NameOf(path), *hex = [[NSString alloc] initWithData:expected encoding:NSASCIIStringEncoding];
        BOOL latest;
        @synchronized (Lock()) {
            latest = ![gTakenAway containsObject:name] && [gLatest[name] isEqualToString:hex];
        }
        if (latest) {
            *state = SealedOK;
            return bytes;
        }
        *state = SealedChanged;
        LogOnce(path, *state, YES, &info);
        return bytes;
    }
    // No seal, or not this key's: unchecked when it was last changed before this run made the key, and Whozmove hasn't
    // saved it, nor taken it away, since; else another app changed it, as one written after the key was made was.
    BOOL unchecked;
    @synchronized (Lock()) {
        NSString *name = NameOf(path);
        BOOL before = info.st_ctimespec.tv_sec < gNewKeyAt.tv_sec
            || (info.st_ctimespec.tv_sec == gNewKeyAt.tv_sec && info.st_ctimespec.tv_nsec < gNewKeyAt.tv_nsec);
        unchecked = gNewKeyThisRun && before && !gLatest[name] && ![gTakenAway containsObject:name]
            && ![gRemovedThisRun containsObject:name];
    }
    *state = unchecked ? SealedUnchecked : SealedChanged;
    LogOnce(path, *state, NO, &info);
    return bytes;
}

// Why a save didn't go through, in macOS's words for the error.
static NSString *Refused(int error) {
    return [NSError errorWithDomain:NSPOSIXErrorDomain code:error userInfo:nil].localizedDescription;
}

NSString *SealedWrite(NSString *path, NSData *data) {
    if (!path.length || !data) return @"there was nothing to save";
    NSData *key = Key();
    if (!key) return SealedSays() ?: @"Whozmove can't save what you've allowed here";
    NSString *folder = path.stringByDeletingLastPathComponent;
    [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES
                                             attributes:@{NSFilePosixPermissions: @0700} error:nil];
    NSString *pattern = [folder stringByAppendingPathComponent:
                         [NSString stringWithFormat:@".%@.XXXXXX", path.lastPathComponent]];
    char *temp = strdup(pattern.fileSystemRepresentation);
    int fd = mkstemp(temp);
    if (fd < 0) {
        int error = errno;
        free(temp);
        return Refused(error);
    }
    NSData *seal = SealOf(key, path, data);
    int error = 0;
    const char *at = data.bytes;
    for (size_t left = data.length; left && !error;) {
        ssize_t wrote = write(fd, at, left);
        if (wrote < 0 && errno == EINTR) continue;
        if (wrote <= 0) error = errno ?: EIO;
        else at += wrote, left -= (size_t)wrote;
    }
    if (!error && fchmod(fd, 0600) != 0) error = errno;
    if (!error && fsetxattr(fd, kAttribute, seal.bytes, seal.length, 0, 0) != 0) error = errno;
    // On the disk before it takes the old file's place, so a crash leaves the old file or the whole new one.
    if (!error && fsync(fd) != 0) error = errno;
    close(fd);
    __block NSString *refused = error ? Refused(error) : nil;
    // The entry is told the new seal before the file takes its place, and the two under one lock, so no other save of
    // it comes between: a crash in between leaves the old file, which then counts for nothing, as you'd find a command
    // changed by another app. On the queue a new key is kept on, so a save made as it's kept waits for it.
    if (!refused) dispatch_sync(Queue(), ^{
        @synchronized (Lock()) {
            if (gState != SealedKeyInHand || ![gKey isEqualToData:key]) {
                refused = SealedSays() ?: @"try again";  // the key was replaced as it saved: "Not saved: try again"
                return;
            }
            NSString *name = NameOf(path), *before = gLatest[name];
            BOOL wasTakenAway = [gTakenAway containsObject:name], wasRemoved = [gRemovedThisRun containsObject:name];
            gLatest[name] = [[NSString alloc] initWithData:seal encoding:NSASCIIStringEncoding];
            [gTakenAway removeObject:name];
            [gRemovedThisRun removeObject:name];
            BOOL told = TellEntry();
            int moveError = told && rename(temp, path.fileSystemRepresentation) != 0 ? errno : 0;
            if (told && !moveError) return;
            // The Keychain refusing leaves the key waiting, so its words say why.
            refused = told ? Refused(moveError) : SealedSays() ?: @"Whozmove couldn't note it in your Keychain";
            // As it was, so the copy still in place counts as before.
            if (before) gLatest[name] = before;
            else [gLatest removeObjectForKey:name];
            if (wasTakenAway) [gTakenAway addObject:name];
            if (wasRemoved) [gRemovedThisRun addObject:name];
            if (told && !TellEntry()) PanelLog(@"seal: %@ wasn't saved, and the Keychain wasn't told so", name);
        }
    });
    if (refused) unlink(temp);
    free(temp);
    return refused;
}

BOOL SealedRemove(NSString *path) {
    if (!path.length) return NO;
    NSString *name = NameOf(path);
    BOOL inHand;
    @synchronized (Lock()) {
        // Refused from now on, whatever the entry says, until Whozmove saves it again.
        [gTakenAway addObject:name];
        [gRemovedThisRun addObject:name];
        inHand = gState == SealedKeyInHand && UsesAKeychain();
    }
    // With the key in hand, the entry's told now; else once it's in hand (a refused telling leaves it not in hand).
    if (inHand) dispatch_sync(Queue(), ^{
        @synchronized (Lock()) {
            if (gState == SealedKeyInHand && [gTakenAway containsObject:name]) TellEntry();
        }
    });
    NSFileManager *files = NSFileManager.defaultManager;
    return [files removeItemAtPath:path error:nil] || ![files fileExistsAtPath:path];
}

// Once a key is in hand, every owner reads its files again, on the main thread.
static void KeyCame(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        [NSNotificationCenter.defaultCenter postNotificationName:SealedKeyCameNotification object:nil];
    });
}

void SealedLookNow(void) {
    if (!KeychainStandInPath()) return;
    @synchronized (Lock()) {
        SealedKey before = gState;
        NSUInteger made = gKeysMade;
        Look();
        if (before == SealedKeyWaiting && gState == SealedKeyInHand && gKeysMade == made) KeyCame();
    }
}

NSString *SealedSays(void) {
    return SealedKeyNow() == SealedKeyWaiting
        ? @"Whozmove can't check what you've allowed just now, and tries again by itself" : nil;
}
