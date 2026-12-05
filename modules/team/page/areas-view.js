// A team's areas, drawn (the rules are areas.js's): an area's row with several sessions, its count after its name, its
// fill at the title line's end and the ask it lends; its sessions a little in while it's open; the rows in an area kept
// to their fewest words after the name (`tight`); the areas with nobody in them now at their project's foot; and
// opening on a rest on its count or its fill, or a press on its count, folding once the pointer leaves the area and
// its sessions.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

core.topGroups.push(areaGroups);

// An area's row, its sessions while it's open, and a session alone in its area: their title lines have the area's
// name, a count or a key, and a track, so what follows the name keeps to its fewest words (`tight`, the row part's).
core.slots.rowClass.push((row) => (row.s.areaRow ? ' tarea tight'
  : row.s.team?.area ? ` tight${row.s.team.sub ? ' tsub' : ''}` : ''));

// After the area's name, how many sessions it has: in your move's colour while another of them waits on you too, in a
// request's while one of them is a request; a press shows them or hides them (VoiceOver hears how many wait).
core.slots.brief.push((row) => {
  const ar = row.s.areaRow;
  if (!ar) return '';
  const { text, said } = areaCountWords(ar);
  const look = ar.asks && ar.others ? ' asks' : ar.others ? ' waits' : '';
  return `<span class="area-more${look}" role="button" data-area="${esc(ar.key)}" aria-expanded="${ar.open}"`
    + ` aria-label="${esc(said)}">${esc(text)}</span>`;
});
core.pointerTargets.push('.area-more');

// Its track: today's, filled to how far its sessions are together, no step marked, as no one step is the area's
// (stepTrackHTML's `fill`).
core.slots.titleTrail.push((row) => {
  const ar = row.s.areaRow;
  if (!ar || ar.fill == null) return '';
  return stepTrackHTML(ar.count, -1, '', `${ar.count} sessions, ${ar.fill}% done together`,
                       { fill: ar.fill, cls: 'area-overall' });
});

// Its ask, while folded: the job's ask of the session that needs you most, as that session's row says it, its action
// taking you to the session (`own` false: the area's row has no Deploy or plan of its own); a request or a reply it
// lends draws itself. Its action waits to be seen when it first shows, and when it's for another session, job, step or
// button (state.teamActs, kept by the area's row's id, `team-act:<id>`, as team.js keeps a member's).
core.rowNotes.push((row) => {
  const ar = row.s.areaRow, sid = row.s.sessionId;
  if (!ar) return null;
  const nameOf = (id) => state.last.sessions?.find((x) => x.sessionId === id)?.team?.name || '';
  const team = ar.lent, note = row.brief && team ? teamNote(team, ar.lentId, nameOf, false) : null;
  const act = note?.act?.html ? [ar.lentId, team.job?.id, team.job?.at, team.alsoAsks?.job, team.alsoAsks?.at,
    note.act.html].join('|') : null;
  if (act && state.teamActs[sid] !== act) state.shownAt['team-act:' + sid] = Date.now();
  if (act) state.teamActs[sid] = act;
  else {
    delete state.shownAt['team-act:' + sid];
    delete state.teamActs[sid];
  }
  return note;
});

// At a project's foot, each of its areas with nobody in it now, quietly: its name, and that nobody is there.
core.slots.groupFoot.push((group) => emptyAreas(group, state.last.sessions || [])
  .map((a) => `<div class="area-empty" data-foot="${esc(`area|${a.project}|${a.id}`)}">`
    + `<span class="area-empty-name">${esc(a.name)}</span>`
    + '<span class="area-empty-says">Nobody now</span></div>').join(''));

// ---- Its ask, carried ----

// The ask an area's row shows while folded, and its session's row shows once it's open, is one thing moving between
// them: both rows say which of their lines it is (`carry`, areaAskLine, areas.js), the row part marks it with that
// session's id, and the list's motion moves it. What it holds counts as only just shown once it has landed, as
// everything on a row back in view does (showAgain), and so does what's on the row it landed in (the ask's action on
// the area's row, kept by the area's id).
core.carried.push((el, sid) => {
  const row = el.closest('.row.tarea[data-id], .row.tsub[data-id]');
  const s = state.last.sessions?.find((x) => x.sessionId === sid);
  if (!row || !s) return;
  showAgain(s);
  const now = Date.now();
  for (const key of Object.keys(state.shownAt)) if (shownFor(key) === row.dataset.id) state.shownAt[key] = now;
});

// ---- Opening and folding ----

// Resting on an area's count or its fill a moment (AREA_REST_MS, as a row's details wait), or a press on its count,
// opens it; moving off the area's row and its sessions, or another press on its count, folds it. Never from its ask,
// which would move out from under the pointer; nothing opens or folds while a card on its rows has the keyboard or a box
// there is typed in, nor while the list is still moving under a pointer that's still; and folding, the row under the
// pointer keeps its place on the screen (core.keepStill), as when a row's details fold. Each draws on the next frame,
// once the list has settled, never from inside a drawing.
const AREA_REST_MS = 450;
// `pressed`: the area a press on its count opened, which stays open until the pointer has been on it and left (a press
// from VoiceOver, with the pointer elsewhere, would otherwise fold it at once), or the count is pressed again.
const areaRest = { at: null, timer: 0, keep: null, pressed: null, frame: 0, settle: 0 };

