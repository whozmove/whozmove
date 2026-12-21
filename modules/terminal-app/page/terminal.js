// macOS's Terminal module's way past its note once you've refused Whozmove leave to control Terminal: the note's
// button, Open Automation Settings, opens that pane in System Settings, where you allow it (terminalAutomationSettings).
// It takes you out of the panel (`out`), so its button has the mark Take Me There has.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

core.noteWays.terminalAutomation = Object.assign(() => native({ type: 'terminalAutomationSettings' }), { out: true });
