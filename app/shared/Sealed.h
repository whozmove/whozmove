// Sealed: a file in Whozmove's folder that only Whozmove can have written, as far as its seal says. Whoever keeps a
// file that turns something on reads and writes it here, and trusts only what's sealed: a file another program wrote
// or changed, copied in from another file's place, or sealed under another key turns nothing on.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
//
// The seal is an HMAC-SHA256 of the file's name in Whozmove's folder and its exact bytes, under one key: 32 random
// bytes in a Keychain entry of Whozmove's own ("Whozmove: what you've allowed"), read once a launch, quietly
// (app/shared/Keychain.h). It's kept on the file itself, as an extended attribute, written with the file into a new one
// beside it that's then moved into place, so the bytes and their seal change together and anything that reads the file
// as JSON reads it as before. The seal Whozmove gave each file last is kept beside the key, in the same entry, so an
// older copy of a file put back, its seal Whozmove's own, counts for nothing either, nor does one put back after
// Whozmove took it away.
//
// Nothing here ever asks you anything, and nothing on the screen speaks of the key. A key that can't be used (one
// macOS would ask about first, as for a build of another team; one other apps can read; one changed since this build
// kept it; or none at all) is replaced by a new one, quietly, at most once a launch, and never while the Keychain is
// locked: every file sealed before then counts as unchecked, so its owner offers back what it held for your press,
// never turning it on by itself. An entry that can't be cleared quietly is left, and the new key kept beside it, under
// the next name. Only the app's own run uses the Keychain (SealedUseTheKeychain): a print run in a throwaway home uses
// Keychain.m's stand-in file there, and one in your own home never makes, reads or uses the key, and seals nothing.
#import <Foundation/Foundation.h>

// What a read found. Only Sealed's bytes may turn anything on; from the others, whoever reads keeps only what turns
// nothing on, as what it keeps is sealed when it next saves.
typedef NS_ENUM(NSInteger, SealedState) {
    SealedOK,         // its seal matches
    SealedNone,       // no file
    SealedUnchecked,  // read in the very run that made a new key, and not saved since: kept before seals were, or
                      // sealed with a key that couldn't be used. Its owner offers back what it held, for your press
    SealedChanged,    // no seal, or one that doesn't match, with a key Whozmove kept before this run; or an older copy
                      // than the one Whozmove saved last, or one it took away: another app changed it
    SealedWaiting,    // the key isn't in hand (SealedKeyNow), or the file couldn't be read just now: left as it is
};

// Where the key stands: in hand; waiting (the Keychain locked, at login say, or some other problem, or a new key the
// Keychain didn't keep), looked at again quietly each minute; or a print run in your own home, which never uses it.
typedef NS_ENUM(NSInteger, SealedKey) {
    SealedKeyInHand,
    SealedKeyWaiting,
    SealedKeyNotHere,
};

// Posted on the main thread once a key comes into hand after it waited, or a new one is made, so every owner reads its
// files again: what waited comes back, and what's unchecked is offered back.
extern NSString *const SealedKeyCameNotification;

// The app's own run, as it starts (AppDelegate), and only there: from then on the key is read from, and made in, your
// login keychain, quietly, never with a box of macOS's.
void SealedUseTheKeychain(void);
SealedKey SealedKeyNow(void);
// The file's bytes, when there's one (nil for none, or a link, which is never followed), with what its seal says in
// *state. A file changed by another app, or unchecked, is logged once by its name, until it changes again.
NSData *SealedRead(NSString *path, SealedState *state);
// Writes the file whole with its seal, only you able to read it (0600, its folder made 0700), and notes its seal as the
// latest in the key's entry: nil once it's in place, else why not, in plain words. Refused while the key isn't in hand,
// so nothing is ever written unsealed, and when the entry can't be told, so no older copy could count again: the key
// then counts as waiting, looked at again each minute.
NSString *SealedWrite(NSString *path, NSData *data);
// Takes a sealed file away, and off the key's entry, so a copy of it put back counts for nothing: YES once it's gone.
// It goes whatever the key, as that can only turn things off. While the key waits, the entry is told once it's in hand:
// a copy put back is refused until then in this run, but if Whozmove quits first, the next run doesn't know.
BOOL SealedRemove(NSString *path);
// For a print run in a throwaway home only: the key looked at again at once, as it is each minute while it waits.
// Nothing anywhere else.
void SealedLookNow(void);
// What to say while the key waits, in plain words, for whoever's files wait on it, or nil while it's in hand, or in a
// print run in your own home.
NSString *SealedSays(void);
