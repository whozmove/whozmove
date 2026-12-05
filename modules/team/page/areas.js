// A team's areas: a place inside one project that the team's members come into for a job and leave once it's done,
// shown as one row in that project. With one session in it, that session's row, named for its area; with several, a
// row of the area's own ("Checkout · 3 sessions"), its track filled to how far they are together, the ask of the one
// that needs you most, and no controls of its own, its sessions following it as the list's own rows while it's open.
// These are the rules, in plain functions the tests run; areas-view.js draws them. Which area a member is in is the
// app's (`team.area`, `team.project`, and each lead's `team.areas`: docs/reference/rows.md).
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

moduleState({
  areaOpen: null,  // the key of the area whose sessions show under its row, if any (areas-view.js opens and folds it)
  areaShut: null,  // { key, sid }: the area your press folded while you're on its session `sid`, which keeps it folded
});

// An area's key, its row's id: `area|<project folder>|<id>`, with no ':' (a first-shown time is kept by a row's id up to
// its first ':', shownFor), unique across projects. Null for a session in no area.
const areaKeyOf = (team) => (team?.role === 'member' && team.area && team.project
  ? `area|${team.project}|${team.area.id}` : null);

// How much a session needs you, most first, as the list and the team already say it: a request or question (the list's
// `needs`), then a job's step on you, the most pressing first (its priority's place in the ladder, priorityPlace), then
// a reply to read (the list's `turn`), then one at work, then the rest.
function areaRank(p) {
  if (p.kind === 'needs') return 0;
  const team = p.s.team, step = team?.job?.you ? team.job.priority : team?.alsoAsks ? team.alsoAsks.priority : null;
  if (step) return 1 + priorityPlace(step).at / 10;
  if (p.kind === 'turn') return 2;
  if (p.kind === 'busy') return 3;
  return 4;
}
// Whether a session in an area waits on you: its own way (a request, a reply to read) or its job's (`waits`, marked by
// teamGroups for a step on you).
const areaWaits = (p) => waitsOnYou(p.kind) || !!p.waits;

// How far an area's sessions are together, 0 to 100: each one's share of its steps done (those before the one it's
// at), the mean of them. Null when none of them has a job with steps, so the row shows no fill.
function areaFill(sessions) {
  const shares = sessions.map((s) => s.team?.job).filter((job) => job?.steps?.length > 1)
    .map((job) => Math.max(0, job.steps.findIndex((st) => st.id === job.at)) / job.steps.length);
  return shares.length ? Math.round((100 * shares.reduce((sum, x) => sum + x, 0)) / shares.length) : null;
}

// Whether an area's sessions show under its row: while it's open (areaOpen), and while you're on one of them, whose row
// keeps its controls, unless your press on its count folded it while you were on that one (areaShut).
const areaIsOpen = (key, inside) => state.areaOpen === key
  || inside.some((p) => p.s.focused && !(state.areaShut?.key === key && state.areaShut.sid === p.s.sessionId));

// The rows for one area (`inside`, its sessions as placed, newest first): with one, that session's row, named for its
// area (taking the place of the area's own row, `was`, as one moves into the other when a second comes or goes);
// with several, the area's own row, and, while it's open, its sessions under it, the one whose ask it shows first and
// the rest as placed, each a little in (`sub`).
// Every row of an area goes under its project's group (`project`, the list's), whichever checkout its sessions are in,
// as the area and its line when nobody is in it are the project's.
function areaRows(key, inside) {
  const area = inside[0].s.team.area, folder = inside[0].s.team.project;
  const project = inside.map((p) => projectOf(p.s)).find((of) => of.key === folder)
    || { key: folder, name: base(folder) };
  if (inside.length === 1) {
    const p = inside[0];
    return [{ ...p, was: [key], project, s: { ...p.s, team: { ...p.s.team, name: area.name, shown: undefined, part: '',
                                                                tag: undefined } } }];
  }
  const ranked = [...inside].sort((a, b) => areaRank(a) - areaRank(b));
  const first = ranked[0], open = areaIsOpen(key, inside), ended = inside.every((p) => p.s.status === 'closed');
  const waiting = inside.filter(areaWaits).length;
  // What it lends of the session that needs you most, while folded: its request, or its reply to read, so it reads
  // the same on both rows; its job's ask is drawn from its team (areas-view.js). Open, it lends nothing: each of its
  // sessions says its own.
  const lends = !open && (first.kind === 'needs' || first.kind === 'turn')
    ? { ask: first.s.ask, lastReply: first.s.lastReply, lastReplyAt: first.s.lastReplyAt, onItAt: first.s.onItAt }
    : {};
  const newest = Math.max(...inside.map((p) => lastActive(p.s)));
  // Its checkout's as the session's it lends (so a request reads the same on both rows), but never what makes it a
  // live session of an app (its entrypoint, its process), so no module offers it something only a session has.
  const s = { sessionId: key, name: area.name, cwd: first.s.cwd, git: first.s.git,
              status: ended ? 'closed' : open ? 'idle' : first.s.status, statusUpdatedAt: first.s.statusUpdatedAt,
              activityAt: newest, prs: [], agent: {}, ...lends,
              areaRow: { key, count: inside.length, open, fill: areaFill(inside.map((p) => p.s)),
                         lent: open ? null : first.s.team, lentId: first.s.sessionId,
                         others: open ? 0 : waiting - (areaWaits(first) ? 1 : 0),
                         asks: !open && inside.some((p) => p.kind === 'needs') } };
  const row = { s, kind: open ? 'idle' : first.kind, latest: inside[0].latest,
                quiet: inside[0].quiet, held: false, waits: open ? 0 : waiting, sessions: open ? 0 : inside.length,
                project,
                for: first.s.sessionId, was: inside.map((p) => p.s.sessionId),
                carry: open ? '' : areaAskLine(first.s, first.kind) };  // its ask, while it lends one
  if (!open) return [row];
  // The one whose ask the area's row showed says the same line is its ask, which moves onto it as the area opens.
  const under = [first, ...inside.filter((p) => p !== first)]
    .map((p) => ({ ...p, project, s: { ...p.s, team: { ...p.s.team, sub: true } },
                   ...(p === first ? { carry: areaAskLine(p.s, p.kind) } : {}) }));
  return [row, ...under];
}

