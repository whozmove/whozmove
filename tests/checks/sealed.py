# One of tests/checks.sh's rules, run in its one Python process after tests/checks/common.py, with what that makes.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
import os, re

# The seal on what you've allowed (app/shared/Sealed.h). Each call is made only where it may be, outside a print run's
# own function (static int Print…), which the tests run in a throwaway home:
# - SealedUseTheKeychain only as the app itself starts (AppDelegate), so a print run never uses the real Keychain;
# - SealedWrite and SealedRemove only by the owners of the files it seals, so nothing else writes a file that would
#   count, or changes which copy of one is the latest;
# - SealedLookNow only in a print run.
# And Sealed itself never asks you anything, and never uses a keychain in a print run in your own home: it reads the key
# only quietly, keeps a new one only inside KeychainQuietly, clears an entry only quietly, and makes a new key at most
# once a launch.
ALLOWED = {
    r"\bSealedUseTheKeychain\(": ("app/core/AppDelegate.m",),
    r"\bSealed(Write|Remove)\(": ("app/core/Allowed.m", "modules/deploy/app/Deploys.m"),
    r"\bSealedLookNow\(": (),
}
WHY = {
    r"\bSealedUseTheKeychain\(": "uses the real Keychain: only the app as it starts may (AppDelegate)",
    r"\bSealed(Write|Remove)\(": "writes or takes away a sealed file: only the files' owners may (Allowed, Deploy)",
    r"\bSealedLookNow\(": "looks at the key at once: only a print run may",
}
for path in native:
    path = os.path.normpath(path)
    if path.startswith("app/shared/Sealed."):
        continue
    printing = False
    for number, line in enumerate(open(path, encoding="utf-8"), 1):
        if re.match(r"static int Print\w*\(", line) and not line.rstrip().endswith(";"):
            printing = True
        elif line.startswith("}"):
            printing = False
        if printing or line.lstrip().startswith("//"):
            continue
        for pattern, places in ALLOWED.items():
            if re.search(pattern, line) and path not in places:
                problems.append("%s:%d %s" % (path, number, WHY[pattern]))

sealed = open("app/shared/Sealed.m", encoding="utf-8").read()
if "gTheApp || KeychainStandInPath() != nil" not in sealed:
    problems.append("app/shared/Sealed.m: a run that isn't the app's own must use a keychain only in a throwaway home "
                    "(UsesAKeychain), so a print run in your own home never makes, reads or uses the key")
for number, line in enumerate(sealed.splitlines(), 1):
    if line.lstrip().startswith("//"):
        continue
    if re.search(r"\bKeychain(Read|Forget)\(", line):
        problems.append("app/shared/Sealed.m:%d may bring up macOS's box: Sealed reads and clears the Keychain only "
                        "quietly (KeychainReadQuietly, KeychainForgetQuietly)" % number)
    if re.search(r"\bKeychainKeepAfresh\(", line) and "KeychainQuietly(^{" not in line:
        problems.append("app/shared/Sealed.m:%d keeps a key where macOS could ask first: only inside KeychainQuietly"
                        % number)
look = sealed[sealed.find("static void Look(void) {"):]
look = look[:look.find("\n}\n")]
if not ("if (failed) {" in look and "if (gKey) {" in look and look.rstrip().endswith("MakeNewKey(found);")):
    problems.append("app/shared/Sealed.m: a new key is made only while none is in hand in this run, so at most once a "
                    "launch, and never while the Keychain is locked or a look failed (Look)")
