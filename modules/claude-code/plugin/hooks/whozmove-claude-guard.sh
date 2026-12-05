#!/bin/sh
# Whozmove's guard hook, on UserPromptSubmit: a message you send with a key in it, held back while Keys' Hold back
# messages with keys is on (whozmove-claude-guard.py). Most messages are sent with it off, so it looks for Whozmove's
# flag first, and ends at once without starting Python while there's none. The flag's folder must match AppDir in
# app/shared/Files.m.
# Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later
[ -e "$HOME/Library/Application Support/Whozmove/guard/hold" ] || exit 0
exec python3 -I "$(dirname "$0")/whozmove-claude-guard.py"
