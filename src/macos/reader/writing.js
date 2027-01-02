let writing,
  pendingCitation,
  // The notes in the Notebook when it isn't all of them, and how far down it was left, if
  // the open note came from it.
  fewNotes = null,
  notebookTop = null;
function notesPlace() {
  if ($('notes').dataset.gone) return null;
  const empty = !!writing && !writing.body.trim();
  return { view: writing ? 'note' : 'notebook', note: writing, fewNotes, notebookTop, top: $('notes').scrollTop, empty };
}
const canReopenNotes = ({ note, fewNotes: some }) =>
  note ? !note.body.trim() || state.notes.includes(note) : !some || some.some((m) => state.notes.includes(m));
function reopenNotes({ note, fewNotes: some, notebookTop: listTop, top, full }) {
  if (note) {
    editNote(note, full);
    notebookTop = listTop;
    $('notes').querySelector('textarea').setSelectionRange(...fieldPlaces.get(note));
  } else notebook(some, top, null, full);
  $('notes').scrollTop = top;
}
function leaveNote() {
  const m = writing,
    kept = m?.body.trim();
  closePanels();
  // An abandoned note hands its passage back. A finished one is done.
  if (m && !kept) selectedRange(m);
}
function dropEmptyNote() {
  const m = writing;
  writing = null;
  syncSolid();
  if (!m || m.body.trim()) return;
  state.notes = state.notes.filter((n) => n !== m);
  persist();
  paintNotes();
}
function removeNote(m) {
  const notes = $('notes');
  state.notes = state.notes.filter((n) => n !== m);
  const restore = () => {
    state.notes.push(m);
    persist();
    paintNotes();
    if (notes.hidden || writing) return;
    if (notes.dataset.gone) editNote(m, onFullPage());
    else notebook(fewNotes, notes.scrollTop, m, onFullPage());
  };
  removals.push(restore);
  if (!notes.hidden) goneItems.set(m, restore);
  persist();
  paintNotes();
}
// Where each note sits in the book. Notes never move once written.
const noteSpans = new WeakMap();
function noteSpan(m) {
  let span = noteSpans.get(m);
  if (!span) {
    span = [m.a, m.b || m.a].map((p) => chapters[p.i].start + offsetOf(p));
    noteSpans.set(m, span);
  }
  return span;
}
// The first line of a passage that is on the page.
function firstLine(m, v = view.getBoundingClientRect()) {
  return Array.from(interval(m.a, m.b)?.getClientRects() || []).find(
    (q) => q.width > 0 && q.top >= v.top && q.bottom <= v.bottom && q.left >= v.left && q.right <= v.right
  );
}
// A stroke covers the whole height of its line, which the text's own box leaves out.
function strokeTop(line) {
  const el = interval(writing.a, writing.b).startContainer.parentElement.closest(blockTags),
    tall = el && parseFloat(getComputedStyle(el).lineHeight),
    mid = line.top + line.height / 2,
    box = el && Array.from(el.getClientRects()).find((q) => q.left <= line.left + 1 && q.right >= line.right - 1 && q.top <= mid && q.bottom >= mid);
  return box && tall ? box.top + Math.floor((mid - box.top) / tall) * tall : line.top;
}
let marginTop = 0;
function renderMargins() {
  freshContents();
  const root = $('margins'),
    edge = root.offsetTop,
    held = root.contains(document.activeElement) && document.activeElement.about;
  root.replaceChildren();
  root.className = '';
  marginTop = view.scrollTop;
  if (startup) return;
  const asked = askedPassages();
  if (margin && !readOnly && !state.disabled) root.append(askLine());
  if (!state.notes.length && !asked.length) return;
  const shown = shownSpan();
  if (!shown) return;
  const v = view.getBoundingClientRect(),
    items = [];
  for (const m of [...state.notes, ...asked]) {
    if (m === writing) continue;
    const [from, to] = noteSpan(m);
    if (to <= shown[0] || from >= shown[1]) continue;
    const rect = firstLine(m, v);
    if (rect) items.push({ m, y: rect.top - edge, h: rect.height });
  }
  items.sort((a, b) => a.y - b.y || a.m.a.byte - b.m.a.byte);
  if (margin) showBeside(items);
  else showPins(items, v);
  // An answer can arrive while the keyboard is on one of these.
  if (held) [...root.querySelectorAll('button')].find((b) => b.about === held)?.focus({ preventScroll: true });
}
// A pin stands for the notes of a few lines, or for their questions. In a low window it
// stands for more of them, so that every pin has room.
function showPins(items, v) {
  const root = $('margins'),
    room = root.clientHeight;
  let groups;
  for (let span = 34; ; span *= 1.5) {
    groups = [];
    for (const { m, y } of items) {
      const near = groups.findLast((g) => !g.list[0].turns === !m.turns);
      if (near && near.y + span >= y) near.list.push(m);
      else groups.push({ y, list: [m] });
    }
    if (groups.length * 30 <= room || span > room) break;
  }
  let free = 0;
  for (const g of groups) {
    g.y = Math.max(g.y, free);
    free = g.y + 30;
  }
  free = room;
  for (const g of groups.toReversed()) {
    g.y = Math.min(g.y, free - 30);
    free = g.y;
  }
  for (const { y, list } of groups) {
    const [m] = list,
      many = list.length > 1,
      b = m.turns
        ? button(many ? list.length + ' questions' : 'Open question', () => (many ? showIndex() : openQuestion(m)))
        : button(many ? list.length + ' notes' : 'Open margin note', () => (many ? notebook(list) : editNote(m)));
    b.className = 'pin';
    b.about = m;
    b.style.top = y + 'px';
    b.style.left = Math.round(v.left + (view.offsetWidth + book.clientWidth) / 2 + 6) + 'px';
    if (many && !m.turns) b.textContent = list.length > 99 ? '99+' : list.length;
    else b.replaceChildren(icon(m.turns ? 'ask' : 'notes'));
    root.append(b);
  }
}
function askLine() {
  const b = button('Ask about this page', () => askHere(true));
  b.id = b.about = 'askLine';
  b.title = 'Ask · ⌘J';
  b.prepend(icon('ask'));
  b.style.left = margin.left + 'px';
  b.style.width = margin.width + 'px';
  return b;
}
function besideRow(m) {
  const turn = m.turns?.[0],
    words = node('span', (turn ? sinceAsked(m) : m.body).replace(/\s+/g, ' ').trim()),
    b = button('', () => (turn ? openQuestion(m) : editNote(m)));
  b.title = '';
  b.about = m;
  b.className = 'beside';
  b.style.left = margin.left + 'px';
  b.style.width = margin.width + 'px';
  b.setAttribute('aria-label', (turn ? 'Question: ' + turn.question : 'Note: ' + m.body).slice(0, 200));
  b.append(icon(turn ? 'ask' : 'notes'));
  if (turn) b.append(node('b', turn.question));
  b.append(words);
  return b;
}
// Each one sits at the height of its line. Neighbors push each other just far enough apart,
// and a crowded page keeps a line each. What still has no room is one button away.
function showBeside(items) {
  const root = $('margins'),
    notes = $('notes'),
    card = writing && notes.matches('.docked:not([hidden])') ? notes.getBoundingClientRect() : null,
    edge = root.offsetTop,
    foot = ($('askLine') && !card ? $('askLine').offsetTop : root.clientHeight) - 10,
    runs = card ? [[8, card.top - edge - 10], [card.bottom - edge + 10, foot]] : [[8, foot]],
    near = (x) => +(!!card && x.y >= card.top - edge),
    // The button for the rest goes last, or above an open note that reaches the foot.
    spot = runs.findLastIndex(([from, to]) => to - from >= 32),
    left = [];
  for (const x of items) root.append((x.row = besideRow(x.m)));
  const lists = runs.map((_, k) => items.filter((x) => near(x) === k)),
    measure = () => items.forEach((x) => (x.tall = x.row.offsetHeight + 4)),
    fits = (k) => lists[k].reduce((sum, x) => sum + x.tall, -4) <= runs[k][1] - runs[k][0];
  measure();
  if (!lists.every((_, k) => fits(k))) {
    root.className = 'brief';
    measure();
    const drop = (k) => {
      const [from, to] = runs[k];
      let sum = lists[k].reduce((sum, x) => sum + x.tall, -4);
      while (lists[k].length && sum > to - from - (k === spot && left.length ? 32 : 0)) {
        const x = lists[k].pop();
        sum -= x.tall;
        left.push(x);
      }
    };
    for (const k of runs.keys()) if (k !== spot) drop(k);
    if (spot >= 0) drop(spot);
    for (const x of left) x.row.remove();
  }
  for (const [k, list] of lists.entries()) {
    let y = runs[k][0];
    for (const x of list) {
      x.top = Math.max(y, x.y + x.h / 2 - 15.5);
      y = x.top + x.tall;
    }
    y = runs[k][1] - (k === spot && left.length ? 32 : 0) + 4;
    for (const x of list.toReversed()) {
      y = x.top = Math.min(x.top, y - x.tall);
      x.row.style.top = Math.round(x.top) + 'px';
    }
  }
  // A note as tall as the window leaves no room for it. That note has a way to all of them.
  if (!left.length || spot < 0) return;
  const more = node('div', '', 'others'),
    questions = left.filter((x) => x.m.turns).length,
    add = (n, word, open) => {
      if (!n) return;
      const b = button(n + ' more ' + word + (n === 1 ? '' : 's'), open);
      b.about = word;
      more.append(b);
    };
  add(left.length - questions, 'note', () => notebook(left.map((x) => x.m).filter((m) => !m.turns)));
  add(questions, 'question', () => showIndex());
  more.style.left = margin.left + 'px';
  more.style.top = runs[spot][1] - 28 + 'px';
  root.append(more);
}
// Scrolling moves what is beside the text along with it, until it is placed again.
function moveMargins() {
  const by = marginTop - view.scrollTop;
  for (const n of $('margins').children) if (n.id !== 'askLine') n.style.translate = '0 ' + by + 'px';
}
// Beside the page a note grows with its text and stays at the height of its passage.
function fitNote() {
  const notes = $('notes'),
    field = writing && !notes.hidden && notes.querySelector('textarea'),
    beside = field && notes.matches('.docked'),
    line = field && firstLine(writing);
  if (!field) {
    notes.style.top = '';
    return;
  }
  // Its passage is in sight, in the same color.
  notes.querySelector('blockquote').hidden = beside && !!line;
  field.style.height = '';
  notes.style.top = '';
  if (!beside) return;
  // It stops at the height of the window, and the text scrolls inside. Its buttons stay.
  const read = field.scrollTop,
    size = (lift) => {
      notes.style.setProperty('--lift', lift + 'px');
      field.style.height = 'auto';
      const all = field.scrollHeight;
      field.style.height = '0';
      field.style.height = Math.min(all, innerHeight - 72 - notes.offsetHeight) + 'px';
      return innerHeight - 12 - notes.offsetHeight;
    },
    // The stroke starts where the one on the page does. The words are level with the line's.
    top = line ? strokeTop(line) : 60;
  let low = size(line ? Math.max(4, line.top + line.height / 2 - 10.5 - top) : 5);
  // Moved up by the foot of the window, it is level with nothing and needs no room above.
  if (low < top) low = size(5);
  field.scrollTop = read;
  notes.style.top = Math.max(60, Math.min(low, top)) + 'px';
}
let targetName = '',
  quoteButton,
  noteButton;
