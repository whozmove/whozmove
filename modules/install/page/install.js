// What the line under the header says while Whozmove sets itself up, for each state the app sends (setInstall, from
// the install module's app part): its words, its button and what a press of it asks the app, and whether it has a ×.
// Plain functions, checked by modules/install/tests/test.sh.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

// Each state's line. One without a × stays until things change: running from outside an Applications folder, which
// nothing here can put right; Apple's developer tools, which your sessions can't be followed without; and macOS's
// installer putting them in, which goes by itself; and hooks that don't take this Whozmove, so your sessions can't be
// answered here. One that says all went well (`done`) has a tick before its words,
// and puts itself away a few seconds after it shows (install-line.js).
const INSTALL_LINES = {
  added: { text: 'Connected to Claude Code: sessions you start from now on show here in full.', close: true,
           done: true },
  notInApplications: { text: 'Move Whozmove into your Applications folder, then open it again, to finish setting it '
    + 'up.' },
  noTools: { text: "Install Apple's developer tools to see what each session is doing, and answer its requests "
    + 'here.', button: 'Install', action: 'tools' },
  installing: { text: "Waiting for Apple's developer tools to finish installing." },
  agentNotTaken: { text: 'This Whozmove was built by an agent, so your sessions ask in their own tabs. Run ./build.sh '
    + 'in your own terminal to answer them here.' },
  notTaken: { text: "You can't answer your sessions here yet, so they ask in their own tabs.", button: 'Try Again',
              action: 'retry', after: 'From a checkout, run ./build.sh in your own terminal.' },
  noCommand: { text: "Install Claude Code, or open Claude Desktop's Code tab once, to see your sessions here.",
               button: 'Get Claude Code', action: 'getAgent', close: true },
  removed: { text: "Add Whozmove's plugin back to see what each session is doing, and answer its requests here.",
             button: 'Add Back', action: 'addBack', close: true },
  turnedOff: { text: "Turn Whozmove's plugin back on to see what each session is doing, and answer its requests "
    + 'here.', button: 'Turn On', action: 'turnOn', close: true },
  failed: { text: "Couldn't connect to Claude Code, so sessions show only part of what they do.", button: 'Try Again',
            action: 'retry', close: true },
};

// The sessions running since before the hooks went in, which show only part of what they do until they reload them
// (found.reload, while the hooks are in: Reloads' summary): how many, with Reload Them for the ones idle now (one at
// work is reloaded from its row once it's done, never queued to go in by itself later); while they reload, how far
// they've got; the ones left for you to reload in their tabs (`first` names the first, with the command to type, and
// whether Claude Code held its reload back), with Take me there; and once a press has reloaded the last of them, that
// all's well, which puts itself away as `added` does. It speaks in place of `added`'s line, and a × on it puts that
// away too.
function reloadLine(r, added) {
  if (!r || r.since == null) return null;
  if (r.allSet) return { text: 'All set: every open session shows here in full.', close: true, done: true,
                         key: 'reloaded' };
  if (r.waiting > 0) {
    const text = r.total > 1 ? `Reloading your open sessions: ${r.done} of ${r.total} done.`
      : `Reloading “${r.going || 'the session'}”.`;
    return { text, close: true, key: 'reload' };
  }
  const n = r.open, one = n === 1;
  if (n > 0) {
    const they = one ? "it's" : "they're", count = `${n} open session${one ? '' : 's'} show${one ? 's' : ''}`;
    const connected = `Connected to Claude Code. New sessions show here in full, and ${one ? 'the one' : `the ${n}`} `
      + `already open will once ${they} reloaded`;
    // All at work: each is reloaded from its row once it's done.
    if (!(r.idle > 0))
      return { text: added ? `${connected}, from ${one ? 'its row' : 'each one\'s row'} once ${they} done working.`
        : `${count} here only in part, and can be reloaded from ${one ? 'its row' : 'their rows'} once ${they} done `
          + 'working.', close: true, key: 'reload' };
    return { text: added ? `${connected}.` : `${count} here only in part until ${they} reloaded, which keeps `
      + `${one ? 'its' : 'their'} conversation as it is.`,
             button: one ? 'Reload It' : 'Reload Them', action: 'reloadAll', close: true, key: 'reload' };
  }
  const f = r.first;
  if (!(r.byHand > 0) || !f?.sessionId || !f.command) return null;
  const more = r.byHand - 1, name = `“${f.name || 'A session'}”`;
  const who = more ? `${name} and ${more} more session${more > 1 ? 's' : ''} show` : `${name} shows`;
  const text = f.held
    ? `${who} here only in part: Claude Code held the reload back, as the next message would read the whole `
      + `conversation again. Type ${f.command} in ${more ? 'each' : 'it'} to reload ${more ? 'them' : 'it'} anyway.`
    : `${who} here only in part, and Whozmove can't type into ${more ? 'them' : 'it'}: type ${f.command} in `
      + `${more ? 'each' : 'it'} to reload ${more ? 'them' : 'it'}.`;
  return { text, button: 'Take me there', action: 'open', session: f.sessionId, close: true, key: 'reload' };
}

