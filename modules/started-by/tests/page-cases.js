// The started-by module's part of the page, run outside the app by test.sh: which session started which, each family
// together in the list, folding, the count's words, ended helpers and the rows made for them, and a family as it's
// drawn (started-by.js, started-by-view.js). Every name, folder and message here is made up.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

load('tests/page-harness.js');  // the stand-ins, the page's scripts and the helpers below use

const SHOP = '/work/shop', GARDEN = '/work/garden';
const inShop = (fields) => session({ cwd: SHOP, git: { branch: 'main', root: SHOP }, ...fields });
// A reply you've read: you were on it a moment after it came.
const read = (at, words = 'Done.') => ({ lastReply: words, lastReplyAt: at, statusUpdatedAt: at, seenAt: at + 1000 });
const placeAll = (sessions, now = NOW) => placeRows(sessions.map((s) => ({ s, kind: classify(s, now, view()) })), {},
                                                    () => false);
// The rows as the module hands them on: each id, a main session's count in its words, a helper's main session, and
// whether it has ended or was made.
const shape = (given) => (given ? given.rest.map((p) => {
  const f = p.s.family;
  if (f?.helpers) {
    const w = helperWords(f.helpers, f.helpers.open);
    return `${p.s.sessionId} [${[w.count, w.work, w.asks].filter(Boolean).join(' · ')}${f.helpers.open ? '' : ', folded'}]`;
  }
  return f?.under ? `  ${p.s.sessionId} <${[f.under, f.ended ? 'ended' : '', f.made ? 'made' : ''].filter(Boolean)
    .join(' ')}>` : p.s.sessionId;
}) : null);

// The shop's sessions: a main session at work, two of its helpers in the background, a tab it opened through
// Whozmove; and a lead with a member. The garden's has none.
const checkout = inShop({ sessionId: 'checkout', name: 'Fix the discount at checkout', status: 'busy',
                          lastPrompt: 'Fix the discount, with tests', lastPromptAt: min(14), statusUpdatedAt: min(14) });
const reviewer = inShop({ sessionId: 'reviewer', name: 'reviewer', startedBy: 'checkout', status: 'busy',
                          lastPromptAt: min(9), statusUpdatedAt: min(9), activity: 'Reading cart/discount.js' });
const tests = inShop({ sessionId: 'tests', name: 'Run the cart tests', startedBy: 'checkout', status: 'busy',
                       lastPromptAt: min(8), statusUpdatedAt: min(8) });
const changelog = inShop({ sessionId: 'changelog', name: 'Update the changelog', openedBy: 'checkout',
                           lastPromptAt: min(7), ...read(min(6), 'Added a line under Unreleased') });
const garden = session({ sessionId: 'garden', name: 'Water schedule', cwd: GARDEN, git: { branch: 'main', root: GARDEN },
                         lastPromptAt: min(40), ...read(min(38)) });
const onboard = inShop({ sessionId: 'onboard', name: 'Draft the onboarding emails', lastPromptAt: min(30),
                         ...read(min(29)) });
const shop = [checkout, reviewer, tests, changelog, garden, onboard];

section('Who started a session (starterOf, leadsOf)');
const leadOf = leadsOf([{ sessionId: 'maple', team: { role: 'lead', leads: ['wren', 'birch', 'maple'] } }]);
show('Claude Code\'s tie; a tab Whozmove opened; a member, by its lead; a member no lead names; one that names '
     + 'itself; none', [starterOf(reviewer, leadOf), starterOf(changelog, leadOf),
                        starterOf({ sessionId: 'wren', team: { role: 'member' } }, leadOf),
                        starterOf({ sessionId: 'moss', team: { role: 'member' } }, leadOf),
                        starterOf({ sessionId: 'self', startedBy: 'self' }, leadOf), starterOf(garden, leadOf)]);
show('a lead never leads itself', leadOf.has('maple'));

section('Each session\'s main session (mainsOf)');
// Given each session, or a row as placed ({ s, was }), which a module's row that stands for several sessions says.
const mainsShown = (rows) => [...mainsOf(rows.map((r) => (r.s ? r : { s: r })))].filter(([id, main]) => id !== main)
  .map(([id, main]) => `${id}→${main}`).join(' ') || '(none)';
