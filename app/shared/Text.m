// Text: shell words, colour codes, hashes, line keys, one line of words, plain ids and secrets' shapes.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
#import "Text.h"
#import "Files.h"

NSString *ShellWord(NSString *text) {
    return [NSString stringWithFormat:@"'%@'", [text stringByReplacingOccurrencesOfString:@"'" withString:@"'\\''"]];
}

NSString *WithoutColours(NSString *text) {
    if (!text) return nil;
    return [text stringByReplacingOccurrencesOfString:@"\\x1b\\[[0-9;]*m" withString:@""
                                              options:NSRegularExpressionSearch range:NSMakeRange(0, text.length)];
}

uint64_t HashBytes(const char *bytes) {
    uint64_t hash = 14695981039346656037ULL;
    for (const char *c = bytes; c && *c; c++) hash = (hash ^ (uint8_t)*c) * 1099511628211ULL;
    return hash;
}

NSNumber *LineKey(NSString *line) {
    NSString *text = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    if (!text.length) return nil;
    return @(HashBytes(text.UTF8String));
}

NSString *AtSentenceStart(NSString *reason) {
    if (!reason.length) return reason;
    return [[reason substringToIndex:1].uppercaseString stringByAppendingString:[reason substringFromIndex:1]];
}

NSString *AfterColon(NSString *reason) {
    if (!reason.length) return reason;
    NSCharacterSet *ends = [NSCharacterSet characterSetWithCharactersInString:@" ,:;'’"];
    NSString *first = [reason componentsSeparatedByCharactersInSet:ends].firstObject;
    if ([first isEqualToString:@"Whozmove"]) return reason;
    if (first.length > 1
        && [first rangeOfCharacterFromSet:NSCharacterSet.uppercaseLetterCharacterSet options:0
                                    range:NSMakeRange(1, first.length - 1)].location != NSNotFound)
        return reason;
    return [[reason substringToIndex:1].lowercaseString stringByAppendingString:[reason substringFromIndex:1]];
}

NSString *OneLine(NSString *words, NSUInteger most) {
    return Clip([[[words componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]
                  componentsJoinedByString:@" "]
                 stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet], most);
}

NSString *NamesOr(NSArray<NSString *> *names) {
    if (names.count < 2) return names.firstObject ?: @"";
    return [NSString stringWithFormat:@"%@ or %@",
                                      [[names subarrayWithRange:NSMakeRange(0, names.count - 1)]
                                          componentsJoinedByString:@", "],
                                      names.lastObject];
}

NSString *PlainOneLine(NSString *words, NSUInteger most) {
    NSString *one = [words ?: @"" stringByReplacingOccurrencesOfString:@"[ \\t]*[\\r\\n\\p{Zl}\\p{Zp}]+[ \\t]*"
                                                            withString:@" " options:NSRegularExpressionSearch
                                                                 range:NSMakeRange(0, (words ?: @"").length)];
    NSString *plain = [one stringByReplacingOccurrencesOfString:@"[\\p{Cc}\\p{Cf}\\p{Zl}\\p{Zp}]" withString:@""
                                                        options:NSRegularExpressionSearch
                                                          range:NSMakeRange(0, one.length)];
    return Clip([plain stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet], most);
}

BOOL IsPlainId(NSString *text, NSUInteger most) {
    NSCharacterSet *other = [NSCharacterSet characterSetWithCharactersInString:
                                 @"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-"].invertedSet;
    return text.length && text.length <= most && [text rangeOfCharacterFromSet:other].location == NSNotFound;
}

static NSRegularExpression *Pattern(NSString *pattern) {
    return [NSRegularExpression regularExpressionWithPattern:pattern options:0 error:nil];
}

// A pattern a whole text must match, start to end.
static NSRegularExpression *WholePattern(NSString *pattern) {
    return Pattern([NSString stringWithFormat:@"^(?:%@)$", pattern]);
}

static BOOL WholeMatch(NSRegularExpression *pattern, NSString *text) {
    return [pattern firstMatchInString:text options:0 range:NSMakeRange(0, text.length)] != nil;
}

// Whether a value set to a name or put in a link is one that stands for a secret rather than being one: where it comes
// from instead (${DB_PASSWORD} or $DB_PASSWORD, {{ secrets.X }}, <password>, %(password)s, os.environ["…"], a setting's
// dotted name such as process.env.X, a file's path shaped as one), one shown masked (sk-…a1b2, ********), or a sample's
// own words in its place. Those are the whole value, never a word inside one: Password2024! and supersecret42 are
// passwords, and your-api-key-here, REPLACE_ME, changeme and xxxxxxxx aren't. A number is never one: a PIN is a
// password. AWS's own documentation samples end in EXAMPLE or EXAMPLEKEY.
static BOOL SampleWords(NSString *value) {
    static NSSet<NSString *> *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        words = [NSSet setWithArray:@[@"your", @"my", @"the", @"a", @"api", @"key", @"here", @"example", @"sample",
                                      @"placeholder", @"change", @"changeme", @"me", @"replace", @"with", @"insert",
                                      @"put", @"dummy", @"fake", @"redacted", @"secret", @"password", @"token", @"value",
                                      @"access", @"private", @"client", @"auth", @"goes", @"real"]];
    });
    NSString *lower = value.lowercaseString;
    if ([lower hasSuffix:@"example"] || [lower hasSuffix:@"examplekey"]) return YES;
    if ([lower stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"x"]].length == 0)
        return YES;
    for (NSString *part in [lower componentsSeparatedByCharactersInSet:
                            [NSCharacterSet characterSetWithCharactersInString:@"-_. "]])
        if (part.length && ![words containsObject:part]) return NO;
    return YES;
}

