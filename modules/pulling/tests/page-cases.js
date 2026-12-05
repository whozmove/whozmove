// The pulling module's part of the page, run outside the app by test.sh: Give to Whozmove as the card's foot draws it
// in each state the app says (pulling-words.js), and the card part's hooks with made-up answers (pulling.js): asked
// once per ticket and folder, a press sent once and only for that ask, an old answer ignored, and the card closed
// once it's given. Nothing is drawn. Every ticket and folder is made up.
// Copyright (C) 2026 Satyaraj · SPDX-License-Identifier: GPL-3.0-or-later

load('tests/page-harness.js');  // the stand-ins, the page's scripts and the helpers below use

const sent = [];
window.webkit = { messageHandlers: { panel: { postMessage: (msg) => sent.push(msg) } } };

section('Give to Whozmove, as the foot draws it');
show('not offered', pullingGiveHTML({ offered: false, line: 'x' }));
show('nothing said yet', pullingGiveHTML(null));
show('yours', pullingGiveHTML({ offered: true, line: 'Labels PAY-170 whozmove: Whozmove starts it when a folder is free',
                                button: 'Give to Whozmove' }));
show('unassigned', pullingGiveHTML({ offered: true, line: 'Assigns PAY-171 to you and labels it whozmove',
                                     button: 'Take It for Whozmove' }));
show('someone else\'s: a line, no button', pullingGiveHTML({ offered: true,
  line: 'PAY-172 is Ana\'s: only your tickets start by themselves' }));
show('labelling: its button waits', pullingGiveHTML({ offered: true, line: 'Labels PAY-170 whozmove',
                                                      button: 'Labelling…', busy: true }));
show('couldn\'t label: said as a warning, with Try Again', pullingGiveHTML({ offered: true, warn: true,
  line: 'Couldn\'t label PAY-171: Couldn\'t reach it', button: 'Try Again' }));
show('a tracker\'s words, escaped', pullingGiveHTML({ offered: true, line: 'Couldn\'t read <b>PAY-1</b>' }));

section('The card part');
const part = core.startCardParts.find((p) => p.name === 'pulling');
const api = { refreshed: 0, closed: 0, refresh() { this.refreshed++; }, close() { this.closed++; } };
const card = { folder: '/code/acme-shop' };
let ticket = { tracker: 'Jira', site: 'acme.atlassian.net', key: 'PAY-170' };
core.cardTicket = () => ticket;
show('drawn before the app answers', part.foot(card, api));
show('asked once', sent.map((m) => `${m.type} ${m.asked} ${m.key} ${m.folder}`));
part.foot(card, api);
show('drawn again: not asked again', sent.length);
pullingGiveSaid({ asked: 1, offered: true, line: 'Labels PAY-170 whozmove: Whozmove starts it when a folder is free',
                  button: 'Give to Whozmove' });
show('its answer drawn', [part.foot(card, api), api.refreshed]);
const press = (cls) => part.press({ closest: (sel) => (sel === cls ? {} : null) }, card);
show('a press elsewhere on the card isn\'t its', press('.c-go'));
show('Give to Whozmove pressed', [press('.pu-give'), sent.slice(-1)[0], part.foot(card, api)]);
show('pressed again while it waits: nothing sent', [press('.pu-give'), sent.length]);
ticket = { ...ticket, key: 'PAY-171' };
part.foot(card, api);
show('another ticket on the card: asked afresh', sent.slice(-1)[0]);
pullingGiveSaid({ asked: 1, offered: true, given: true, line: 'Whozmove starts PAY-170 when a folder is free' });
show('the old ask\'s answer: ignored', [api.closed, part.foot(card, api)]);
pullingGiveSaid({ asked: 2, offered: true, given: true, line: 'Whozmove starts PAY-171 when a folder is free' });
show('given: the card closes', api.closed);
ticket = null;
show('no ticket on the card: nothing', part.foot(card, api));
delete window.webkit;