function setupWriting() {
  paths.pair = 'M3 4h18v16H3zM11 4v16';
  const pair = tool('Read beside your note · F6 switches', () => send('pair'), 'pair');
  pair.id = 'pair';
  state.notes ??= [];
  for (const m of state.notes) if (typeof m.body !== 'string') m.body = '';
  state.citations ??= [];
  paths.notes = 'M5 3h15v18H5zM3 8h4M3 16h4M11 8h5M11 12h4';
  noteButton = tool('Notebook', () => toggleMargin($('notes'), leaveNote, () => notebook()), 'notes');
  panelTools.notes = noteButton;
  tailButton('note', 'Note', () => editNote());
  quoteButton = tailButton('quote', 'Choose insertion point', () => quote(false), 'Meta+Enter');
  tailButton('copy', 'Copy with source', () => quote(true));
  send('target');
  paintNotes();
}
function showTarget({ name, status }) {
  targetName = name;
  syncLead();
  if (status === 9 && pendingCitation) {
    state.citations = state.citations.filter((c) => c.id !== pendingCitation);
    persist();
  }
  if (status !== 5) pendingCitation = null;
  quoteButton.setAttribute('aria-label', name ? 'Quote to ' + name : 'Choose insertion point');
  describeTail();
  if (status === 7) {
    landQuote();
    $('said').textContent = 'Quoted in ' + name;
    getSelection().removeAllRanges();
  }
  if (status === 9) warn('The note changed, so nothing was inserted. Check the insertion point and quote again.');
}
function paintNotes() {
  paintPassages('annotated', state.notes);
  renderMargins();
  drawTrack();
}
function showNotes(title, up, full) {
  const notes = $('notes');
  marginTurn++;
  if (notes.hidden) hidePanels();
  else {
    hideGlances();
    dropEmptyNote();
  }
  notes.hidden = false;
  notes.classList.toggle('full', full);
  notes.dataset.view = 'list';
  notes.style.top = '';
  delete notes.dataset.gone;
  quiet(false);
  const bar = node('div', '', 'bar');
  bar.append(marginTitle(title, up), pageControl(notes), closeControl(leaveNote));
  notes.replaceChildren(bar);
  labelPage(notes);
  notes.scrollTop = 0;
  dock();
  syncTools();
}
const allNotes = (held) => ['All notes', () => notebook(null, notebookTop, held, onFullPage())];
// It opens at this chapter, or where it was left with the note that was open in hand.
function notebook(some = null, top = null, held = null, full = false) {
  showNotes('Notebook', some && allNotes(null), full);
  fewNotes = some;
  const list = $('notes'),
    shown = inOrder([...(some || state.notes), ...goneItems.keys()].filter((m, k, all) => all.indexOf(m) === k && (goneItems.has(m) || state.notes.includes(m)))),
    rows = new Map();
  if (!shown.length)
    list.append(node('p', 'Select a passage and choose Note, or just start typing.', 'empty'));
  for (const m of shown) {
    const entry = node('div', '', 'entry');
    if (goneItems.has(m)) {
      entry.append(goneRow(m, 'Note deleted'));
      list.append(entry);
      rows.set(m, entry.querySelector('button'));
      continue;
    }
    const quoted = listRow(m.text.replace(/\s+/g, ' '), '', () => visit(m.a, m.b, { trail: 'notes', keep: true }));
    quoted.firstChild.classList.add('quoted');
    quoted.setAttribute('aria-label', 'Show in book: ' + m.text.slice(0, 200));
    entry.append(
      quoted,
      listItem(listRow(m.body, chapterAt(m.a.i, offsetOf(m.a)) || chapters[m.a.i].title, () => editNote(m, onFullPage())), 'Delete note', () => {
        removeNote(m);
        notebook(fewNotes, list.scrollTop, m, onFullPage());
      })
    );
    list.append(entry);
    rows.set(m, held === m ? entry.querySelector('.item .row') : quoted);
  }
  const first = rows.has(held) ? held : shown.length ? nearest(shown) : null,
    row = rows.get(first) || list.querySelector('button');
  if ((top === null || (held && !rows.has(held))) && rows.get(first)) list.scrollTop = row.closest('.entry').offsetTop - list.firstChild.offsetHeight;
  else list.scrollTop = top || 0;
  row.focus({ preventScroll: true });
  if (rows.has(held)) row.scrollIntoView({ block: 'nearest' });
}
// A note deleted from its own card leaves one line in its place.
function showDeleted(m) {
  const full = onFullPage();
  showNotes('Note', allNotes(null), full);
  $('notes').dataset.gone = m.id;
  $('notes').append(goneRow(m, 'Note deleted'));
  $('notes').querySelector('.gone button').focus({ preventScroll: true });
}
function editNote(existing, full = false) {
  if (readOnly) return;
  const s = selection();
  if (!existing && (!s || s.text.length > 32000)) {
    warn('Select a shorter passage.');
    return;
  }
  keepCaret();
  const m = existing || { id: newID(), a: s.a, b: s.b, text: s.text, body: '' };
  if ($('notes').hidden) notebookTop = null;
  else if (!writing && !$('notes').dataset.gone) notebookTop = $('notes').scrollTop;
  showNotes('Note', allNotes(m), full);
  goneItems.clear();
  writing = m;
  $('notes').dataset.view = 'note';
  if (!state.notes.includes(m)) state.notes.push(m);
  getSelection().removeAllRanges();
  paintNotes();
  const field = node('textarea'),
    foot = node('div', '', 'foot'),
    remove = button('Delete', () => {
      removeNote(m);
      writing = null;
      showDeleted(m);
    });
  field.value = m.body;
  field.placeholder = 'Write a note…';
  field.setAttribute('aria-label', 'Note');
  field.oninput = () => {
    m.body = field.value;
    remove.hidden = !m.body.trim();
    fitNote();
    renderMargins();
    saveDraft();
  };
  field.onkeydown = (e) => {
    if (e.key !== 'Enter' || !e.metaKey || e.isComposing) return;
    e.preventDefault();
    leaveNote();
    // It is done, so its button goes to the Notebook.
    delete leftAt.notes;
  };
  remove.className = 'danger';
  remove.hidden = !m.body.trim();
  foot.id = 'noteFoot';
  foot.append(remove);
  $('notes').append(node('blockquote', m.text.trim()), field, foot);
  fitNote();
  syncSolid();
  renderMargins();
  field.focus({ preventScroll: true });
  field.setSelectionRange(field.value.length, field.value.length);
}
function quote(copy) {
  const s = selection();
  if (!s || pendingCitation || (readOnly && !copy)) return;
  if (!copy && !targetName) {
    send('switch');
    return;
  }
  if (s.text.length > 32000) {
    warn('Select a shorter passage.');
    return;
  }
  const c = chapters[s.a.i],
    t = at(s.a)[0],
    p = t.parentElement.closest('p');
  const number = p ? Array.from(c.el.querySelectorAll('p')).indexOf(p) + 1 : 0;
  const label = [doc.author, $('title').textContent, c.title, number ? '¶ ' + number : '']
    .filter(Boolean)
    .map((x) => x.slice(0, 56))
    .join(' · ');
  if (copy) {
    send('copy', s.text + '\n\n— ' + label);
    return;
  }
  const id = newID();
  pendingCitation = id;
  state.citations.push({ id, a: s.a, b: s.b });
  send('quote', { id, label, text: s.text, state: snapshot() });
}
function openCitation(link) {
  const m = state.citations.find((c) => c.id === link.split('/')[2]);
  if (!m) {
    warn('The passage behind this quote can’t be found.');
    return;
  }
  visit(m.a, m.b);
}
document.addEventListener(
  'keydown',
  (e) => {
    if (!doc || e.isComposing) return;
    if (e.key === 'F6') {
      e.preventDefault();
      nextSurface();
    }
    if (e.target.closest('textarea,input')) return;
    if (
      !e.metaKey &&
      !e.ctrlKey &&
      !e.altKey &&
      e.key.length === 1 &&
      e.key !== ' ' &&
      selection() &&
      !readOnly
    ) {
      e.preventDefault();
      editNote();
      const f = $('notes').querySelector('textarea');
      if (f && document.activeElement === f) {
        f.value = e.key;
        f.oninput();
      }
      return;
    }
    if (e.metaKey && e.key === 'Enter' && selection()) {
      e.preventDefault();
      quote(false);
    }
  },
  true
);
$('notes').addEventListener('keydown', (e) => stepRows($('notes'), e));
window.addEventListener('focus', () => {
  if (doc && !selection() && !pendingCitation) send('target');
});