show('a helper\'s helper goes under the same main session: one level',
     mainsShown([{ sessionId: 'a' }, { sessionId: 'b', startedBy: 'a' }, { sessionId: 'c', startedBy: 'b' }]));
show('a helper whose starter isn\'t listed is a row of its own; so is one that names itself',
     mainsShown([{ sessionId: 'b', startedBy: 'gone' }, { sessionId: 'self', startedBy: 'self' }]));
show('a chain that comes back on itself: each in the loop its own, one leading into it under the first it reaches',
     mainsShown([{ sessionId: 'x', startedBy: 'y' }, { sessionId: 'y', startedBy: 'x' }, { sessionId: 'z', startedBy: 'x' }]));
show('a member in its team\'s area, and an area\'s own row, stay where the areas put them',
     mainsShown([{ sessionId: 'lead', team: { role: 'lead', leads: ['in-area', 'out'] } },
                 { sessionId: 'in-area', team: { role: 'member', area: { id: 'checkout' } } },
                 { sessionId: 'out', team: { role: 'member' } },
                 { s: { sessionId: 'area|/work/shop|checkout' }, was: ['in-area', 'in-area-too'] },
                 { sessionId: 'under-area', startedBy: 'area|/work/shop|checkout' }]));

section('The list\'s families (helperGroups)');
show('as placed: newest message first', placeAll(shop).map((p) => p.s.sessionId));
show('…each family together where its first-placed row is, the main session first',
     shape(helperGroups(placeAll(shop))));
show('no helper listed: nothing to do, the list as it was', helperGroups(placeAll([checkout, garden])));
const asking = { ...reviewer, status: 'waiting', statusUpdatedAt: min(1),
                 ask: { id: 'q-review', tool: 'AskUserQuestion', input: {}, at: min(1) } };
const quiet = asSent({ ...checkout, status: 'idle', lastPromptAt: min(60), ...read(min(55)) });
const idleTests = asSent({ ...tests, status: 'idle', lastPromptAt: min(57), ...read(min(56)) });
show('a family whose newest message is older than the garden\'s goes under it',
     shape(helperGroups(placeAll([quiet, asSent({ ...reviewer, status: 'idle', lastPromptAt: min(58),
                                                  ...read(min(57)) }), garden, idleTests]))));
show('a helper\'s request lifts its family above the garden, whose message is newer than the main session\'s',
     shape(helperGroups(placeAll([quiet, asking, garden, idleTests]))));
const away = { ...reviewer, cwd: GARDEN, git: { branch: 'main', root: GARDEN } };
show('a helper in another project goes under its main session\'s project',
     helperGroups(placeAll([checkout, away])).rest.map((p) => `${p.s.sessionId}: ${p.project?.key ?? '(its own)'}`));
show('a helper whose starter isn\'t listed is a row of its own',
     shape(helperGroups(placeAll([reviewer, { ...tests, startedBy: 'gone' }, checkout]))));
show('a row that names itself is a main session', shape(helperGroups(placeAll([{ ...garden, startedBy: 'garden' }]))));

section('Where a family goes while a row of it is held (helperGroups)');
// Rows as placeRows gives them, the reviewer pressed: it keeps the place it was last shown in, at the bottom, though
// its message is newer than the garden's.
const heldBefore = { reviewer: { s: reviewer, kind: 'idle', latest: min(90), quiet: true } };
const heldPlaced = placeRows(shop.map((s) => ({ s, kind: classify(s, NOW, view()) })), heldBefore,
                             (id) => id === 'reviewer');
show('as placed: the held row at the bottom, below the rest', heldPlaced.map((p) => p.s.sessionId + (p.held ? '*' : '')));
show('its family goes where it is, not where its first-placed row is', shape(helperGroups(heldPlaced)));
show('nothing held: where its first-placed row is, as before', shape(helperGroups(placeAll(shop))));

section('Folded (helpersShut)');
const folding = [checkout, asking, tests, changelog];
show('open', shape(helperGroups(placeAll(folding))));
show('folded: the helper that asks you stays, the count says them all',
     shape(helperGroups(placeAll(folding), { checkout: true })));
