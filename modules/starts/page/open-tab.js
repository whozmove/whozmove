// A session's ask for a new tab, on the page: it waits on the asking row (row.tabAsk, from the app) for your Open or
// Not Now, after the process note's card. The app checks where it opens and opens it at your press only
// (TabOpener.m); this draws what it's told (tab-words.js) and sends your press.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

const tabAskKey = (sid, t) => `tabask:${sid}:${t.at}:${tabAskState(t)}`;

// After the process note's card (28), as a question about the session's own work comes first.
core.rowCards.push({
  name: 'tabAsk', order: 29,
  wants: (row) => !!row.s.tabAsk?.words,
  html: (row) => {
    // Kept by when it was asked and what it shows, so a press can't land on a card that has just changed to another
    // ask, or from Open to Try Again.
    const t = row.s.tabAsk;
    state.shownAt[tabAskKey(row.s.sessionId, t)] ??= Date.now();
    return tabAskHTML(row.s.sessionId, t);
  },
  away: (row) => {
    for (const key of Object.keys(state.shownAt))
      if (key.startsWith(`tabask:${row.s.sessionId}:`)) delete state.shownAt[key];
  },
});
core.presses.push(['.perm[data-tabask]', (card, e) => {
  const button = e.target.closest('button[data-act]'), sid = card.dataset.tabask;
  if (!button) return;
  e.preventDefault();
  if (justShown(`tabask:${sid}:${card.dataset.at}:${card.dataset.state}`)) return;
  native({ type: 'tabAnswer', sessionId: sid, at: Number(card.dataset.at), act: button.dataset.act });
}]);
core.pointerTargets.push('.ot-ask button');
core.forgotten.prefixes.push('tabask');

// Pressed, the card takes the keys as a request does: Return is Open (or Try Again), and Esc lets the keyboard go,
// answering nothing. Nothing else on it takes a key. While it opens, and once its folder has changed, only Not Now is
// there, so Return has nothing to press and the card takes no keys.
const tabAskKeyed = (card) => !['opening', 'changed'].includes(card.dataset.state);
core.keyCards.push({
  card: '.perm[data-tabask]:not([data-state="opening"]):not([data-state="changed"])',
  id: (card) => `tabask:${card.dataset.tabask}:${card.dataset.at}:${card.dataset.state}`,
  open: tabAskKeyed,
  takes: (card, target) => !target.closest('button'),
  key: () => false,
});