// A variable's name in capitals standing in for a secret (S3_UPLOAD_TOKEN_2, YOUR_GITHUB_TOKEN, YOUR_API_TOKEN_HERE):
// words joined by _, at least one, each letters with digits only at its end and 10 characters at most, a number alone
// only at its end; its last word one a name ends in (TOKEN, KEY, ID, HERE), and one word of its own at most. Never a
// generated key in groups (XKQ8_2M9P_T4ZR, QWER_TYUI_ASDF_ZXCV), nor one a name's word only starts or ends
// (KEY_QWERTYUIOPASDF, ZXCVBNMASDFG_ID, WQED_PSQUFQAK_TOKEN). A made-up one shaped as a real name is (QWERTY_KEY):
// nothing in its letters tells it from STRIPE_KEY.
static BOOL CapitalsName(NSString *value) {
    static NSRegularExpression *shape;
    static NSSet<NSString *> *words;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        shape = WholePattern(@"[A-Z]+[0-9]*(?:_[A-Z]+[0-9]*)*(?:_[0-9]+)?");
        words = [NSSet setWithArray:@[@"YOUR", @"MY", @"THE", @"API", @"KEY", @"KEYS", @"TOKEN", @"SECRET", @"PASSWORD",
                                      @"PASSWD", @"PASS", @"PWD", @"ACCESS", @"PRIVATE", @"CLIENT", @"AUTH", @"USER",
                                      @"NAME", @"ID", @"VALUE", @"HERE", @"ENV", @"VAR"]];
    });
    if (![value containsString:@"_"] || !WholeMatch(shape, value)) return NO;
    NSMutableArray<NSString *> *named = [NSMutableArray array];
    for (NSString *part in [value componentsSeparatedByString:@"_"]) {
        if (part.length > 10) return NO;
        NSString *letters = [part stringByTrimmingCharactersInSet:NSCharacterSet.decimalDigitCharacterSet];
        if (letters.length) [named addObject:letters];
    }
    if (![words containsObject:named.lastObject]) return NO;
    // One word of its own at most, beside the list's (the service's: GITHUB, UPLOAD), with a vowel in it; an
    // abbreviation of two letters, or three with a digit (S3, GH, EC2), aside.
    NSCharacterSet *vowels = [NSCharacterSet characterSetWithCharactersInString:@"AEIOUY"];
    NSUInteger own = 0;
    for (NSString *part in [value componentsSeparatedByString:@"_"]) {
        NSString *letters = [part stringByTrimmingCharactersInSet:NSCharacterSet.decimalDigitCharacterSet];
        BOOL short_ = letters.length <= 2 || (part.length <= 3 && letters.length < part.length);
        if (!letters.length || [words containsObject:letters] || short_) continue;
        if ([letters rangeOfCharacterFromSet:vowels].location == NSNotFound || ++own > 1) return NO;
    }
    return YES;
}

// A password manager's name, said as where a password is kept ("Staging password: 1Password"), never what it is.
static BOOL ManagerName(NSString *value) {
    return [@[@"1password", @"bitwarden", @"lastpass", @"dashlane", @"keychain", @"keepass", @"keepassxc"]
            containsObject:value.lowercaseString];
}

// An email address said in a sentence ("Credentials: ops2@example.invalid has them", with words after it on its line):
// its domain lowercase letters, with no digit, ending as addresses do (.com, .dev, .invalid), as a password with an @
// and a dot (k9m@lm2x.qrst, k9m@lmx.qrst) hardly does.
static BOOL ProseEmail(NSString *value) {
    return [value rangeOfString:@"^[A-Za-z0-9._%+-]*[A-Za-z][A-Za-z0-9._%+-]*@[a-z][a-z-]*(?:\\.[a-z-]+)*\\."
                                @"(?:com|org|net|edu|gov|io|dev|app|co|ai|me|us|uk|de|fr|eu|in|ca|au|jp|info|biz|cloud|"
                                @"tech|example|invalid|test|local|localhost|internal|corp|lan)$"
                        options:NSRegularExpressionSearch].location != NSNotFound;
}

