// The Claude Code module's way past why a session in the background can't be shown in a new tab (its id can't go into
// a command): the note's button, Find Its Id in a New Tab, asks the app to open a tab in its folder that lists those
// sessions with their ids (findInBackground). It takes you out of the panel (`out`), so its button has the mark Take Me
// There has.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

core.noteWays.findInBackground = Object.assign(
  (s) => native({ type: 'findInBackground', sessionId: s.sessionId }), { out: true });
