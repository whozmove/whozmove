// Pulling on the page: Give to Whozmove, its part of the new conversation card (core.startCardParts). With a ticket on
// the card (core.cardTicket, the tickets module's), it asks the app what giving it would do (pullingGiveAsk), draws
// that at the start of the card's foot, and sends your press (pullingGive); once the ticket is labelled, the card
// closes, and the line under the header says when it starts. The app reads, labels and decides (PullingModule.m).
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

// The card's ticket and folder last asked about, by its number, and what the app said of it: { k, asked, said }.
moduleState({ pullingGive: null });
let pullingAsked = 0, pullingApi = null;

core.startCardParts.push({
  name: 'pulling',
  foot(card, api) {
    pullingApi = api;
    const t = core.cardTicket();
    if (!t?.key || !card?.folder) {
      state.pullingGive = null;
      return '';
    }
    const k = [card.folder, t.tracker, t.site, t.key].join('\n');
    if (state.pullingGive?.k !== k) {
      state.pullingGive = { k, asked: ++pullingAsked, said: null };
      native({ type: 'pullingGiveAsk', asked: state.pullingGive.asked, folder: card.folder, tracker: t.tracker,
               site: t.site, key: t.key });
    }
    return pullingGiveHTML(state.pullingGive.said);
  },
  // Your press of its button (Give to Whozmove, Take It for Whozmove, Try Again or Sign In Again, with what it does):
  // waits for the app's answer, and is sent only for the ticket it was asked about.
  press(target, card) {
    if (!target.closest('.pu-give')) return false;
    const g = state.pullingGive, t = core.cardTicket();
    if (!g?.said?.button || g.said.busy || !t?.key || !card?.folder) return true;
    g.said = { ...g.said, busy: true };
    pullingApi?.refresh();
    native({ type: 'pullingGive', asked: g.asked, act: g.said.act || 'give', folder: card.folder, tracker: t.tracker,
             site: t.site, key: t.key });
    return true;
  },
});
core.pointerTargets.push('.pu-give');

// The app's answer, for the last ask only: what giving it would do, or that it's given, which closes the card.
window.pullingGiveSaid = (said) => {
  const g = state.pullingGive;
  if (!g || !said || said.asked !== g.asked) return;
  if (said.given) {
    state.pullingGive = null;
    return pullingApi?.close();
  }
  g.said = said;
  pullingApi?.refresh();
};
