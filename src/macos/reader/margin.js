// The margin holds a discussion, the list of questions, a note or the Notebook, one at a
// time. It stands beside the page, over part of it in a narrow window, or on a full page.
// However it closes, it comes back as it was left until the book closes.
const leftAt = {};
// What Contents, Find, Marks, Aa or a footnote is over for a moment.
let cover = null;
// The way up from what the margin shows, as a name and an action.
let marginUp = null;
// Counts what the reader opened and closed, so that Back never undoes it.
let marginTurn = 0;
const openMargin = () => document.querySelector('.companion:not([hidden])'),
  openGlance = () => document.querySelector('.glance:not([hidden])'),
  onFullPage = () => !!openMargin()?.classList.contains('full'),
  // Beside the page, or in the footer's place, a panel hides none of the text.
  asideOf = (panel) => panel.matches('.docked, .slim'),
  covered = () => [openMargin(), openGlance()].some((panel) => panel && !asideOf(panel)),
  writingIn = (el) => !!el?.matches('textarea, input[type=search]'),
  stopsIn = (panel) => [...panel.querySelectorAll('button, input, textarea, summary')].filter((x) => x.getClientRects().length);

// Which control had the keyboard, and the caret in a search. An answer that arrives since can
// add controls before it, and a list is drawn again, so its name finds it then. The caret in a
// note or a question stays with its text instead, in fieldPlaces. An older one brought back
// over newer text would have the next key replace it.
const nameOf = (el) => el.id || el.getAttribute('aria-label') || el.textContent,
  alike = (panel, name) => stopsIn(panel).filter((x) => nameOf(x) === name);
function focusIn(panel, el = document.activeElement) {
  if (!panel.contains(el)) return null;
  const name = nameOf(el);
  return { el, name, k: alike(panel, name).indexOf(el), caret: el.matches('input[type=search]') ? [el.selectionStart, el.selectionEnd] : null };
}
// The app gives the keyboard to something the reader did not just click. The next key must
// not remove anything, so a button that deletes gives way to its row, its text or its panel,
// and selected text keeps its caret.
function handKeyboard(el) {
  if (/^(Delete|Remove|Forget)\b/.test(el.getAttribute('aria-label') || el.textContent)) {
    const panel = el.closest('.panel');
    el = [el.closest('.item')?.firstChild, panel?.querySelector('textarea'), panel === ask && askBody, view].find((x) => x && x.getClientRects().length);
  }
  el.focus({ preventScroll: true });
  if (el.matches('textarea')) el.setSelectionRange(el.selectionEnd, el.selectionEnd);
}
function focusAgain(panel, held) {
  if (!held) {
    view.focus({ preventScroll: true });
    return;
  }
  const el = panel.contains(held.el) && held.el.getClientRects().length ? held.el : held.name && alike(panel, held.name)[held.k];
  if (el) {
    handKeyboard(el);
    if (held.caret && writingIn(el)) el.setSelectionRange(...held.caret);
  } else if (panel === ask && askView === 'compose') handKeyboard(question);
  // Anything else gave the keyboard to one of its own as it opened.
  else if (!panel.contains(document.activeElement)) (panel === ask ? askBody : view).focus({ preventScroll: true });
}
// Everything needed to show the margin again as it is now.
function marginPlace(focused) {
  keepCaret();
  const panel = openMargin(),
    at = panel && (panel === ask ? askPlace() : notesPlace());
  return at && { ...at, panel, full: panel.classList.contains('full'), focus: focusIn(panel, focused) };
}
const canReopen = (place) => !!place && (place.panel === ask ? canReopenAsk(place) : canReopenNotes(place));
function reopen(place, focus = true) {
  const turn = marginTurn;
  if (place.panel === ask) reopenAsk(place);
  else reopenNotes(place);
  marginTurn = turn;
  focusAgain(place.panel, focus ? place.focus : null);
}
// The button of a panel hides it, and shows it again with the same thing at the same line.
function toggleMargin(panel, leave, open) {
  const place = leftAt[panel.id];
  // What is over it goes first.
  if (!panel.hidden) openGlance() ? closeGlance() : leave();
  // Contents, Find or Marks took its place, and it is still waiting there.
  else if (cover?.place?.panel === panel && canReopen(cover.place)) {
    cover.place.focus ||= {};
    closeGlance();
  }
  else if (canReopen(place) && !place.empty) reopen({ ...place, focus: place.focus || {} });
  else open();
}