// After a password's or a secret's name (its last _ part: DB_PASSWORD's PASSWORD), however it's set, three words or
// more joined by -, . or _ are the passphrase a password manager makes (velvet-anchor-moss, velvet.anchor.moss,
// Velvet-Anchor-Moss7), where two (read-only, on-call) are still words. Never a setting read by its dotted or joined
// name, which starts where settings are kept and names a secret in it (config.db.password, settings.db.secret,
// process.env.DB_PASSWORD); nor a name joined by _ with a secret's word in it (db_password_value).
static BOOL Passphrase(NSString *name, NSString *value) {
    NSString *last = [name.lowercaseString componentsSeparatedByString:@"_"].lastObject;
    if (![@[@"password", @"passwd", @"passphrase", @"pass", @"pwd", @"secret", @"token"] containsObject:last])
        return NO;
    if ([value rangeOfString:@"^[A-Za-z]+[0-9]*(?:([-._])[A-Za-z]+[0-9]*)(?:\\1[A-Za-z]+[0-9]*)+$"
                     options:NSRegularExpressionSearch].location == NSNotFound)
        return NO;
    NSSet *held = [NSSet setWithArray:@[@"password", @"passwd", @"pass", @"pwd", @"passphrase", @"secret", @"token",
                                        @"key", @"credential"]];
    BOOL holds = NO;
    NSArray<NSString *> *parts = [value.lowercaseString componentsSeparatedByCharactersInSet:
                                  [NSCharacterSet characterSetWithCharactersInString:@"-._"]];
    for (NSString *part in parts)
        for (NSString *word in held)
            if ([part containsString:word]) holds = YES;
    if ([value containsString:@"-"]) return YES;
    if ([value containsString:@"_"]) return !holds;
    NSSet *roots = [NSSet setWithArray:@[@"config", @"configs", @"conf", @"cfg", @"settings", @"setting", @"env",
                                         @"process", @"os", @"secrets", @"vault", @"app", @"self", @"this", @"options",
                                         @"opts", @"params", @"ctx", @"context", @"credentials", @"creds", @"keys",
                                         @"vars", @"var", @"request", @"req", @"form", @"data", @"user", @"args",
                                         @"props", @"state", @"store", @"db", @"database"]];
    return !([roots containsObject:parts.firstObject] && holds);
}

static BOOL StandsInForSecret(NSString *value) {
    static NSRegularExpression *elsewhere;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        // A plain word (letters and _, with digits only at its end), as a variable or a setting is named, or a short
        // word in capitals; a call's or a lookup's argument, such a name, quoted or not, so a secret quoted inside a
        // call (decode("…")) is never one; and a path's part, a word that may start with a dot and end in an extension (.aws, key.json, id_ed25519), so
        // a secret of letters and digits mixed is never taken for one.
        NSString *word = @"[A-Za-z_]+[0-9]*";
        NSString *argument = @"\\\\?[\"'][A-Za-z_]+[0-9]*(?:[._-][A-Za-z_]+[0-9]*)*\\\\?[\"']|"
                             @"[A-Za-z_]+[0-9]*(?:\\.[A-Za-z_]+[0-9]*)*";
        NSString *part = @"\\.?[A-Za-z_-]+[0-9]*(?:\\.[A-Za-z0-9_-]+)?", *extension = @"[A-Za-z]{2,5}";
        NSArray<NSString *> *ways = @[
            @"\\$\\{[^}]*\\}", [@"\\$" stringByAppendingString:word], @"\\{\\{.*\\}\\}", @"<[^<>]+>",
            [NSString stringWithFormat:@"%%\\(%@\\)s|%%%@%%", word, word],
            // a call or a lookup, ending the value as a quote cuts it, or closed
            [NSString stringWithFormat:@"%@(?:\\.%@)*(?:[(\\[]|\\((?:%@)?\\)|\\[(?:%@)?\\])", word, word,
                                       argument, argument],
            [NSString stringWithFormat:@"%@(?:\\.%@)+", word, word],  // a setting's dotted name
            // a short word in capitals (PASS, USER), shorter than a password is
            @"[A-Z]{1,7}",
            // a path: whole, from the home folder or this one, or relative, or a file's name with its extension
            [NSString stringWithFormat:@"(?:~|\\.{1,2})?(?:/%@){2,}/?|(?:~|\\.{1,2})?/%@\\.%@|%@(?:/%@)+/?|"
                                       @"[A-Za-z_-]+[0-9]*\\.%@", part, part, extension, part, part, extension],
        ];
        elsewhere = WholePattern([ways componentsJoinedByString:@"|"]);
    });
    // A value read up to a space keeps the sentence's own stop after it ("USER:PASS,", "1Password!"): judged without,
    // and without a closing bracket only where it opened none, so a call (getenv("API_KEY")) stays whole.
    while (value.length > 1) {
        NSString *last = [value substringFromIndex:value.length - 1];
        if (![@".,;:!?" containsString:last] && !([last isEqualToString:@")"] && ![value containsString:@"("]))
            break;
        value = [value substringToIndex:value.length - 1];
    }
    if (!value.length || WholeMatch(elsewhere, value) || CapitalsName(value)) return YES;
    if ([value containsString:@"…"]) return YES;
    if ([value rangeOfCharacterFromSet:[NSCharacterSet characterSetWithCharactersInString:@"*•"].invertedSet].location
        == NSNotFound)
        return YES;
    return SampleWords(value);
}