show('…so does one you\'re on', shape(helperGroups(placeAll([checkout, reviewer, { ...tests, focused: true }]),
                                                   { checkout: true })));
show('…a helper whose reply you haven\'t read folds away with the rest',
     shape(helperGroups(placeAll([checkout, reviewer, { ...changelog, seenAt: undefined, onItAt: undefined }]),
                        { checkout: true })));
show('…a family whose only helper has a reply you haven\'t read folds to the main session alone',
     shape(helperGroups(placeAll([checkout, { ...changelog, seenAt: undefined, onItAt: undefined }]),
                        { checkout: true })));
show('…open, that helper shows as it did',
     shape(helperGroups(placeAll([checkout, { ...changelog, seenAt: undefined, onItAt: undefined }]))));
const tabAsking = { ...tests, tabAsk: { at: min(2), words: 'Write the release notes.', terminal: 'Terminal' } };
show('…and one whose row has a card waiting for a press (a tab a session asks for): the row part says, naming no card',
     shape(helperGroups(placeAll([checkout, reviewer, tabAsking]), { checkout: true })));
show('…none without one', shape(helperGroups(placeAll([checkout, reviewer, tests]), { checkout: true })));
show('…and one whose job waits on you (the team\'s `waits`)',
     shape(helperGroups([...placeAll([checkout, reviewer]), { ...placeAll([tests])[0], waits: true }],
                        { checkout: true })));

section('The count\'s words (helperWords)');
show('one; at work and asking; two asking; all ended; folded',
     [helperWords({ count: 1, atWork: 0, asks: 0, done: false }, true),
      helperWords({ count: 3, atWork: 1, asks: 1, done: false }, true),
      helperWords({ count: 4, atWork: 2, asks: 2, done: false }, true),
      helperWords({ count: 2, atWork: 0, asks: 0, done: true }, true),
      helperWords({ count: 3, atWork: 0, asks: 0, done: false }, false)]);
show('what it counts: at work in the background too, asking by a request, a job\'s step on you or a card for a press, '
     + 'done only when all have ended', [helperCount([{ s: {}, kind: 'busy' }, { s: {}, kind: 'background' },
                                                      { s: {}, kind: 'needs' }, { s: {}, kind: 'idle', waits: true },
                                                      { s: tabAsking, kind: 'busy' }]),
                      helperCount([{ s: { status: 'closed' }, kind: 'seen' }, { s: { status: 'closed' }, kind: 'idle' }])]);

section('An ended teammate (its own kept row)');
const lead = inShop({ sessionId: 'maple', name: 'maple-tab', lastPrompt: 'Run the search box', lastPromptAt: min(30),
                      ...read(min(4)), team: { role: 'lead', name: 'Maple', leads: ['wren'] } });
const wren = inShop({ sessionId: 'wren', name: 'wren-tab', startedBy: 'maple', status: 'closed', lastPromptAt: min(25),
                      ...read(min(3), 'The search box is in'), team: { role: 'member', name: 'Wren' } });
show('ended after your last message to its lead: one grey line under it', shape(helperGroups(placeAll([lead, wren]))));
const prompted = asSent({ ...lead, lastPrompt: 'Now the filters', lastPromptAt: min(1) });
show('…gone at your next message to its lead', shape(helperGroups(placeAll([prompted, wren]))));
show('…unless its reply waits on you', shape(helperGroups(placeAll([prompted,
  { ...wren, seenAt: undefined, onItAt: undefined }]))));
show('…by when the page saw it end, where it did: here after your message, so it stays',
     shape(helperGroups(placeAll([prompted, wren]), {}, { wren: { endedAt: min(0.5) } })));
const birch = { ...wren, sessionId: 'birch', name: 'birch-tab', startedBy: undefined, statusUpdatedAt: min(2),
                team: { role: 'member', name: 'Birch' } };
show('a lead with every helper ended, one tied by the team file alone: done',
     shape(helperGroups(placeAll([{ ...lead, team: { ...lead.team, leads: ['wren', 'birch'] } }, wren, birch]))));

section('An ended helper with no row of its own (rememberHelpers, madeHelpers)');
const bg = inShop({ sessionId: 'bg', name: 'Run the cart tests until they pass', startedBy: 'checkout', status: 'busy',
                    lastPrompt: 'Run the cart tests', lastPromptAt: min(8), statusUpdatedAt: min(8) });