function hideGlances() {
  $('confirm').replaceChildren();
  for (const n of document.querySelectorAll('.glance')) n.hidden = true;
  nav.classList.remove('slim');
  cover = null;
}
// Every way out of a panel passes here, so an empty note never stays behind.
function hidePanels() {
  const panel = openMargin(),
    place = marginPlace();
  // The models are only a step inside a discussion. A deleted note has nothing to return to.
  if (place?.view === 'models') leftAt.ask = place.from ? { ...place.from, panel, full: place.full } : leftAt.ask;
  else if (place) leftAt[panel.id] = place;
  else if (panel) delete leftAt[panel.id];
  hideGlances();
  goneItems.clear();
  for (const n of document.querySelectorAll('.companion')) n.hidden = true;
  dock();
  dropEmptyNote();
  syncTools();
}
function closePanels() {
  marginTurn++;
  hidePanels();
  view.focus({ preventScroll: true });
}
// Contents, Find and Marks take the other side of the page, so the margin waits. The
// others are small enough to open over it.
function glance(id) {
  cancelCoverage();
  const was = cover,
    focus = was ? was.focus : document.activeElement;
  let place = marginPlace(focus) || was?.place;
  const held = place?.focus;
  if (id === 'nav') hidePanels();
  else {
    hideGlances();
    if (!openMargin() && canReopen(place)) reopen(place, false);
    place = null;
  }
  cover = { place, focus, held };
  $(id).hidden = false;
  dock();
  quiet(false);
  syncTools();
}
// Closing it uncovers what was there.
function closeGlance(focus = true) {
  const was = cover,
    type = !$('type').hidden;
  // A list that stays open beside it keeps its own.
  if (!nav.hidden) {
    goneItems.clear();
    // The list this place was chosen from was wanted again, and is done with.
    const step = historyStack.at(-1);
    if (step?.went?.list === navMode && !was?.returned) step.went = null;
  }
  hideGlances();
  dock();
  if (canReopen(was?.place)) reopen(was.place, focus);
  else if (focus) {
    const to = was?.focus,
      panel = openMargin();
    // The reader may be writing there already.
    if (!panel?.contains(document.activeElement)) {
      if (to?.isConnected && to !== document.body && to.getClientRects().length) handKeyboard(to);
      // What is under it was drawn again since, when it took the place of Contents or Find.
      else if (panel && was?.held) focusAgain(panel, was.held);
      else view.focus({ preventScroll: true });
    }
  }
  syncTools();
  if (type && typeSelection) {
    selectedRange(typeSelection);
    typeSelection = null;
  }
}
// The book is about to move. What hides the page makes way, and what stands beside it
// stays. Returns what had to go, for the way back. Back itself moves the book and nothing
// else, even under a sheet in a narrow window.
function makeWay(keep, back) {
  let went = null;
  const over = openGlance();
  if (over === nav && keep && (navMode === 'Find' || !back || asideOf(nav))) {
    const slim = nav.classList.contains('slim');
    if (asideOf(nav) && (back || !slim)) return null;
    if (navMode === 'Find') {
      nav.classList.add('slim');
      dock();
      if (!slim) nav.querySelector('input').focus({ preventScroll: true });
      if (back) return null;
      // What was under the list would cover the match. It waits for Back.
      if (canReopen(cover.place)) went = { place: cover.place, shut: true, turn: marginTurn };
      cover = { place: null, focus: null };
      return went;
    }
    went = { list: navMode, top: nav.scrollTop, seen: markSeen, cover, turn: marginTurn };
    hidePanels();
    view.focus({ preventScroll: true });
    return went;
  }
  const was = over && cover;
  if (over) {
    hideGlances();
    dock();
    if (canReopen(was?.place)) reopen(was.place, false);
    syncTools();
  }
  const place = marginPlace();
  // It keeps the caret it had under what was over it.
  if (place) place.focus ||= was?.place?.focus;
  if (onFullPage()) {
    fillPage(false);
    if (place) went = { place, turn: marginTurn };
  }
  const panel = openMargin();
  if (panel && !asideOf(panel) && !back) {
    hidePanels();
    if (place) went = { place, shut: true, turn: marginTurn };
  }
  return went;
}
// On the way back, what made way returns, unless the reader opened or closed something since.
function bringBack(went) {
  if (!went) return;
  const same = went.turn === marginTurn;
  if (went.list) {
    if (openMargin()) return;
    markSeen = went.seen;
    openNav(went.list, went.top, markSeen);
    if (same) cover = went.cover;
    // An earlier step can still have a list of its own.
    cover = { ...cover, returned: true };
    return;
  }
  const { place, shut } = went,
    now = marginPlace();
  if (!same || !canReopen(place)) return;
  if (!now) shut && reopen(place);
  // It stayed open beside the page. Whatever has the keyboard in it now keeps it.
  else if (!shut && now.panel === place.panel && now.view === place.view && now.thread === place.thread && now.note === place.note)
    reopen({ ...place, focus: now.focus || place.focus });
}