// What a secret's name says it is, by the secret word it ends in, for the words a refusal says.
static NSString *SecretWordSays(NSString *word) {
    NSString *plain = [[word.lowercaseString stringByReplacingOccurrencesOfString:@"_" withString:@""]
                       stringByReplacingOccurrencesOfString:@"-" withString:@""];
    NSDictionary *says = @{@"password": @"a password", @"passwd": @"a password", @"pass": @"a password",
                           @"pwd": @"a password", @"passphrase": @"a passphrase", @"secret": @"a secret",
                           @"secretkey": @"a secret key", @"secretkeybase": @"a secret key", @"token": @"a token",
                           @"apikey": @"an API key", @"accesskey": @"an access key", @"privatekey": @"a private key",
                           @"authkey": @"a key", @"credential": @"credentials", @"credentials": @"credentials"};
    return says[plain] ?: @"a secret";
}

// A value that's what a secret's name is set to in code, never a secret: fetch's credentials ("same-origin",
// "include", "omit"), and a form's rules for a password field ("required|min:8").
static BOOL SettingWords(NSString *word, NSString *value) {
    static NSRegularExpression *rules;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        rules = WholePattern(@"[a-z_]+(?::[^|\\s]*)?(?:\\|[a-z_]+(?::[^|\\s]*)?)+");
    });
    if ([word.lowercaseString hasPrefix:@"credential"] &&
        [@[@"same-origin", @"include", @"omit"] containsObject:value.lowercaseString])
        return YES;
    return WholeMatch(rules, value);
}

// A quoted value that's words a form or a page shows beside a password field ("Enter your password", "Invalid
// token"), never a secret: two or more words, the first of a few such a label starts with.
static BOOL Label(NSString *quote, NSString *value) {
    if (!quote.length || ![value containsString:@" "]) return NO;
    NSString *first = [value componentsSeparatedByString:@" "].firstObject.lowercaseString;
    if (![@[@"enter", @"type", @"your", @"please", @"confirm", @"repeat", @"choose", @"new", @"current", @"old",
            @"invalid", @"wrong", @"incorrect", @"forgot", @"reset", @"show", @"hide", @"change", @"missing",
            @"no", @"re-enter"] containsObject:first])
        return NO;
    // And it names the field, so a passphrase that only starts with such a word ("new moon rising") still counts.
    return [value rangeOfString:@"\\b(?:password|passphrase|passcode|pin|token|secret|key|code|credentials?)\\b"
                        options:NSRegularExpressionSearch | NSCaseInsensitiveSearch].location != NSNotFound;
}

// A quoted value that's a sentence ("Keep this between us"), never a secret: three words or more, two of them the small
// words sentences are made of, which a passphrase of random words (correct horse battery staple) hardly ever has.
static BOOL Sentence(NSString *quote, NSString *value) {
    if (!quote.length) return NO;
    NSArray<NSString *> *words = [value.lowercaseString componentsSeparatedByCharactersInSet:
                                  NSCharacterSet.letterCharacterSet.invertedSet];
    NSSet *small = [NSSet setWithArray:@[@"the", @"a", @"an", @"this", @"that", @"is", @"are", @"was", @"be", @"to",
                                         @"of", @"in", @"on", @"at", @"for", @"with", @"between", @"and", @"or",
                                         @"but", @"us", @"we", @"you", @"it", @"our", @"not", @"do", @"if", @"from"]];
    NSUInteger count = 0, smalls = 0;
    for (NSString *word in words) {
        if (!word.length) continue;
        count++;
        if ([small containsObject:word]) smalls++;
    }
    return count >= 3 && smalls >= 2;
}

// The value a name is set to, from `start` in `text`: in quotes, to its closing quote, on the same line (`quote` is
// the opening one, maybe escaped, as JSON inside JSON has it); without, to the first space or sign a value never runs
// over.
static NSRange SetValue(NSString *text, NSUInteger start, NSString *quote) {
    NSUInteger end = start, length = text.length;
    if (quote.length) {
        while (end < length) {
            unichar c = [text characterAtIndex:end];
            if (c == '\n' || c == '\r') break;
            if ([text compare:quote options:NSLiteralSearch range:NSMakeRange(end, MIN(quote.length, length - end))]
                    == NSOrderedSame &&
                (quote.length > 1 || end == start || [text characterAtIndex:end - 1] != '\\'))
                break;
            end++;
        }
        return NSMakeRange(start, end - start);
    }
    NSCharacterSet *stops = [NSCharacterSet characterSetWithCharactersInString:@" \t\r\n\"'`,;{}\\"];
    while (end < length && ![stops characterIsMember:[text characterAtIndex:end]]) end++;
    return NSMakeRange(start, end - start);
}

