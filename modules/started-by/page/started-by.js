// Main sessions and what they start: a session you start is a main session, and every session it starts by itself (a
// teammate, one in the background, one run from its shell, a tab it opened through Whozmove, a lead's members) is its
// helper, right under it in the list, by its own name. These are the rules, in plain functions the tests run:
// families and their order, what shows while a main session's helpers are folded, the count's words, and an ended
// helper's grey line and when it goes. started-by-view.js draws them. Which session started which is the app's
// (`startedBy`, `openedBy`, a lead's `team.leads`: docs/reference/rows.md).
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

// Each team member's lead, by the member's id: the lead whose `team.leads` names it (the first, should two), never
// the lead itself.
function leadsOf(sessions) {
  const of = new Map();
  for (const s of sessions) {
    if (s.team?.role !== 'lead') continue;
    for (const id of s.team.leads || []) if (id !== s.sessionId && !of.has(id)) of.set(id, s.sessionId);
  }
  return of;
}

// The session that started `s`, by its id, as its row proves it: Claude Code's tie (`startedBy`), else the tab
// Whozmove opened for another session (`openedBy`), else, for a row this module made for an ended helper, the starter
// it had (`madeHelper.by`), else, for a team member, the lead that leads it (`leadOf`, leadsOf). Never itself, so a
// row naming itself is a main session.
function starterOf(s, leadOf) {
  const by = s.startedBy || s.openedBy || s.madeHelper?.by
    || (s.team?.role === 'member' ? leadOf.get(s.sessionId) : null) || null;
  return by && by !== s.sessionId ? by : null;
}

// A row a module places itself: one it made for several sessions, which says the rows it takes the place of (`was`, as
// the list's groups document: an area's own row), or a member in one of its team's areas (`team.area`, docs/reference/
// rows.md). It stays where they put it, neither under another session nor with sessions under it, so an area's rows
// stay together. `p` is a row as placed ({ s, was, … }).
const placesItself = (p) => !!(p.was?.length || p.s.team?.area);

// The main session at the top of `id`'s chain of starters (`up(id)`, the id of the one that started it while that one
// is there, else null): one level only, so a helper's helper has the same main session as its starter. A chain that
// comes back on itself is ignored: each row in the loop is a main session of its own, and a row leading into the loop
// goes under the first of them it reaches.
function topOf(id, up) {
  const chain = [id];
  for (let at = up(id); at; at = up(at)) {
    const loop = chain.indexOf(at);
    if (loop >= 0) return loop === 0 ? id : chain[loop];
    chain.push(at);
  }
  return chain[chain.length - 1];
}

// Each session's main session among the rows placed (`placed`, each { s, was, … }), by id (its own id for a main
// session): its starter's chain, through the sessions here alone, so a helper whose starter isn't listed is a row of
// its own; and none through a row a module places itself (placesItself).
function mainsOf(placed) {
  const leadOf = leadsOf(placed.map((p) => p.s)), byId = new Map(placed.map((p) => [p.s.sessionId, p]));
  const up = (id) => {
    const p = byId.get(id), by = p && !placesItself(p) ? starterOf(p.s, leadOf) : null;
    return by && byId.has(by) && !placesItself(byId.get(by)) ? by : null;
  };
  return new Map(placed.map((p) => [p.s.sessionId, topOf(p.s.sessionId, up)]));
}

