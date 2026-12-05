// HomebrewFacts: what Whozmove relies on about Homebrew (HomebrewFacts.h).
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "HomebrewFacts.h"

NSString *const kHomebrewPrefix = @"/opt/homebrew";
NSString *const kWhozmoveCask = @"whozmove";

NSString *HomebrewReceipt(NSString *prefix, NSString *cask) {
    return [NSString pathWithComponents:@[prefix, @"Caskroom", cask, @".metadata", @"INSTALL_RECEIPT.json"]];
}

// "owner/name" is the repo owner/homebrew-name, which Homebrew keeps in Library/Taps. Each part is plain letters,
// digits, `_` and `-`, never starting with `-`, as it goes into a path, a web address and a command.
static NSArray<NSString *> *TapParts(NSString *tap) {
    NSArray *parts = [tap componentsSeparatedByString:@"/"];
    if (parts.count != 2) return nil;
    NSMutableCharacterSet *plain = [NSMutableCharacterSet characterSetWithCharactersInString:@"_-"];
    [plain addCharactersInRange:NSMakeRange('a', 26)];
    [plain addCharactersInRange:NSMakeRange('A', 26)];
    [plain addCharactersInRange:NSMakeRange('0', 10)];
    for (NSString *part in parts)
        if (!part.length || [part hasPrefix:@"-"]
            || [part rangeOfCharacterFromSet:plain.invertedSet].location != NSNotFound) return nil;
    return @[parts[0], [@"homebrew-" stringByAppendingString:parts[1]]];
}

NSString *BrewReinstallCommand(NSString *tap, NSString *cask) {
    return TapParts(tap) ? [NSString stringWithFormat:@"brew reinstall --cask %@/%@", tap, cask] : nil;
}

NSString *BrewUpgradeCommand(NSString *tap, NSString *cask) {
    return TapParts(tap) ? [NSString stringWithFormat:@"brew upgrade --cask %@/%@", tap, cask] : nil;
}

NSString *CaskroomApp(NSString *prefix, NSString *cask, NSString *version, NSString *appName) {
    if (!version.length || [version containsString:@"/"] || [version hasPrefix:@"."] || !appName.length) return nil;
    return [NSString pathWithComponents:@[prefix, @"Caskroom", cask, version, appName]];
}

NSString *TapCaskFile(NSString *prefix, NSString *tap, NSString *cask) {
    NSArray *parts = TapParts(tap);
    if (!parts) return nil;
    return [NSString pathWithComponents:@[prefix, @"Library", @"Taps", parts[0], parts[1], @"Casks",
                                          [cask stringByAppendingPathExtension:@"rb"]]];
}

NSURL *TapCaskOnGitHub(NSString *tap, NSString *cask) {
    NSArray *parts = TapParts(tap);
    if (!parts) return nil;
    return [NSURL URLWithString:[NSString stringWithFormat:@"https://raw.githubusercontent.com/%@/%@/HEAD/Casks/%@.rb",
                                                           parts[0], parts[1], cask]];
}

NSString *CaskVersion(NSString *rubyFile) {
    if (!rubyFile.length) return nil;
    NSString *pattern = @"^\\s*version\\s+\"([0-9][0-9A-Za-z.,_-]*)\"";
    NSRegularExpression *line = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                          options:NSRegularExpressionAnchorsMatchLines
                                                                            error:nil];
    NSTextCheckingResult *found = [line firstMatchInString:rubyFile options:0 range:NSMakeRange(0, rubyFile.length)];
    return found ? [rubyFile substringWithRange:[found rangeAtIndex:1]] : nil;
}
