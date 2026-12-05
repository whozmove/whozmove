// HomebrewFacts: what Whozmove relies on about Homebrew, to tell a new version is out, which a new Homebrew could
// change. When it does, the fix goes here. The version these were last checked with is in
// docs/using/install.md ("What it's tested with").
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import <Foundation/Foundation.h>

// Where Homebrew lives on Apple silicon, and its record of an installed cask, in its Caskroom: a JSON file whose
// `source` names the tap it came from (`tap`, "whozmove/tap") and the version installed (`version`).
extern NSString *const kHomebrewPrefix;
NSString *HomebrewReceipt(NSString *prefix, NSString *cask);
// Homebrew writes the receipt last as it puts a version in, once the old app can no longer be put back (Homebrew
// 7.0.13's cask/upgrade.rb): a changed receipt means the new app is in its place.
// Where Homebrew put an installed cask's app: `Caskroom/<cask>/<version>/<App>.app` is a link to it.
NSString *CaskroomApp(NSString *prefix, NSString *cask, NSString *version, NSString *appName);
// Whozmove's cask, and its file in a tap ("owner/name", the repo github.com/owner/homebrew-name): Homebrew's copy on
// this Mac, as new as your last `brew`, and GitHub's, read from its raw file. The file names the version it installs on
// a line of its own, `version "0.2.1"`.
extern NSString *const kWhozmoveCask;
NSString *TapCaskFile(NSString *prefix, NSString *tap, NSString *cask);
NSURL *TapCaskOnGitHub(NSString *tap, NSString *cask);
NSString *CaskVersion(NSString *rubyFile);
// The command that updates it (nil for a tap whose name isn't plain), as you'd type it in a terminal, naming the cask with its tap ("whozmove/tap/whozmove"):
// so named, Homebrew fetches the tap again first if it's more than 5 minutes old, where a cask's bare name waits a day,
// and would say a version just released is already installed (Homebrew 7.0.10's utils/auto-update.sh).
NSString *BrewUpgradeCommand(NSString *tap, NSString *cask);
// The command that installs it again, the same version, over a copy that's missing a part, named the same way (nil
// for a tap whose name isn't plain).
NSString *BrewReinstallCommand(NSString *tap, NSString *cask);