// A name that says it's secret, set to a value of 8 characters or more, as a settings file, a .env or JSON has it
// (DB_PASSWORD=…, "client_secret": "…"): what it is and the name it was set as ("a password set as DB_PASSWORD"), or
// nil. The name must end in its secret word, so a count's name (tokens, max_tokens, lastTokens) or a word that only
// starts with one (tokenizer) never counts, and pass and pwd count only as a name's own part (DB_PASS, not bypass). The
// value is on the name's own line: a name left empty never takes the next line for its value. It's set with =, : or =>
// (PHP's and Ruby's). Fewer names than Keys' own judging, as a match here refuses at once.
static NSString *SecretByName(NSString *text, NSRange all) {
    static NSRegularExpression *set;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        set = Pattern(@"(?i)\\b([A-Za-z0-9_.-]*(password|passwd|passphrase|secret[_-]?key[_-]?base|secret[_-]?key|"
                      @"secret|token|api[_-]?key|access[_-]?key|private[_-]?key|auth[_-]?key|credentials?|"
                      @"(?<![A-Za-z0-9])(?:pass|pwd)))\\b(?:\\\\?[\"'])?[ \\t]*(=>|[:=])[ \\t]*(\\\\?[\"'])?");
    });
    // Words after a colon, unquoted, are a sentence ("credentials: user-provided", "token: refreshed-daily"), never a
    // value: so a value of letters and dashes only counts only where it's set (=, =>) or given in quotes, or where it's
    // all a line of YAML says (password: hunterTwo).
    static NSCharacterSet *wordy, *notLetters;
    static dispatch_once_t words;
    dispatch_once(&words, ^{
        NSMutableCharacterSet *letters = [NSMutableCharacterSet letterCharacterSet];
        notLetters = letters.invertedSet;
        [letters addCharactersInString:@"-_."];
        wordy = letters.invertedSet;
    });
    __block NSString *found = nil;
    [set enumerateMatchesInString:text options:0 range:all
                       usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
        NSRange quoteAt = [match rangeAtIndex:4];
        NSString *quote = quoteAt.location == NSNotFound ? @"" : [text substringWithRange:quoteAt];
        NSRange valueAt = SetValue(text, NSMaxRange(match.range), quote);
        // A call or a lookup a quote cut short (decode("…"), os.environ["…"]) is read with its quoted argument, so a
        // secret quoted inside one is judged with it.
        NSUInteger after = NSMaxRange(valueAt);
        NSString *last = valueAt.length ? [text substringWithRange:NSMakeRange(after - 1, 1)] : @"";
        if (!quote.length && ([last isEqualToString:@"("] || [last isEqualToString:@"["])) {
            for (NSString *inner in @[@"\\\"", @"\\'", @"\"", @"'"]) {
                if (after + inner.length > text.length ||
                    ![[text substringWithRange:NSMakeRange(after, inner.length)] isEqualToString:inner])
                    continue;
                NSRange argument = SetValue(text, after + inner.length, inner);
                NSUInteger end = MIN(NSMaxRange(argument) + inner.length, text.length);
                if (end < text.length && [@")]" containsString:[text substringWithRange:NSMakeRange(end, 1)]]) end++;
                valueAt = NSMakeRange(valueAt.location, end - valueAt.location);
                break;
            }
        }
        NSString *value = [text substringWithRange:valueAt];
        NSString *word = [text substringWithRange:[match rangeAtIndex:2]];
        NSString *separator = [text substringWithRange:[match rangeAtIndex:3]];
        BOOL passphrase = Passphrase(word, value);
        if (value.length < 8 || (!passphrase && StandsInForSecret(value)) || SettingWords(word, value) ||
            Label(quote, value) ||
            Sentence(quote, value))
            return;
        // After a colon, unquoted, as prose writes it: a password manager's name or an email address in a sentence says
        // where it's kept or who has it, never what it is. Set with = or quoted, either still counts.
        NSString *trimmed = [value stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:
                                                                    @".,;:!?)"]];
        NSString *rest = [text substringFromIndex:NSMaxRange(valueAt)];
        BOOL sentence = [rest rangeOfString:@"^[ \\t]+[A-Za-z]" options:NSRegularExpressionSearch].location !=
                        NSNotFound;
        if ([separator isEqualToString:@":"] && !quote.length &&
            (ManagerName(trimmed) || (ProseEmail(trimmed) && sentence)))
            return;
        // Words are words as a sentence has them: lowercase, or with one capital first. Capitals and a mix of cases
        // (ZHTEJKBRMQI, tDFJaFFltFbW) are a value's, never a sentence's; nor is a passphrase (Passphrase).
        BOOL plainWords = [value rangeOfCharacterFromSet:wordy].location == NSNotFound;
        for (NSString *part in [value componentsSeparatedByCharactersInSet:
                                [NSCharacterSet characterSetWithCharactersInString:@"-_."]])
            if (part.length && [part rangeOfString:@"^[A-Z]?[a-z]+$" options:NSRegularExpressionSearch].location ==
                NSNotFound)
                plainWords = NO;
        if (passphrase) plainWords = NO;
        if ([separator isEqualToString:@":"] && !quote.length && plainWords) {
            // A line of its own, in a file or in a JSON string, where it may start after the string's quote or an
            // escaped line break, and end before them.
            NSString *before = [text substringToIndex:[match rangeAtIndex:1].location];
            NSString *after = [text substringFromIndex:NSMaxRange(valueAt)];
            // pass and pwd on their own say too little there ("pass: everything" is a test's, not a password).
            NSString *named = [text substringWithRange:[match rangeAtIndex:1]].lowercaseString;
            BOOL bare = [named isEqualToString:word.lowercaseString];
            BOOL yaml = !(bare && [@[@"pass", @"pwd"] containsObject:word.lowercaseString]) &&
                        [value rangeOfCharacterFromSet:notLetters].location == NSNotFound &&
                        [before rangeOfString:@"(?:^|[\\r\\n\"]|\\\\[nr])[ \\t]*$"
                                      options:NSRegularExpressionSearch].location != NSNotFound &&
                        [after rangeOfString:@"^[ \\t]*(?:$|[\\r\\n\"]|\\\\[nr\"])"
                                     options:NSRegularExpressionSearch].location != NSNotFound;
            if (!yaml) return;
        }
        // The name is said only while it's plainly a name: letters and _, with digits only at its end, so nothing of a
        // value or a key can come back in it.
        NSString *name = [text substringWithRange:[match rangeAtIndex:1]];
        NSString *what = SecretWordSays(word);
        BOOL bare = [name.lowercaseString isEqualToString:word.lowercaseString];
        BOOL plain = [name rangeOfString:@"^[A-Za-z_]+[0-9]*$" options:NSRegularExpressionSearch].location != NSNotFound;
        BOOL named = name.length <= 40 && !bare && plain;
        found = named ? [NSString stringWithFormat:@"%@ set as %@", what, name]
              : bare && [separator isEqualToString:@"=>"] ? [what stringByAppendingString:@" set with =>"] : what;
        *stop = YES;
    }];
    return found;
}

