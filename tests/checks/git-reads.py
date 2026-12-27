# One of tests/checks.sh's rules, run in its one Python process after tests/checks/common.py, with what that makes.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
import os, re

# Whozmove's own git runs nothing a project names: every checkout is read through app/shared/GitReads.h, so plain git
# (RunGit) is only for the print runs that make a checkout of their own, and only the files that run git by its path
# ask for it. And a file that starts gh, Betterleaks or claude, which run git themselves, gives them its settings.
PLAIN_GIT = {"app/shared/Git.m", "app/shared/Git.h", "app/core/main.m", "modules/claude-code/app/ClaudeCodePrints.m"}
GIT_BY_PATH = {"app/shared/Git.m", "app/shared/GitReads.m", "app/shared/Processes.m", "app/shared/Processes.h"}
RUNS_GIT = re.compile(r"RunTool(?:Within)?\(gh, .*root|BetterleaksArguments\(major, mode|= ClaudeCandidates\(")
# Puts Whozmove's hooks into Claude Code, in no project's folder.
NO_PROJECT = {"modules/claude-code/app/PluginInstall.m"}
for top in ("app", "parts", "modules"):
    for folder, folders, files in os.walk(top):
        folders.sort()
        for name in sorted(files):
            path = os.path.join(folder, name)
            if not name.endswith((".m", ".h")):
                continue
            text = open(path, encoding="utf-8", errors="replace").read()
            code = re.sub(r"//[^\n]*", "", text)
            if path not in PLAIN_GIT and re.search(r"\bRunGit\(", code):
                problems.append("%s runs plain git: read a checkout with GitRead (app/shared/GitReads.h)" % path)
            if path not in GIT_BY_PATH and re.search(r"\bDeveloperToolsGit\(|\"/usr/bin/git\"", code):
                problems.append("%s runs git by its path: read a checkout with GitRead (app/shared/GitReads.h)" % path)
            if name.endswith(".m") and path not in NO_PROJECT and not name.endswith("Prints.m") \
                    and RUNS_GIT.search(re.sub(r"\s+", " ", code)) and not re.search(r"GitRead(?:Only)?Environment\(", code):
                problems.append("%s starts a program that runs git without GitReadEnvironment (app/shared/GitReads.h)" % path)
