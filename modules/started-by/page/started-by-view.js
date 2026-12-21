// Main sessions and what they start, drawn (the rules are started-by.js's): each family together in the list, a
// helper a little in under its main session, the chevron at the end of the main session's title line, which a press
// folds or opens, an ended helper as one grey line, and a row made for one that ended with no row of its own, which a
// press takes to its main session.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

moduleState({
  helperSeen: {},  // what the page remembers of each helper it has seen, by id (rememberHelpers), in its memory only
  helpersShut: store.get('helpersShut', {}),  // a main session's id -> true while its helpers are folded
  helperNames: {},  // a main session's id -> the name its row was last drawn with, which its helpers are started by
  helperUnder: {},  // a helper's id -> its main session's, as its row was last drawn, for a press on a row made for it
});
core.forgotten.keys.push('helpersShut', 'helperNames', 'helperUnder');

// With each update from the app, what the page saw of each helper, and when one ended; and a row made again for each
// that ended with no row of its own (one in the background, or run from a session's shell), until your next message to
// its main session. Nothing in one is yours to read: it stands for a session that's over, and its main session's row
// is where to look.
core.updating.push((sessions) => { state.helperSeen = rememberHelpers(state.helperSeen, sessions, state.last.now); });
core.moreRows.push((listed) => madeHelpers(state.helperSeen, listed));
core.notYoursToRead.push((s) => !!s.madeHelper);

// Each family together, after the team's groups and areas (its order in module.json is after the team's).
core.topGroups.push((placed) => helperGroups(placed, state.helpersShut, state.helperSeen));

// What a helper's row says it was started by is its main session's name as that row was drawn (a lead's as the team
// names it), and a row made for a helper presses through to its main session: both kept as the list is drawn, the main
// session's row first. A chat beside the folded panel is a session's row whole, in no family.
core.rowLooks.push((row) => {
  const family = row.s.family;
  if (row.chat || !family) return;
  if (family.helpers) state.helperNames[row.s.sessionId] = row.name || row.s.name || base(row.s.cwd);
  if (family.under) state.helperUnder[row.s.sessionId] = family.under;
});

// A helper a little in (`sb-helper`), as one line in the muted colour once it has ended (`sb-ended`), and a row made
// for one (`sb-made`), whose press is this module's.
core.slots.rowClass.push((row) => {
  const family = row.s.family;
  if (row.chat || !family?.under) return '';
  return ' sb-helper' + (family.ended ? ' sb-ended dot-stopped' : '') + (family.made ? ' sb-made' : '');
});

// At the end of the main session's title line, after its words so no note hides it: a chevron, down while the helpers
// show and turned while they're folded, in your move's colour (`asks`) while folded with one asking you. A press folds
// or opens them. It draws no words: VoiceOver hears what a press does, then how many helpers, how many at work and how
// many ask, and a sighted reader sees the helpers themselves under it.
core.slots.titleEnd.push((row) => {
  const helpers = row.s.family?.helpers;
  if (row.chat || !helpers) return '';
  const words = helperWords(helpers, helpers.open);
  const said = [words.said, words.count.endsWith(', done') ? 'done' : '', words.work, words.asks].filter(Boolean);
  const asks = !helpers.open && helpers.asks > 0;
  return `<span class="sb-count${helpers.open ? '' : ' shut'}${asks ? ' asks' : ''}" role="button"`
    + ` data-helpers="${esc(row.s.sessionId)}" aria-expanded="${helpers.open}" aria-label="${esc(said.join(', '))}">`
    + `<span class="sb-chev">${CHEVRON_ICON}</span></span>`;
});
core.pointerTargets.push('.sb-count');
// The chevron and an ended helper's reply cross-fade as they change.
core.swaps.push(':scope > .main > .line1 .sb-count', ':scope > .main > .line1 .sb-said');

// After a helper's name: once it has ended, its last reply, muted, on the same line (but where Claude's line says it
// already, a reply still to read, and never while Show Conversation Text is off); and for VoiceOver, which session
// started it, and that it has ended.
core.slots.brief.push((row) => {
  const family = row.s.family, s = row.s;
  if (row.chat || !family?.under) return '';
  const reply = (s.lastReplyAt || 0) >= (s.lastPromptAt || 0) ? s.lastReply : '';
  const said = family.ended && reply && state.conversationShown && !row.claudeLine
    ? `<span class="sb-said">${esc(reply)}</span>` : '';
  const by = state.helperNames[family.under];
  const aloud = [by ? `started by ${by}` : '', family.ended ? 'ended' : ''].filter(Boolean).join(', ');
  return said + (aloud ? `<span class="said-aloud">${esc(aloud)}</span>` : '');
});

// An ended helper is one line: nothing under it saying it has stopped and a press carries it on, as its tip says so
// (an empty note of its own, given only when no other module has one for it, so a team's line for its job still shows).
// The row you're on keeps its work line, which a note would cover, so it's given none there.
core.rowNotesLast.push((row) => (row.brief && !row.tools && !row.chat && row.s.family?.ended
  ? { text: '', quiet: true, end: false, cls: 'sb-quiet' } : null));

// ---- Presses ----

// A press on the count folds the main session's helpers, or opens them again, kept across launches; its row keeps its
// place on the screen as they go or come (core.keepStill). Drawn on the next frame, once the list has settled.
const helperFold = { keep: null, frame: 0 };
function pressHelperCount(el, e) {
  e.preventDefault();
  const id = el.dataset.helpers;
  if (state.helpersShut[id]) delete state.helpersShut[id];
  else state.helpersShut[id] = true;
  store.set('helpersShut', state.helpersShut);
  helperFold.keep = id;
  cancelAnimationFrame(helperFold.frame);
  helperFold.frame = requestAnimationFrame(renderWhenSettled);
}
core.presses.push(['.sb-count[data-helpers]', pressHelperCount]);
core.keepStill.push(() => helperFold.keep);
core.afterDraw.push(() => { helperFold.keep = null; });

// A press on a row made for an ended helper takes you to its main session, as a press on that session's own row does.
// Added once every module's own is in, so anything of theirs on the row answers for itself first.
function pressMadeHelper(row, e) {
  e.preventDefault();
  const main = state.last.sessions.find((x) => x.sessionId === state.helperUnder[row.dataset.id]);
  if (main) openSession(main, { carryOn: true });
}
core.starts.push(() => core.presses.push(['.row.sb-made[data-id]', pressMadeHelper]));
