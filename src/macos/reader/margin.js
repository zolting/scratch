// The margin holds a discussion, the list of questions, a note or the Notebook, one at a
// time. It stands beside the page, over part of it in a narrow window, or on a full page.
// However it closes, it comes back as it was left until the book closes.
const leftAt = {};
// What Contents, Find, Marks, Aa or a footnote is over for a moment.
let cover = null;
// The way up from what the margin shows, as a name and an action.
let marginUp = null;
const openMargin = () => document.querySelector('.companion:not([hidden])'),
  openGlance = () => document.querySelector('.glance:not([hidden])'),
  onFullPage = () => !!openMargin()?.classList.contains('full'),
  // Beside the page, or in the footer's place, a panel hides none of the text.
  asideOf = (panel) => panel.matches('.docked, .slim'),
  covered = () => [openMargin(), openGlance()].some((panel) => panel && !asideOf(panel)),
  writingIn = (el) => !!el?.matches('textarea, input[type=search]'),
  stopsIn = (panel) => [...panel.querySelectorAll('button, input, textarea, summary')].filter((x) => x.getClientRects().length);

// Which control had the keyboard, and the caret in a field.
function focusIn(panel) {
  const el = document.activeElement;
  if (!panel.contains(el)) return null;
  return { k: stopsIn(panel).indexOf(el), caret: writingIn(el) ? [el.selectionStart, el.selectionEnd] : null };
}
function focusAgain(panel, held) {
  const el = held && stopsIn(panel)[held.k];
  if (!el) {
    (held && panel === ask ? askBody : view).focus({ preventScroll: true });
    return;
  }
  el.focus({ preventScroll: true });
  if (held.caret && writingIn(el)) el.setSelectionRange(...held.caret);
}
// Everything needed to show the margin again as it is now.
function marginPlace() {
  const panel = openMargin(),
    at = panel && (panel === ask ? askPlace() : notesPlace());
  return at && { ...at, panel, full: panel.classList.contains('full'), focus: focusIn(panel) };
}
const canReopen = (place) => !!place && (place.panel === ask ? canReopenAsk(place) : canReopenNotes(place));
function reopen(place, focus = true) {
  if (place.panel === ask) reopenAsk(place);
  else reopenNotes(place);
  focusAgain(place.panel, focus ? place.focus : null);
}
// The button of a panel hides it, and shows it again with the same thing at the same line.
function toggleMargin(panel, leave, open) {
  const place = leftAt[panel.id];
  if (!panel.hidden) leave();
  else if (canReopen(place) && !place.empty) reopen({ ...place, focus: place.focus || { k: -1 } });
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
  const place = marginPlace();
  if (place) leftAt[place.panel.id] = place;
  hideGlances();
  goneItems.clear();
  for (const n of document.querySelectorAll('.companion')) n.hidden = true;
  dock();
  dropEmptyNote();
  syncTools();
}
function closePanels() {
  hidePanels();
  view.focus({ preventScroll: true });
}
// Contents, Find and Marks take the other side of the page, so the margin waits. The
// others are small enough to open over it.
function glance(id) {
  cancelCoverage();
  const was = cover,
    focus = was ? was.focus : document.activeElement;
  let place = marginPlace() || was?.place;
  if (id === 'nav') hidePanels();
  else {
    hideGlances();
    if (!openMargin() && canReopen(place)) reopen(place, false);
    place = null;
  }
  cover = { place, focus };
  $(id).hidden = false;
  dock();
  quiet(false);
  syncTools();
}
// Closing it uncovers what was there.
function closeGlance(focus = true) {
  const was = cover,
    type = !$('type').hidden;
  hideGlances();
  goneItems.clear();
  dock();
  if (canReopen(was?.place)) reopen(was.place, focus);
  else if (focus) {
    const to = was?.focus;
    (to?.isConnected && to !== document.body && to.getClientRects().length ? to : view).focus({ preventScroll: true });
  }
  syncTools();
  if (type && typeSelection) {
    selectedRange(typeSelection);
    typeSelection = null;
  }
}
// The book is about to move. What hides the page makes way, and what stands beside it
// stays. Returns what had to go, for the way back.
function makeWay(keep) {
  let went = null;
  const over = openGlance();
  if (over === nav && keep) {
    if (asideOf(nav)) return null;
    if (navMode === 'Find') {
      nav.classList.add('slim');
      dock();
      nav.querySelector('input').focus({ preventScroll: true });
      // What was under the list would cover the match. It waits for Back.
      if (canReopen(cover.place)) went = { place: cover.place, shut: true };
      cover = { place: null, focus: null };
      return went;
    }
    went = { marks: nav.scrollTop, cover };
    closePanels();
    return went;
  }
  if (over) {
    const was = cover;
    hideGlances();
    dock();
    if (canReopen(was?.place)) reopen(was.place, false);
    syncTools();
  }
  const place = marginPlace();
  if (place?.full) {
    fillPage(false);
    went = { place, shut: false };
  }
  const panel = openMargin();
  if (panel && !asideOf(panel)) {
    hidePanels();
    went = { place, shut: true };
  }
  return went;
}
// On the way back, what made way returns. What the reader closed since stays closed.
function bringBack(went) {
  if (!went) return;
  if (went.marks !== undefined) {
    openNav('Marks', went.marks);
    cover = went.cover;
  } else if (canReopen(went.place) && (went.shut || (openMargin() === went.place.panel && sameView(went.place)))) reopen(went.place);
}
function sameView(place) {
  const now = marginPlace();
  return now.view === place.view && now.thread === place.thread && now.note === place.note;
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
  } else panel.scrollTop = held;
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
    panel.querySelector('textarea:not([hidden])')?.focus({ preventScroll: true });
    if (!panel.contains(document.activeElement)) b.focus({ preventScroll: true });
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
  const panel = openMargin();
  if (panel && !panel.contains(document.activeElement)) {
    (panel.querySelector('textarea:not([hidden])') || stopsIn(panel).find((x) => x.matches('input, .row')) || stopsIn(panel)[0]).focus({
      preventScroll: true,
    });
    return;
  }
  // The page has the keyboard when the reader comes back.
  if (!onFullPage()) view.focus({ preventScroll: true });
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
    b = button('Undo', () => undoRemoval(goneItems.get(item)));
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
}