// A full page gives the margin the whole window. The book's own tools leave with the book,
// and the arrow at the left goes one step up inside the margin.
function fillPage(on) {
  const panel = openMargin(),
    held = panel === ask ? readingHold() : panel.scrollTop;
  panel.classList.toggle('full', on);
  labelPage(panel);
  dock();
  if (panel === ask) {
    fitAsk();
    holdReading(held);
    if (askView === 'compose') {
      drawOutline();
      showCaret();
    }
  } else {
    fitNote();
    panel.scrollTop = held;
  }
}
function labelPage(panel) {
  for (const b of panel.querySelectorAll('.fill')) {
    b.textContent = panel.classList.contains('full') ? 'Show the page' : 'Full page';
    b.setAttribute('aria-label', b.textContent);
    b.title = '';
  }
}
function pageControl(panel) {
  const b = button('Full page', () => {
    fillPage(!panel.classList.contains('full'));
    const text = panel.querySelector('textarea');
    handKeyboard(text?.getClientRects().length ? text : b);
  });
  b.className = 'fill';
  return b;
}
function closeControl(leave) {
  const b = button('Close', leave, 'close');
  b.classList.add('shut');
  return b;
}
// Beside the page, the way up is plain words at the start of the bar. On a full page it is
// the window's own arrow, so there is never more than one.
function marginTitle(title, up) {
  marginUp = up;
  if (!up) return node('h2', title);
  const b = button(...up);
  b.title = '';
  b.className = 'up';
  return b;
}
function syncLead() {
  const inside = onFullPage(),
    b = $('back'),
    name = inside ? marginUp?.[0] : targetName || 'Scratch',
    label = (inside ? '' : 'Back to ') + name;
  b.hidden = !name;
  b.lastChild.textContent = name;
  b.title = inside ? '' : label;
  b.setAttribute('aria-label', label);
}
// Escape takes one step: full page, beside the page, page.
function stepOut() {
  if (openGlance()) closeGlance();
  else if (openMargin() === ask && ['models', 'map'].includes(askView)) marginUp[1]();
  else if (onFullPage()) fillPage(false);
  else if (openMargin() === ask) leaveAsk();
  else leaveNote();
}
// F6 goes around the page, the margin and the Scratch note.
function nextSurface() {
  const panel = !$('zoom').open && openMargin();
  if (panel && !panel.contains(document.activeElement)) {
    const stops = stopsIn(panel);
    handKeyboard(stops.find((x) => x.matches('textarea')) || stops.find((x) => x.matches('input, .row')) || stops[0]);
    return;
  }
  // The page has the keyboard when the reader comes back.
  if (!onFullPage() && !$('zoom').open) view.focus({ preventScroll: true });
  send('switch');
}

// What was just removed keeps its row, with the way back, for as long as its list is open.
const goneItems = new Map();
function undoRemoval(restore = removals.at(-1)) {
  const k = removals.lastIndexOf(restore);
  if (k < 0) return false;
  removals.splice(k, 1);
  for (const [item, back] of goneItems) if (back === restore) goneItems.delete(item);
  restore();
  return true;
}
function goneRow(item, text) {
  const row = node('div', '', 'gone'),
    restore = goneItems.get(item),
    b = button('Undo', () => undoRemoval(restore));
  b.title = 'Undo · ⌘Z';
  row.append(node('span', text), b);
  return row;
}
// Up and Down go from row to row, and from the first back to the field above it.
function stepRows(panel, e) {
  const step = { ArrowDown: 1, ArrowUp: -1 }[e.key];
  if (!step || e.isComposing || e.target.matches('textarea')) return;
  const rows = [...panel.querySelectorAll('.row, .gone button')].filter((x) => x.getClientRects().length),
    now = document.activeElement,
    i = rows.indexOf(now.closest('.item')?.firstChild || now),
    to = i < 0 ? (step > 0 ? rows[0] : null) : rows[i + step] || (step < 0 ? panel.querySelector('input') : null);
  e.preventDefault();
  to?.focus();
  // Focus alone can leave a row half under the bar.
  to?.scrollIntoView({ block: 'nearest' });
}
