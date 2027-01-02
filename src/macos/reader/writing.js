let writing, pendingCitation;
function leaveNote() {
  const m = writing;
  writing = null;
  closePanels();
  if (!m) return;
  if (!m.body.trim()) {
    state.notes = state.notes.filter((n) => n !== m);
    persist();
    paintNotes();
  }
  selectedRange(m);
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
function renderMargins() {
  const root = $('margins');
  root.replaceChildren();
  if (startup || !state.notes.length) return;
  const shown = shownSpan();
  if (!shown) return;
  const v = view.getBoundingClientRect(),
    items = [];
  for (const m of state.notes) {
    const [from, to] = noteSpan(m);
    if (to <= shown[0] || from >= shown[1]) continue;
    const r = interval(m.a, m.b);
    const rect =
      r &&
      Array.from(r.getClientRects()).find(
        (q) => q.top >= v.top && q.bottom <= v.bottom && q.left >= v.left && q.right <= v.right
      );
    if (rect) items.push({ m, y: rect.top });
  }
  const groups = [];
  for (const { m, y } of items.sort((a, b) => a.y - b.y)) {
    if (!groups.length || groups.at(-1).y + 34 < y) groups.push({ y, notes: [] });
    groups.at(-1).notes.push(m);
  }
  for (const { y, notes } of groups) {
    const b = button(notes.length === 1 ? 'Open margin note' : notes.length + ' notes', () =>
      notes.length === 1 ? editNote(notes[0]) : notebook(notes)
    );
    b.className = 'pin';
    b.style.top = y + 'px';
    b.style.left = Math.round(v.left + (view.clientWidth + book.clientWidth) / 2 + 6) + 'px';
    if (notes.length === 1) b.replaceChildren(icon('notes'));
    else b.textContent = notes.length > 99 ? '99+' : notes.length;
    root.append(b);
  }
}
let targetName = '',
  quoteButton,
  noteButton;
function setupWriting() {
  paths.pair = 'M3 4h18v16H3zM11 4v16';
  const pair = tool('Read beside note · F6 to switch', () => send('pair'), 'pair');
  pair.id = 'pair';
  state.notes ??= [];
  state.citations ??= [];
  paths.notes = 'M5 3h15v18H5zM3 8h4M3 16h4M11 8h5M11 12h4';
  noteButton = tool('Reading notebook', () => notebook(), 'notes');
  tailButton('note', 'Note', () => editNote());
  quoteButton = tailButton('quote', 'Choose insertion point', () => quote(false), 'Meta+Enter');
  tailButton('copy', 'Copy with source', () => quote(true));
  $('warning').addEventListener('click', () => {
    $('warning').hidden = true;
  });
  send('target');
  paintNotes();
}
function showTarget({ name, status }) {
  targetName = name;
  if (status === 9 && pendingCitation) {
    state.citations = state.citations.filter((c) => c.id !== pendingCitation);
    persist();
  }
  if (status !== 5) pendingCitation = null;
  quoteButton.setAttribute('aria-label', name ? 'Quote to ' + name : 'Choose insertion point');
  describeTail();
  if (status === 7) {
    getSelection().removeAllRanges();
    receive('warning', 'Quoted in ' + name + '.');
  }
  if (status === 9)
    receive('warning', 'The destination changed. Check the insertion point before quoting again.');
}
function paintNotes() {
  paintPassages('annotated', state.notes);
  renderMargins();
  noteButton.title = state.notes.length ? 'Reading notebook · ' + state.notes.length : 'Reading notebook';
}
function showNotes(title) {
  closePanels();
  $('notes').hidden = false;
  quiet(false);
  const bar = node('div', '', 'bar');
  bar.append(
    node('h2', title),
    button('Expand', () => $('notes').classList.toggle('full')),
    button('Close', leaveNote, 'close')
  );
  $('notes').replaceChildren(bar);
  $('notes').scrollTop = 0;
}
function notebook(subset = state.notes) {
  writing = null;
  showNotes('Reading notebook');
  const list = $('notes');
  if (!state.notes.length) list.append(node('p', 'Select a passage and choose Note to write in the margin.'));
  for (const m of [...subset].sort((x, y) => x.a.i - y.a.i || x.a.byte - y.a.byte)) {
    const line = listRow(m.body || 'Unfinished note', chapters[m.a.i].title, () => editNote(m));
    list.append(
      node('blockquote', m.text),
      line,
      button('Show passage', () => visit(m.a, m.b))
    );
  }
  list.querySelector('button').focus();
}
function editNote(existing) {
  if (readOnly) return;
  const s = selection();
  if (!existing && (!s || s.text.length > 32000)) {
    receive('warning', 'Select a shorter passage.');
    return;
  }
  const m = existing || { id: newID(), a: s.a, b: s.b, text: s.text, body: '' };
  writing = m;
  if (!existing) state.notes.push(m);
  getSelection().removeAllRanges();
  showNotes('Margin note');
  paintNotes();
  const field = node('textarea');
  field.value = m.body;
  field.placeholder = 'Write a thought…';
  field.setAttribute('aria-label', 'Margin note');
  field.oninput = () => {
    m.body = field.value;
    saveDraft();
  };
  const del = button('Delete', () => {
    state.notes = state.notes.filter((n) => n !== m);
    persist();
    paintNotes();
    notebook();
    $('warning').hidden = false;
    $('warning').replaceChildren(
      node('span', 'Note deleted '),
      button('Undo', () => {
        state.notes.push(m);
        paintNotes();
        persist();
        notebook();
      })
    );
  });
  $('notes').append(
    node('blockquote', m.text),
    field,
    button('Notebook', () => notebook()),
    button('Show passage', () => visit(m.a, m.b)),
    del
  );
  field.focus();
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
    receive('warning', 'Select a shorter passage.');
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
    receive('warning', 'The saved source is unavailable. The quotation is unchanged.');
    return;
  }
  visit(m.a, m.b);
}
document.addEventListener(
  'keydown',
  (e) => {
    if (!doc || e.isComposing || e.target.closest('textarea,input')) return;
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
    if (e.key === 'F6') {
      e.preventDefault();
      send('switch');
    }
    if (e.metaKey && e.key === 'Enter' && selection()) {
      e.preventDefault();
      quote(false);
    }
  },
  true
);
window.addEventListener('focus', () => {
  if (doc && !selection() && !pendingCitation) send('target');
});