const memory = (seen) => Object.entries(seen).map(([id, m]) => `${id} by ${m.by}`
  + `${m.endedAt == null ? ', running' : `, ended ${Math.round((NOW - m.endedAt) / 60000)}m ago`}`);
let seen = rememberHelpers({}, [checkout, bg, garden], min(3));
show('seen running: remembered, with its starter', memory(seen));
const bgDone = asSent({ ...bg, status: 'idle', ...read(min(2), 'Tests pass') });
seen = rememberHelpers(seen, [checkout, bgDone, garden], min(2));
seen = rememberHelpers(seen, [checkout, garden], min(1));
show('gone from the list: ended as the page saw it go, what its row showed kept', [memory(seen), seen.bg.last.lastReply]);
const made = madeHelpers(seen, [checkout, garden]);
show('a row made for it: closed, no process, its own id', made.map((s) => [s.sessionId, s.name, s.status, s.pid,
                                                                             s.entrypoint, s.madeHelper]));
show('…nothing in it is yours to read', classify(made[0], NOW, view()));
show('…under its main session, grey, made', shape(helperGroups(placeAll([checkout, ...made, garden]), {}, seen)));
show('…none while it\'s listed again', madeHelpers(seen, [checkout, bg, garden]).length);
const next = asSent({ ...checkout, lastPrompt: 'And the receipt total', lastPromptAt: min(0.5) });
seen = rememberHelpers(seen, [next, garden], min(0.5));
show('your next message to its main session: forgotten, and no row made', [memory(seen),
                                                                           madeHelpers(seen, [next, garden]).length]);
show('a helper the page never saw running isn\'t remembered: its own kept row says all there is',
     memory(rememberHelpers({}, [checkout, { ...bg, status: 'closed' }], NOW)));
show('one whose main session isn\'t listed any more is forgotten',
     memory(rememberHelpers({ bg: { by: 'checkout', last: {}, endedAt: min(1) } }, [garden], NOW)));
show('a helper\'s helper, ended, is kept under the same main session',
     memory(rememberHelpers({ deep: { by: 'bg', last: {}, endedAt: min(1) } }, [checkout, bg], NOW)));
show('a made row whose main session is on top in a group of its own isn\'t shown',
     shape(helperGroups(placeAll([garden, ...made]), {}, { bg: { endedAt: min(1) } })));