// The passwords a database or a service on this Mac is set up with by default, or in a sample: an address to this Mac
// with one of these, or its user's own name, is its own sign-in, never a secret. Any other password counts there too,
// as a tunnel to a production database is reached at localhost.
static BOOL DefaultPassword(NSString *password, NSString *user) {
    static NSSet<NSString *> *defaults;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        defaults = [NSSet setWithArray:@[@"postgres", @"password", @"root", @"admin", @"secret", @"test", @"testing",
                                         @"dev", @"development", @"pass", @"mysql", @"redis", @"guest", @"changeme",
                                         @"example", @"user", @"demo", @"default", @"local", @"docker", @"mongo",
                                         @"rabbitmq", @"minio", @"minioadmin", @"keycloak"]];
    });
    return [password isEqualToString:user] || [defaults containsObject:password.lowercaseString] ||
           SampleWords(password);
}

// A link with a password in it, as a database's or a git remote's address has one (postgres://app:…@host), its slashes
// maybe escaped as JSON writes them (postgres:\/\/…). A sign-in that only stands in for one isn't: the password its
// user's own name (postgres:postgres), a stand-in (${DB_PASSWORD}), a default one to this Mac (localhost), or Docker's
// image pin (docker://alpine:3.18@sha256:…), where what's before the @ is a version. The user may be left out, as
// Redis's addresses have it (redis://:…@host).
static BOOL SecretInLink(NSString *text, NSRange all) {
    static NSRegularExpression *link;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        link = Pattern(@"\\b([A-Za-z][A-Za-z0-9+.-]*):(?:\\\\*/){2}([^/\\\\\\s:@\"']*):([^/\\\\\\s@\"']+)@"
                       @"([^/\\\\\\s\"'?#]*)");
    });
    __block BOOL found = NO;
    [link enumerateMatchesInString:text options:0 range:all
                        usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
        NSString *scheme = [text substringWithRange:[match rangeAtIndex:1]].lowercaseString;
        NSString *user = [text substringWithRange:[match rangeAtIndex:2]];
        NSString *password = [text substringWithRange:[match rangeAtIndex:3]];
        NSString *host = [[text substringWithRange:[match rangeAtIndex:4]].lowercaseString
                          componentsSeparatedByString:@":"].firstObject;
        if ([scheme isEqualToString:@"docker"] && [host isEqualToString:@"sha256"]) return;
        if (StandsInForSecret(password) || [password isEqualToString:user]) return;
        if ([@[@"localhost", @"127.0.0.1", @"[", @"0.0.0.0"] containsObject:host ?: @""] &&
            DefaultPassword(password, user))
            return;
        found = *stop = YES;
    }];
    return found;
}

