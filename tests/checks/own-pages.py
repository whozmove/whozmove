# One of tests/checks.sh's rules, run in its one Python process after tests/checks/common.py, with what that makes.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
import os, re

# Whozmove's own pages load only through LoadOwnPage (app/shared/OwnFiles.h), which checks its files first. A Browser
# shows other pages, none of which talks to the app. And each page that loads so asks OwnPageMoveFor where it may go, or
# Reload would load it unchecked.
LOADS = {"app/shared/OwnFiles.m", "parts/pane/app/Browser.m"}
for path in native:
    path = os.path.normpath(path)
    if path in LOADS:
        continue
    for number, line in enumerate(open(path, encoding="utf-8"), 1):
        if re.search(r"\[[^\]]*\bload(FileURL|FileRequest|HTMLString|Request|Data):", re.sub(r"//.*", "", line)):
            problems.append("%s:%d loads a page itself: load Whozmove's own with LoadOwnPage (app/shared/OwnFiles.h)"
                            % (path, number))
    code = re.sub(r"//[^\n]*", "", open(path, encoding="utf-8").read())
    if "LoadOwnPage(" in code and "OwnPageMoveFor(" not in code:
        problems.append("%s loads a page of Whozmove's own without asking OwnPageMoveFor (app/shared/OwnFiles.h) where "
                        "it may go" % path)