section('Drawn');
// The list as drawn: each project, and each row's id with this module's classes.
const outline = (html) => [...html.matchAll(/<div class="project[^"]*" data-key="([^"]*)"|<div class="row ([^"]*)" data-id="([^"]*)"/g)]
  .map(([, key, cls, id]) => (key ? `[${key}]` : `${id}${cls.split(' ').filter((c) => c.startsWith('sb-')).map((c) => '.' + c).join('')}`))
  .join(' ');
const drawnList = (sessions, shut = {}, seenNow = {}) => {
  const [shutWas, seenWas] = [state.helpersShut, state.helperSeen];
  Object.assign(state, { helpersShut: shut, helperSeen: seenNow });
  const html = groupsHTML(listGroups(placeAll(sessions)), NOW);
  Object.assign(state, { helpersShut: shutWas, helperSeen: seenWas });
  return html;
};
const family = drawnList(shop);
show('each family under its project, each helper marked', outline(family));
const count = family.match(/<span class="sb-count[^"]*"[\s\S]*?<\/span><\/span>/)[0];
show('the chevron alone at the end of the main session\'s title line, with what a press does and the words VoiceOver '
     + 'hears', [count.match(/aria-label="([^"]*)"/)[1], count.match(/aria-expanded="([^"]*)"/)[1],
                count.replace(/<svg[\s\S]*?<\/svg>/, '›').replace(/<[^>]+>/g, '|').replace(/\|+/g, '|')]);
show('…inside the title line\'s end, after its words', /<span class="title-end"><span class="sb-count/.test(family));
const shut = drawnList(folding, { checkout: true });
show('folded: the chevron turned, what a press does, and it turns amber (`asks`) because a helper asks you; no words drawn (false)',
     [outline(shut), shut.match(/class="(sb-count[^"]*)"/)[1], shut.match(/aria-label="((?:Show|Hide)[^"]*)"/)[1],
      /sb-part|sb-asks/.test(shut)]);
show('…not amber while the helpers show, though one asks', /class="sb-count[^"]*\basks\b/.test(drawnList(folding)));
show('…nor folded with none asking (a reply to read isn\'t asking)',
     drawnList([checkout, reviewer, { ...changelog, seenAt: undefined, onItAt: undefined }], { checkout: true })
       .match(/class="(sb-count[^"]*)"/)[1]);
show('a helper says aloud who started it', family.match(/<span class="said-aloud">([^<]*)<\/span>/)[1]);
const grey = drawnList([lead, wren]);
show('an ended teammate: one grey line, its reply after its name, said aloud as ended, nothing under it but its own '
     + 'empty note', [outline(grey), grey.match(/<span class="sb-said">([^<]*)<\/span>/)?.[1],
                      grey.match(/<span class="said-aloud">([^<]*)<\/span>/)?.[1],
                      [...grey.matchAll(/<div class="step-note[^"]*"/g)].map((m) => m[0]),
                      /Stopped · press to carry on/.test(grey)]);
show('…its helper says it was started by its lead as the team names it', grey.includes('started by Maple'));
state.conversationShown = false;
show('…with Show Conversation Text off, no reply', /sb-said/.test(drawnList([lead, wren])));
state.conversationShown = true;
const unreadWren = { ...wren, seenAt: undefined, onItAt: undefined };
show('…a reply still to read: Claude\'s line says it, so not again after the name',
     [/sb-said/.test(drawnList([lead, unreadWren])), /<div class="claude reply"/.test(drawnList([lead, unreadWren]))]);
const onWren = drawnList([lead, { ...wren, focused: true }]);
show('…the one you\'re on keeps its tools, so no empty note covers its work line', /sb-quiet/.test(onWren));
const madeDrawn = drawnList([checkout, ...made, garden], {}, seen.bg ? seen : { bg: { endedAt: min(1) } });
show('a made row: grey, marked made, its tip says it has stopped', [outline(madeDrawn),
                                                                     madeDrawn.match(/data-id="bg" title="([^"]*)"/)?.[1]]);
const odd = drawnList([{ ...checkout, name: '<b>Fix</b> & "ship"' },
                       asSent({ ...reviewer, name: '<img src=x onerror=alert(1)>', status: 'closed',
                                ...read(min(2), '<i>ok</i>') })]);
show('names and replies with markup drawn as text', [/<b>Fix|<img|<i>ok/.test(odd),
  odd.match(/<span class="name">([^<]*)<\/span>/g), odd.match(/<span class="sb-said">([^<]*)<\/span>/)?.[1],
  odd.match(/<span class="said-aloud">([^<]*)<\/span>/)?.[1]]);
show('a row that names itself draws no count and no indent', outline(drawnList([{ ...garden, startedBy: 'garden' }])));

section('Presses');
var cancelAnimationFrame = () => {};  // the page's, which the stand-ins leave out: nothing is drawn here
{
  const [shutWas, opened, last] = [state.helpersShut, [], state.last];
  state.helpersShut = {};
  pressHelperCount({ dataset: { helpers: 'checkout' } }, { preventDefault() {} });
  const folded = { ...state.helpersShut };
  const kept = helperFold.keep;
  pressHelperCount({ dataset: { helpers: 'checkout' } }, { preventDefault() {} });
  show('a press on the count folds the helpers, its row kept still; another opens them', [folded, kept,
                                                                                         state.helpersShut]);
  state.helpersShut = shutWas;
  const openWas = openSession;
  openSession = (s, how) => opened.push([s.sessionId, how]);
  state.last = { sessions: [checkout, garden], now: NOW };
  state.helperUnder = { bg: 'checkout' };
  pressMadeHelper({ dataset: { id: 'bg' } }, { preventDefault() {} });
  pressMadeHelper({ dataset: { id: 'nobody' } }, { preventDefault() {} });
  show('a press on a made row opens its main session, as a press on that row does; one with none listed, nothing',
       opened);
  openSession = openWas;
  state.last = last;
}
