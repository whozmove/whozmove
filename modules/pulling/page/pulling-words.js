// What pulling's part of the new conversation card says, as plain functions (page/pulling.js draws it).
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

// Give to Whozmove at the start of the card's foot, before Start, from what the app said of the card's ticket
// ({offered, line, button, warn, busy}): its line, said as a warning when it's why it couldn't, and its button, which
// waits while the label is being made; nothing where it isn't offered (no levels here, or a tracker that can't).
function pullingGiveHTML(said) {
  if (!said?.offered || !said.line) return '';
  return `<span class="pu-give-line${said.warn ? ' warn' : ''}">${esc(said.line)}</span>`
    + (said.button ? `<button class="button small pu-give"${said.busy ? ' disabled' : ''}>${esc(said.button)}</button>`
      : '');
}