// A sign-in given to a command: curl's -u or --user name:password, and mysql's -p with the password joined on
// (-pQ4m…; -p alone asks for it). A stand-in ($DB_PASSWORD) isn't one. What it was given to, or nil.
static NSString *SecretInCommand(NSString *text, NSRange all) {
    static NSRegularExpression *curl, *mysql;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        curl = Pattern(@"\\bcurl\\b[^\\n]*?\\s(?:-u[ \\t]*|--user(?:[ \\t]+|=))(?:\\\\?[\"'])?([^\\s:\"'\\\\]*):"
                       @"([^\\s\"'\\\\]+)");
        // mysql's own -p: no sentence between them, a ": " or ", " before a word rather than an option (": ssh -p2222",
        // ", pg_dump -p5432" are another command's port), though a quoted part ("select a, b") is skipped whole; never
        // find's -print. Its port is -P, so digits alone are a password.
        mysql = Pattern(@"\\bmysql(?:dump|admin|import|sh)?\\b(?:\"[^\"\\n]*\"|'[^'\\n]*'|"
                        @"(?![:,]\\s+(?!-))[^\\n;|&\"'])*?\\s-p(?:\\\\?[\"'])?(?!r(?:int|une)\\b)"
                        @"([^\\s\"'\\\\;|&,.:!?()-][^\\s\"'\\\\;|&]*)");
    });
    for (NSTextCheckingResult *match in [curl matchesInString:text options:0 range:all]) {
        NSString *user = [text substringWithRange:[match rangeAtIndex:1]];
        NSString *password = [text substringWithRange:[match rangeAtIndex:2]];
        // Both in capitals is a pair of stand-ins (USER:PASSWORD) where the password's half is a word for one, or as
        // short as a word is: never a long run of capitals (ADMIN:QWERTYUIOPASDF).
        NSString *bare = [password stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:
                                                                    @".,;:!?)"]];
        BOOL capitals = [user rangeOfString:@"^[A-Z]+$" options:NSRegularExpressionSearch].location != NSNotFound &&
                        [bare rangeOfString:@"^[A-Z]+$" options:NSRegularExpressionSearch].location != NSNotFound &&
                        (bare.length <= 8 || [@[@"PASSWORD", @"PASSPHRASE", @"PASSWD", @"SECRET", @"TOKEN", @"APIKEY"]
                                              containsObject:bare]);
        if (!StandsInForSecret(password) && ![password isEqualToString:user] && !capitals)
            return @"a password given to curl";
    }
    for (NSTextCheckingResult *match in [mysql matchesInString:text options:0 range:all]) {
        NSString *password = [text substringWithRange:[match rangeAtIndex:1]];
        // A port pair (-p3306:3306) is docker's or podman's, where one of them comes first on the line.
        NSRange line = [text lineRangeForRange:NSMakeRange([match rangeAtIndex:1].location, 0)];
        NSString *before = [text substringWithRange:NSMakeRange(line.location, [match rangeAtIndex:1].location -
                                                                line.location)];
        if ([password rangeOfString:@"^[0-9]+:[0-9]+" options:NSRegularExpressionSearch].location != NSNotFound &&
            [before rangeOfString:@"\\b(?:docker|podman)\\b" options:NSRegularExpressionSearch].location != NSNotFound)
            continue;
        if (!StandsInForSecret(password)) return @"a password given to mysql";
    }
    return nil;
}

// A Basic sign-in, as a header has it: "Basic " (in any case, as HTTP takes it) and a name and its password in base64,
// with or without its padding, which decodes to name:password. Words after "Basic" that aren't base64 of that shape
// ("Basic information") never count.
static BOOL BasicSignIn(NSString *text, NSRange all) {
    static NSRegularExpression *basic;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        basic = Pattern(@"\\b(?i:basic)\\s+([A-Za-z0-9+/]{8,}={0,2})");
    });
    __block BOOL found = NO;
    [basic enumerateMatchesInString:text options:0 range:all
                         usingBlock:^(NSTextCheckingResult *match, NSMatchingFlags flags, BOOL *stop) {
        NSString *encoded = [text substringWithRange:[match rangeAtIndex:1]];
        while (encoded.length % 4) encoded = [encoded stringByAppendingString:@"="];
        NSData *data = [[NSData alloc] initWithBase64EncodedString:encoded options:0];
        NSString *pair = data ? [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding] : nil;
        NSRange colon = pair ? [pair rangeOfString:@":"] : NSMakeRange(NSNotFound, 0);
        if (colon.location == NSNotFound || colon.location == 0 || NSMaxRange(colon) >= pair.length) return;
        found = *stop = YES;
    }];
    return found;
}

// What follows Bearer or token in a header, 8 characters or more, when it's a token: anything but a variable's name in
// capitals (YOUR_API_TOKEN_HERE) or a word, as a sentence has one ("Bearer authentication", "token required"), 15
// letters at most, as letters alone past that are a token's (qzvxkplmrtywhjsd).
static BOOL HeaderToken(NSString *token) {
    if (CapitalsName(token)) return NO;
    return token.length > 15 ||
           [token rangeOfString:@"^[A-Z]?[a-z]+$" options:NSRegularExpressionSearch].location == NSNotFound;
}