// A newer Whozmove (found.update: the app's Updates), once setting up needs nothing of you. Out: the command that
// updates it, which Copy Command puts on the clipboard (Whozmove never runs it), and a × that puts that version away,
// in Whozmove's folder, until a newer one. Installed: it restarts by itself once you're off the panel, so no button and
// no ×, and says what else it waits for (`waits`): your answer to what's waiting for you, with Restart Now; something
// going into a session; or sessions' switches on, so only your Restart Now restarts it. A copy that restarted and came
// up old says so, with Restart, as it won't by itself again; a copy Homebrew didn't replace says where Homebrew's is
// (`elsewhere`), with Open It, or, when that isn't Whozmove or can't be found, the command that puts it in again
// (`reinstall`), with Copy Command. Those have a ×. Each button that restarts names the switches it turns off
// (`switches`, each {name, session}).
function updateLine(u) {
  if (!u?.version) return null;
  const v = u.version;
  // A line for a version: a × only on one you can put away (`hide`).
  const line = (text, button, action, hide) => ({ text, button, action, close: hide,
    ...(hide ? { closeTitle: 'Hide until a newer version' } : {}), done: false, busy: false, key: 'update', since: v,
    also: {}, version: v });
  if (u.installed) {
    // A line with a × is kept away as the version installed, apart from a × on the version out.
    const kept = (made) => ({ ...made, since: `${v} installed` });
    const off = switchesOff(u.switches);
    if (u.elsewhere != null) {
      const where = String(u.elsewhere).replace(/\/[^/]+$/, '');
      if (where)
        return kept(line(`Whozmove ${v} is installed in ${where}: Open It to use it in place of this copy.${off}`,
                         'Open It', 'restart', true));
      if (u.reinstall)
        return kept(line(`Whozmove ${v} is installed, but isn't where this copy runs. Run ${u.reinstall} to put it in `
          + 'Applications.', 'Copy Command', 'copyReinstall', true));
      return kept(line(`Whozmove ${v} is installed, but not where this copy runs: open it from where Homebrew put it.`,
                       null, null, true));
    }
    if (u.stillOld)
      return kept(line(`Whozmove ${v} is installed, but this copy is still ${u.own || 'the older one'}.${off}`,
                       'Restart', 'restart', true));
    if (u.waits === 'request')
      return line(off ? `Whozmove ${v} is installed: Restart Now once you've answered what's waiting for you.${off}`
        : `Whozmove ${v} is installed: it restarts once you've answered what's waiting for you.`, 'Restart Now',
                  'restart', false);
    if (u.waits === 'session')
      return line(`Whozmove ${v} is installed: it restarts once what's going into a session is in.`, null, null,
                  false);
    if (u.waits === 'switches')
      return line(`Whozmove ${v} is installed: Restart Now when you're ready.`
        + (off || " Sessions' switches go off until you turn them on again."), 'Restart Now', 'restart', false);
    return line(`Whozmove ${v} is installed: it restarts once you step off the panel.`, null, null, false);
  }
  if (!u.command) return null;
  return line(`Whozmove ${v} is out. Run ${u.command} to update.`, 'Copy Command', 'copyUpgrade', true);
}

// What a restart turns off, as a sentence after a line's own (with its space), or '' for nothing: the switch by its
// name and its session's, or the first and how many more.
function switchesOff(switches) {
  const on = (Array.isArray(switches) ? switches : []).filter((one) => one?.name);
  if (!on.length) return '';
  if (on.length > 1) return ` ${on[0].name} and ${on.length - 1} more go off until you turn them on again.`;
  const session = on[0].session ? ` for “${on[0].session}”` : '';
  return ` ${on[0].name} goes off${session} until you turn it on again.`;
}

// The line for how things stand (`found`, as the app sends it: {state, detail, since, busy, reload, update}), or null
// for none: none while all's well (ready, updated, an agent's own build), no session needs reloading and no new version
// is out, and none once you've put it away with its ×, which `away` keeps by the line's key (its state, the reload's,
// or the update's) as when it began (the update's, as its version), so it comes back only once things have changed.
// `busy` while what a press set going is under way: its button waits; `done` when it says all went well. `key` and
// `since` are what its × keeps, and `also` what else it puts away.
function installLine(found, away) {
  const reload = reloadLine(found?.reload, found?.state === 'added');
  if (reload && away?.[reload.key] !== found.reload.since)
    return { button: null, action: null, done: false, ...reload, busy: !!found.busy, since: found.reload.since,
             also: found.state === 'added' ? { added: found.since } : {} };
  const line = INSTALL_LINES[found?.state];
  const update = updateLine(found?.update);
  if (!line || (line.close && found.since != null && away?.[found.state] === found.since))
    return update && (!update.close || away?.update !== update.since) ? update : null;
  let text = line.text;
  if (found.state === 'failed' && String(found.detail || '').trim()) {
    const said = String(found.detail).trim();
    text = `Couldn't connect to Claude Code (${said.replace(/[.!?]+$/, '')}), so sessions show only part of what they `
      + 'do.';
  }
  // Try Again was pressed, and they still don't take it: what else to do, its button still there.
  if (found.triedAgain && line.after) text += ` ${line.after}`;
  return { text, button: line.button || null, action: line.action || null, close: !!line.close, done: !!line.done,
           busy: !!found.busy, key: found.state, since: found.since, also: {} };
}

// Your × on the line: kept by its key, as the time it began, so it holds until things have changed.
function putAway(away, line) {
  return line?.key && line.since != null ? { ...away, ...line.also, [line.key]: line.since } : away;
}