// When a helper ended: as the page saw it end (`seen`, rememberHelpers), else, for a kept row it never saw running,
// when its conversation last moved.
const endedAt = (s, seen = {}) => s.madeHelper?.endedAt ?? seen[s.sessionId]?.endedAt ?? lastActive(s);
// Whether an ended helper has gone from under its main session: your next message to the main session after it ended.
const goneAfter = (main, ended) => (main.lastPromptAt || 0) > ended;
// Whether a helper's row shows a card for you to press (any module's: the row part says, cardWantsRow, which names
// none), as it asks you something all the same.
const cardAsks = (p) => cardWantsRow(p.s, p.kind);
// Whether an ended helper stays as its grey line past your next message to its main session: it waits on you (a
// request, a reply to read, a job's step on you, the team's `waits`, or a card on its row for you to press), you're on
// it, or you've just pressed it, so nothing that waits on you goes before you've seen it.
const keptInView = (p) => waitsOnYou(p.kind) || p.waits === true || cardAsks(p) || !!p.held || !!p.s.focused;
// Whether a helper stays in view while its main session's helpers are folded: it needs a press (a request or question,
// a job's step on you, or a card on its row for you to press), or it's the row you're on or have just pressed, which
// never goes from under you. A helper with only a reply to read folds away with the rest, and shows again, its dot
// your move's, once you open them.
const keptWhenFolded = (p) => p.kind === 'needs' || p.waits === true || cardAsks(p) || !!p.held || !!p.s.focused;

// What a main session's helpers come to, for its count: how many, how many are at work (or working in the
// background), how many ask you something (a request or question, a job's step on you, or a card on its row for you to
// press), and whether every one has ended.
function helperCount(helpers) {
  return { count: helpers.length,
           atWork: helpers.filter((p) => p.kind === 'busy' || p.kind === 'background').length,
           asks: helpers.filter((p) => p.kind === 'needs' || p.waits === true || cardAsks(p)).length,
           done: helpers.every((p) => p.s.status === 'closed') };
}

// The count's words, which VoiceOver hears on the chevron at the end of the main session's title line: "3 helpers",
// "1 at work" while some are, and "1 asks you" while some ask; "2 helpers, done" once every one has ended. `said`, what
// a press does: "Show 3 helpers" while folded, else "Hide 3 helpers".
function helperWords({ count, atWork, asks, done }, open) {
  const many = `${count} ${count === 1 ? 'helper' : 'helpers'}`;
  return { count: done ? `${many}, done` : many, work: !done && atWork ? `${atWork} at work` : '',
           asks: asks ? `${asks} ${asks === 1 ? 'asks' : 'ask'} you` : '', said: `${open ? 'Hide' : 'Show'} ${many}` };
}

// The list's rows with each main session's helpers right under it (core.topGroups, after the team's): the rows in the
// order they were placed, each family together at the place of its first-placed row, so a family is placed by the
// newest message among it, and a helper's request lifts its family as a request lifts any row; but while any row of a
// family is held (a row you pressed, which keeps the place you saw it in), the family goes where that row is, so it
// never moves from under your pointer. In each family the main session comes first, then its helpers in the order
// placed, each going under the main session's project, whichever checkout it's in. A helper that has ended (`closed`)
// stays as a grey line until your next message to its main session (goneAfter), then goes; while the main session's
// helpers are folded (`shut`, by its id), only those kept while folded show (keptWhenFolded). Each row it moves or
// marks is a copy, its session's own fields kept, with `family`: on a main session with helpers, `{helpers}`, their
// count (helperCount) and whether they're `open`; on a helper, `{under, ended, made}`, its main session's id, whether
// it has ended, and whether it's a row this module made. A row it made whose main session isn't among these rows (one
// on top in a module's group of its own) isn't shown: it stands only for a helper under its main session. Null while
// no row here is a helper, so the list is as it was.
function helperGroups(placed, shut = {}, seen = {}) {
  const mains = mainsOf(placed);
  if (![...mains].some(([id, main]) => id !== main) && !placed.some((p) => p.s.madeHelper)) return null;
  const byId = new Map(placed.map((p) => [p.s.sessionId, p]));
  const ended = (p) => p.s.status === 'closed';
  const left = (p, main) => (main === p.s.sessionId ? !!p.s.madeHelper
    : ended(p) && goneAfter(byId.get(main).s, endedAt(p.s, seen)) && !keptInView(p));
  const families = new Map(), anchor = new Map();
  placed.forEach((p, at) => {
    const main = mains.get(p.s.sessionId);
    if (left(p, main)) return;
    if (!families.has(main)) families.set(main, []);
    if (main !== p.s.sessionId) families.get(main).push(p);
    // The place of its first-placed row, but of the first row held in it once any is, which no earlier row outranks.
    const was = anchor.get(main);
    if (!was || (p.held && !was.held)) anchor.set(main, { at, held: !!p.held });
  });
  const rest = [];
  for (const [id, helpers] of [...families].sort((a, b) => anchor.get(a[0]).at - anchor.get(b[0]).at)) {
    const main = byId.get(id);
    if (!helpers.length) {
      rest.push(main);
      continue;
    }
    const open = !shut[id], project = main.project || projectOf(main.s);
    rest.push({ ...main, s: { ...main.s, family: { helpers: { ...helperCount(helpers), open } } } });
    for (const p of helpers) {
      if (open || keptWhenFolded(p)) {
        rest.push({ ...p, project, s: { ...p.s, family: { under: id, ended: ended(p), made: !!p.s.madeHelper } } });
      }
    }
  }
  return { groups: [], rest };
}