NSString *SecretShape(NSString *text) {
    // Each service's own shape, known by how it starts, with what a refusal calls it.
    static NSArray<NSArray *> *shapes;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSArray<NSArray *> *each = @[
            @[@"\\bsk-[A-Za-z0-9_-]{20,}", @"an API key"],                     // OpenAI's, Anthropic's, others'
            @[@"\\bgh[pousr]_[A-Za-z0-9]{20,}", @"a GitHub token"],
            @[@"\\bgithub_pat_[A-Za-z0-9_]{20,}", @"a GitHub token"],
            @[@"\\bAKIA[0-9A-Z]{16}", @"an AWS access key"],
            @[@"-----BEGIN [A-Z ]*PRIVATE KEY-----", @"a private key"],   // its first line
            @[@"\\bxox[abprs]-[A-Za-z0-9-]{10,}", @"a Slack token"], @[@"\\bxapp-[A-Za-z0-9-]{10,}", @"a Slack token"],
            @[@"\\b[sr]k_(live|test)_[A-Za-z0-9]{16,}", @"a Stripe key"],
            @[@"\\bAIza[0-9A-Za-z_-]{30,}", @"a Google API key"],
            @[@"\\bGOCSPX-[A-Za-z0-9_-]{20,}", @"a Google client secret"],
            @[@"\\bglpat-[A-Za-z0-9_-]{20,}", @"a GitLab token"],
            @[@"\\bnpm_[A-Za-z0-9]{30,}", @"an npm token"],
            @[@"\\bhf_[A-Za-z0-9]{30,}", @"a Hugging Face token"],
            @[@"\\bSG\\.[A-Za-z0-9_-]{16,}\\.[A-Za-z0-9_-]{16,}", @"a SendGrid key"],
            // As a header has it, never a variable's name in capitals (YOUR_GITHUB_TOKEN): the token, its first group,
            // is judged by HeaderToken.
            @[@"\\b(?i:bearer)\\s+([A-Za-z0-9._~+/=-]{8,})", @"a bearer token", @YES],
            @[@"\\b(?i:authorization)[\"']?\\s*[:=]\\s*[\"']?(?i:token)\\s+([A-Za-z0-9._~+/=-]{8,})", @"a token",
              @YES],
            @[@"\\beyJ[A-Za-z0-9_-]{10,}\\.[A-Za-z0-9_-]{10,}\\.[A-Za-z0-9_-]{10,}", @"a JWT sign-in token"],
            @[@"hooks\\.slack\\.com\\\\*/services\\\\*/T[A-Z0-9]+\\\\*/B[A-Z0-9]+\\\\*/[A-Za-z0-9]{16,}", @"a Slack webhook"],
        ];
        NSMutableArray *made = [NSMutableArray array];
        for (NSArray *shape in each) {
            NSRegularExpression *pattern = [NSRegularExpression regularExpressionWithPattern:shape[0] options:0 error:nil];
            [made addObject:shape.count > 2 ? @[pattern, shape[1], shape[2]] : @[pattern, shape[1]]];
        }
        shapes = made;
    });
    if (![text isKindOfClass:NSString.class] || !text.length) return nil;
    NSRange all = NSMakeRange(0, text.length);
    for (NSArray *shape in shapes) {
        BOOL judged = shape.count > 2;
        for (NSTextCheckingResult *match in [(NSRegularExpression *)shape[0] matchesInString:text options:0 range:all])
            if (!judged || HeaderToken([text substringWithRange:[match rangeAtIndex:1]])) return shape[1];
    }
    NSString *byName = SecretByName(text, all);
    if (byName) return byName;
    if (SecretInLink(text, all)) return @"a password in a link";
    NSString *inCommand = SecretInCommand(text, all);
    if (inCommand) return inCommand;
    if (BasicSignIn(text, all)) return @"a Basic sign-in";
    return nil;
}

BOOL LooksLikeSecret(NSString *text) {
    return SecretShape(text) != nil;
}

NSArray<NSDictionary *> *ReplyParts(NSString *reply) {
    NSMutableArray *parts = [NSMutableArray array], *prose = [NSMutableArray array], *code = nil;
    NSString *fence = nil, *lang = nil;
    void (^keepProse)(void) = ^{
        NSString *words = [[prose componentsJoinedByString:@"\n"]
                           stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (words.length) [parts addObject:@{@"prose": words}];
        [prose removeAllObjects];
    };
    NSString *text = [reply isKindOfClass:NSString.class] ? reply : @"";
    for (NSString *line in [text componentsSeparatedByString:@"\n"]) {
        NSString *bare = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!fence && ([bare hasPrefix:@"```"] || [bare hasPrefix:@"~~~"])) {
            keepProse();
            fence = [bare substringToIndex:3];
            lang = [[bare substringFromIndex:3] stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
            code = [NSMutableArray array];
        } else if (fence && [bare hasPrefix:fence]
                   && ![[bare substringFromIndex:3] stringByTrimmingCharactersInSet:
                        [NSCharacterSet characterSetWithCharactersInString:[fence substringToIndex:1]]].length) {
            [parts addObject:@{@"code": [code componentsJoinedByString:@"\n"], @"lang": lang ?: @""}];
            fence = nil;
            code = nil;
        } else if (fence) {
            [code addObject:line];
        } else {
            [prose addObject:line];
        }
    }
    if (fence) [parts addObject:@{@"code": [code componentsJoinedByString:@"\n"], @"lang": lang ?: @""}];
    keepProse();
    return parts;
}