// Where an open area is on the screen: from the top of its row to the foot of its last session's, the list's whole
// width, so the pointer passing between two of its rows is still on it. Null while its row isn't drawn.
function areaSpan(key) {
  const row = [...document.querySelectorAll('#list .row[data-id]')]
    .find((r) => r.dataset.id === key && !r.matches('.fading'));
  if (!row) return null;
  let last = row;
  for (let next = row.nextElementSibling; next?.classList.contains('tsub'); next = next.nextElementSibling) last = next;
  const top = row.getBoundingClientRect(), list = document.getElementById('list').getBoundingClientRect();
  return { left: list.left, right: list.right, top: top.top, bottom: last.getBoundingClientRect().bottom };
}
// The area the pointer is on (`on`), by its row, one of its sessions' or, for an open one, anywhere in its span; and
// the one whose count or fill it's on (`spot`).
function areaUnder(el) {
  const row = el?.closest?.('#list .row[data-id]');
  const spot = row?.dataset.id.startsWith('area|') && el.closest('.area-more, .area-overall') ? row.dataset.id : null;
  if (row?.dataset.id.startsWith('area|')) return { on: row.dataset.id, spot };
  const p = state.pointer, open = state.areaOpen, span = open && p && areaSpan(open);
  if (span && p.x >= span.left && p.x <= span.right && p.y >= span.top && p.y <= span.bottom) return { on: open, spot };
  const s = row?.classList.contains('tsub') && state.last.sessions?.find((x) => x.sessionId === row.dataset.id);
  return { on: s ? areaKeyOf(s.team) : null, spot: null };
}
// Whether a card on an area's rows has the keyboard, or a box there is typed in.
function areaBusy() {
  return !!waitingBusyCard()?.closest?.('.row.tarea, .row.tsub');
}
// Opens an area (`key`), or folds the one open (null); `again` draws even when nothing it keeps changes (a press folding
// an area open while you're on one of its sessions).
function areaSet(key, again = false) {
  if (state.areaOpen === key && !again) return;
  if (!key) areaRest.pressed = null;
  else state.areaShut = null;
  const pointed = state.pointer && pointedAt()?.closest?.('#list .row[data-id]');
  areaRest.keep = !key && pointed ? pointed.dataset.id : null;
  state.areaOpen = key;
  cancelAnimationFrame(areaRest.frame);
  areaRest.frame = requestAnimationFrame(renderWhenSettled);
}
core.keepStill.push(() => areaRest.keep);
// Once drawn: nothing more to keep still; and an area open, or folded by your press, that's no longer there (gone down
// to one session, or the session you were on no longer the one you're on) is forgotten, so it never comes back by
// itself.
core.afterDraw.push(() => {
  areaRest.keep = null;
  const open = state.areaOpen;
  if (open && ![...document.querySelectorAll('#list .row[data-id]')].some((r) => r.dataset.id === open)) {
    state.areaOpen = areaRest.pressed = null;
  }
  if (state.areaShut && !state.last.sessions?.some((x) => x.focused && x.sessionId === state.areaShut.sid)) {
    state.areaShut = null;
  }
});

// What the pointer is on, looked at: an open area folds once the pointer has left it (not while the list is still
// moving under it: looked at again once it has settled); a closed one opens after a rest on its count or its fill.
function areaLook(el) {
  if (areaBusy()) return;
  const { on, spot } = areaUnder(el);
  if (state.areaOpen) {
    if (on === state.areaOpen) areaRest.pressed = null;
    else if (areaRest.pressed !== state.areaOpen) {
      const wait = state.settleUntil - performance.now();
      clearTimeout(areaRest.settle);
      if (wait > 0) areaRest.settle = setTimeout(() => areaLook(state.pointer && pointedAt()), wait + 20);
      else areaSet(null);
    }
    return;
  }
  if (spot === areaRest.at) return;
  clearTimeout(areaRest.timer);
  areaRest.at = spot;
  if (!spot) return;
  areaRest.timer = setTimeout(() => {
    if (areaRest.at === spot && areaUnder(state.pointer && pointedAt()).spot === spot && !areaBusy()) areaSet(spot);
  }, AREA_REST_MS);
}
core.pointerWatchers.push(areaLook);

// A press on the count shows its sessions, or hides them again: one open because you're on one of its sessions too,
// which then stays folded until you're on another (areaShut).
core.presses.push(['.area-more[data-area]', (el, e) => {
  e.preventDefault();
  clearTimeout(areaRest.timer);
  const key = el.dataset.area;
  if (el.getAttribute('aria-expanded') === 'true') {
    const on = state.last.sessions?.find((x) => x.focused && areaKeyOf(x.team) === key);
    state.areaShut = on ? { key, sid: on.sessionId } : null;
    areaSet(null, true);
  } else {
    areaRest.pressed = key;
    areaSet(key, true);
  }
}]);
// A press anywhere else on the area's row goes to the session whose ask it shows (data-for), as a press on that
// session's own row does. Added once every module's own is in, so a request's buttons, its ask's action and a
// ticket's tag answer for themselves first.
core.starts.push(() => core.presses.push(['.row[data-id^="area|"]', (row, e) => {
  e.preventDefault();
  const s = state.last.sessions.find((x) => x.sessionId === row.dataset.for);
  if (s) openSession(s, { carryOn: true });
}]));