// What the page remembers of each helper it has seen (`seen`, by id), in its memory only, from the app's rows
// (`sessions`) as they come at `now`: its starter (`by`), what its row last showed while it ran (`last`), and when it
// ended (`endedAt`, null while it runs): as the page saw it stop, or go from the list. A helper with no kept row once
// it ends (one in the background, or run from a session's shell) is made again from this (madeHelpers). Each is kept
// until your next message to its main session after it ended, or until no main session of its is listed; a helper
// the page never saw running isn't kept, its own kept row saying all there is.
function rememberHelpers(seen, sessions, now) {
  const leadOf = leadsOf(sessions), listed = new Map(sessions.map((s) => [s.sessionId, s]));
  const next = {};
  for (const s of sessions) {
    const by = starterOf(s, leadOf), was = seen[s.sessionId];
    if (!by) continue;
    if (s.status !== 'closed') next[s.sessionId] = { by, last: lastSight(s), endedAt: null };
    else if (was) next[s.sessionId] = { by, last: was.last, endedAt: was.endedAt ?? now };
  }
  for (const [id, was] of Object.entries(seen)) {
    if (!listed.has(id)) next[id] = { ...was, endedAt: was.endedAt ?? now };
  }
  const up = (id) => {
    const by = listed.has(id) ? starterOf(listed.get(id), leadOf) : next[id]?.by;
    return by && (listed.has(by) || by in next) ? by : null;
  };
  for (const [id, m] of Object.entries(next)) {
    if (m.endedAt == null) continue;
    const main = listed.get(topOf(id, up));
    if (!main || main.sessionId === id || goneAfter(main, m.endedAt)) delete next[id];
  }
  return next;
}
// What a helper's row showed, kept to make it again once it has ended: its name, its folder (which names it without
// one) and its last exchange, by its times.
const lastSight = (s) => ({ name: s.name, cwd: s.cwd, lastPrompt: s.lastPrompt, lastPromptAt: s.lastPromptAt,
                            lastReply: s.lastReply, lastReplyAt: s.lastReplyAt, messageAt: s.messageAt,
                            statusUpdatedAt: s.statusUpdatedAt });

// The rows this module makes for the helpers that ended with no row of their own listed (core.moreRows): each one as
// the page last saw it, closed, with no process, no app it runs in and nothing of a live session, so no module
// offers it what only a session has; and `madeHelper`, its starter and when it ended, which places it and says it's
// made. Its id is the helper's own, so its row ends where it was.
function madeHelpers(seen, listed) {
  const ids = new Set(listed.map((s) => s.sessionId));
  return Object.entries(seen).filter(([id, m]) => m.endedAt != null && !ids.has(id))
    .map(([id, m]) => ({ ...m.last, sessionId: id, status: 'closed', pid: 0, prs: [], agent: {},
                         madeHelper: { by: m.by, endedAt: m.endedAt } }));
}
