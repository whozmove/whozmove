// The Open a Tab card's words and drawing, in plain functions (open-tab.js puts it on the row): a session asked
// Whozmove for a new tab running a new session with its words as the first message, and it waits on the session's row
// for your Open or Not Now. Every word of the ask is the session's, and the folder's name comes from the disk, so each
// goes in escaped. The app decides where it opens and whether the folder needs trusting first (TabOpener.m); this only
// draws what it's told.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

// What the card shows now, so a press can't land on a card that has just changed: waiting, opening, couldn't open, or
// its folder has changed since the session asked (nothing was trusted or opened, and only Not Now is left).
const tabAskState = (t) => (t.changed ? 'changed' : t.opening ? 'opening' : t.problem ? 'problem' : 'waiting');

// What its main button does: trust the folder as it opens, or only open.
const tabAskAct = (t) => (t.trust ? 'trust' : 'open');

// A folder's own name, from its path.
const tabFolderName = (path) => String(path ?? '').replace(/\/+$/, '').split('/').pop() || String(path ?? '');

// The card: "Open a tab:" and the words whole, as text to read; where it opens (the terminal, and the folder when it
// isn't the session's own); why the folder is trusted too when it is, naming it in full; and its foot: Not Now and Open
// (Trust Folder and Open), while it opens what it waits for (macOS may be asking whether Whozmove may control the
// terminal) with Not Now to give it up, why it couldn't, with Try Again, or that the folder has changed since the
// session asked, with Not Now alone (Try Again would be refused the same way).
function tabAskHTML(sid, t) {
  if (!t?.at || !t.words) return '';
  const where = t.folder ? `in <span title="${esc(t.folder)}">${esc(tabFolderName(t.folder))}</span>`
    : 'in this session’s folder';
  const terminal = t.terminal ? ` in ${esc(t.terminal)}` : '';
  const trust = t.trust && !t.opening && !t.changed
    ? `<div class="q-help">Claude Code hasn’t worked in <span class="ot-path">${esc(t.path || tabFolderName(t.folder))}`
      + '</span> before. Trusting it lets Claude Code read, edit and run files there.</div>' : '';
  const go = t.problem ? 'Try Again' : t.trust ? 'Trust Folder and Open' : 'Open';
  const notNow = '<button data-act="notNow">Not Now</button>';
  const done = t.trust ? 'trusted or opened' : 'opened';
  const may = `macOS may be asking whether Whozmove may control ${esc(t.terminal || 'the terminal')}.`;
  const foot = t.changed
    ? '<div class="perm-why card-warn">This folder has changed since the session asked, so nothing was '
      + `${done}. The session should ask again.</div><div class="perm-actions">${notNow}</div>`
    : t.opening
      ? `<div class="q-help card-busy">Opening… ${may}</div><div class="perm-actions">${notNow}</div>`
      : (t.problem
        ? `<div class="perm-why card-warn">Couldn’t open it: ${esc(String(t.problem).replace(/\.$/, ''))}.</div>` : '')
        + `<div class="perm-actions">${notNow}<button class="perm-allow" data-act="${tabAskAct(t)}">${go}</button></div>`;
  return `<div class="perm ot-ask" data-tabask="${esc(sid)}" data-at="${esc(String(t.at))}" `
    + `data-state="${tabAskState(t)}"><div class="q-top"><span class="card-title">Open a tab:</span></div>`
    + `<div class="card-quote ot-words">${esc(t.words)}</div>`
    + `<div class="q-help">A new tab${terminal}, ${where}, starting a new session with these words as its first `
    + 'message. It shows under this session.</div>'
    + `${trust}${foot}</div>`;
}
