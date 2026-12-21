// The iTerm2 module's way past its note once you've refused Whozmove leave to control iTerm2: the note's button, Open
// Automation Settings, opens that pane in System Settings, where you allow it (iterm2AutomationSettings). It takes you
// out of the panel (`out`), so its button has the mark Take Me There has.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

core.noteWays.iterm2Automation = Object.assign(() => native({ type: 'iterm2AutomationSettings' }), { out: true });