// Which of a session's lines is the ask its area's row shows for it, as areaRows lends it and the area's row draws it,
// in the row part's words for a row's lines (a row's `carry`): its card, a request (`card`), else its job's bubble, its
// ask line (`ask`: a step on you), else its reply to read, Claude's line (`reply`); '' for none. That line, on the
// area's row and on the session's own, is the one that moves between them as the area opens and folds, and nothing
// else (the row part marks it, the list's motion moves it).
function areaAskLine(s, kind) {
  if (kind === 'needs' && s.ask) return 'card';
  if (s.team?.job?.you || s.team?.alsoAsks) return 'ask';
  if (kind === 'turn') return 'reply';
  return '';
}

// The team's areas in the list (core.topGroups, after teamGroups, which leaves members in an area with the rest): each
// area's rows put where its first-placed session was, which is newest first as the list places every row, the other
// sessions there taken out; every other row as it was. Null while no session listed is in an area.
function areaGroups(placed) {
  const keyOf = (p) => areaKeyOf(p.s.team);
  if (!placed.some(keyOf)) return null;
  const inside = new Map();
  for (const p of placed) {
    const key = keyOf(p);
    if (key) inside.set(key, [...(inside.get(key) || []), p]);
  }
  const rest = [];
  for (const p of placed) {
    const key = keyOf(p);
    if (!key) rest.push(p);
    else if (inside.get(key)[0] === p) rest.push(...areaRows(key, inside.get(key)));
  }
  return { groups: [], rest };
}

// The areas of a project's group with nobody in them now: those its team's lead names for that project (each lead's
// `team.areas`, with the project's folder as the list keys its group), but for those with a row in the group.
function emptyAreas(group, sessions) {
  if (!group.project) return [];
  const named = sessions.flatMap((s) => (s.team?.role === 'lead' ? s.team.areas || [] : []))
    .filter((a) => a.project === group.key);
  if (!named.length) return [];
  const here = new Set(group.rows.map((r) => r.s.areaRow?.key || areaKeyOf(r.s.team)).filter(Boolean));
  return named.filter((a) => !here.has(`area|${a.project}|${a.id}`));
}

// A file this session is changing (its own share of what isn't committed, `changes.files`: rows.md) that another
// session in its area is changing too: [[path, [their names]]], in its own order. None outside an area.
function areaClash(s, sessions) {
  const key = areaKeyOf(s.team);
  if (!key) return [];
  const others = sessions.filter((o) => o.sessionId !== s.sessionId && areaKeyOf(o.team) === key);
  return (s.changes?.files || []).map((f) => [f.path, others
    .filter((o) => o.changes?.files?.some((g) => g.path === f.path)).map((o) => o.team.shown || o.team.name)])
    .filter(([, who]) => who.length);
}
// Its line on the session's card: "Also changing cart/total.ts: coupon rules", one for each such file.
function areaClashHTML(s) {
  return areaClash(s, state.last.sessions || []).map(([path, who]) => `<div class="card-clash">Also changing `
    + `<code>${esc(path)}</code>: ${esc(who.join(', '))}</div>`).join('');
}

// What an area's count says: how many sessions, and, said for VoiceOver, how many more wait on you beside the one
// whose ask is on its row, and what a press does.
function areaCountWords(ar) {
  const more = ar.others ? `, ${ar.others} more ${ar.others === 1 ? 'waits' : 'wait'} on you` : '';
  return { text: `${ar.count} sessions`, said: `${ar.count} sessions${more}: ${ar.open ? 'hide' : 'show'} them` };
}
