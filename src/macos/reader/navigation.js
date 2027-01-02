// A look elsewhere keeps the saved reading place until a page is turned there.
let sinceJump = 0,
  originPoint = null,
  // What the latest visit was a step of.
  trailNow = '',
  historyStack = [],
  forwardStack = [],
  outline = [],
  peekStack = [],
  coverageTimer,
  bookmark,
  navMode = '';
// The latest removals, newest last. Command Z puts one back where it was.
const removals = [];
const extras = new Map(),
  nav = $('nav');
Object.assign(paths, {
  contents: 'M3 5h2m4 0h12M3 12h2m4 0h12M3 19h2m4 0h12',
  find: 'M16 16l5 5M18 10.5a7.5 7.5 0 1 1-15 0 7.5 7.5 0 1 1 15 0',
  bookmark: 'M6 3h12v18l-6-4-6 4z',
  close: 'm6 6 12 12M6 18 18 6',
});
function validateState() {
  const valid = (p) => p && Number.isInteger(p.i) && offsetOf(p) !== null;
  const range = (x) =>
    Array.isArray(x) &&
    x.length === 3 &&
    x.every(Number.isSafeInteger) &&
    x[1] >= 0 &&
    x[1] < x[2] &&
    x[2] <= chapters[x[0]]?.text.length;
  const safe =
    (!('whole' in state) || typeof state.whole === 'boolean') &&
    (!('generation' in state) || Number.isSafeInteger(state.generation)) &&
    (!('threads' in state) ||
      (Array.isArray(state.threads) &&
        state.threads.every(
          (t) =>
            t &&
            valid(t.a) &&
            (!t.b || !!interval(t.a, t.b)) &&
            typeof t.draft === 'string' &&
            typeof t.id === 'string' &&
            (!t.removed || (Array.isArray(t.removed) && t.removed.every(range))) &&
            Array.isArray(t.turns) &&
            t.turns.every(
              (u) =>
                u &&
                u.thread === t.id &&
                typeof u.question === 'string' &&
                (u.limit === undefined || Number.isSafeInteger(u.limit)) &&
                [u.asked, u.words, u.map].every((n) => n === undefined || Number.isSafeInteger(n)) &&
                (u.recalled === undefined || (Array.isArray(u.recalled) && u.recalled.every((x) => typeof x?.turn === 'string'))) &&
                (u.web === undefined || (Array.isArray(u.web) && u.web.every((x) => typeof x === 'string'))) &&
                (u.pages === undefined ||
                  (Array.isArray(u.pages) && u.pages.every((x) => typeof x?.title === 'string' && webHost(x.url)))) &&
                Array.isArray(u.excerpts) &&
                u.excerpts.every(
                  (x) =>
                    x &&
                    range(x.range) &&
                    (x.text === undefined ? checksum(extract(x.range)) === x.sum : extract(x.range) === x.text)
                ) &&
                Array.isArray(u.history) &&
                (u.status !== 'verified' ||
                  (typeof u.answer === 'string' &&
                    Array.isArray(u.sources) &&
                    u.sources.every((s) => s && valid(s.a) && valid(s.b))))
            )
        ))) &&
    (!state.anchor || valid(state.anchor)) &&
    ['marks', 'notes', 'citations'].every(
      (k) =>
        state[k] === undefined ||
        (Array.isArray(state[k]) && state[k].every((m) => m && valid(m.a) && (!m.b || valid(m.b))))
    ) &&
    (state.map === undefined ||
      (Array.isArray(state.map?.parts) &&
        typeof state.map.provider === 'string' &&
        Number.isSafeInteger(state.map.date) &&
        state.map.parts.every(
          (x) =>
            Array.isArray(x) &&
            x.length === 3 &&
            [x[0], x[1]].every(Number.isSafeInteger) &&
            x[0] >= 0 &&
            x[0] < x[1] &&
            x[1] <= doc.total &&
            typeof x[2] === 'string'
        ))) &&
    (!state.coverage ||
      (Array.isArray(state.coverage) &&
        state.coverage.every(
          (x) =>
            Array.isArray(x) &&
            x.length === 3 &&
            x.every(Number.isSafeInteger) &&
            x[1] >= 0 &&
            x[1] < x[2] &&
            x[2] <= chapters[x[0]]?.text.length
        )));
  if (!safe) {
    readOnly = true;
    state = {};
    send('lock');
  }
}
let draftTimer;
function saveDraft() {
  clearTimeout(draftTimer);
  draftTimer = setTimeout(persist, 350);
}
function persist() {
  clearTimeout(draftTimer);
  if (!readOnly && !startup) send('save', snapshot());
}
function same(a, b) {
  return a && b && a.i === b.i && a.byte === b.byte && a.path === b.path && a.version === b.version;
}
function interval(a, b) {
  if (!a || !b || a.i > b.i || (a.i === b.i && a.byte >= b.byte)) return null;
  const start = at(a),
    end = at(b);
  if (!start || !end) return null;
  const r = new Range();
  r.setStart(...start);
  r.setEnd(...end);
  return r;
}
function selection() {
  const s = getSelection();
  if (!s.rangeCount || s.isCollapsed) return null;
  const r = s.getRangeAt(0),
    a = toPoint(r.startContainer, r.startOffset),
    b = toPoint(r.endContainer, r.endOffset);
  if (!a || !b || !interval(a, b)) return null;
  return { a, b, text: s.toString() };
}
function selectedRange(sel) {
  const r = sel && interval(sel.a, sel.b);
  if (r) {
    getSelection().removeAllRanges();
    getSelection().addRange(r);
  }
}
// `stay` makes the destination the new reading place at once. Steps along one
// `trail`, such as the matches of one search, share a single way back. `keep` leaves the
// list they come from open.
function visit(p, b, { stay = false, trail = '', keep = false } = {}) {
  if (!p || offsetOf(p) === null) {
    warn('That place isn’t in this book.');
    return;
  }
  clearTimeout(saveTimer);
  cancelCoverage();
  if (dirty) active = capture();
  forwardStack = [];
  if (!trail || trail !== trailNow || sinceJump || !originPoint) leaveHere({ trail });
  originPoint = stay ? null : originPoint || active;
  trailNow = trail;
  sinceJump = 0;
  const step = historyStack.at(-1);
  step.went = travel(p, null, keep) || step.went;
  Object.assign(step, { to: p, b });
  if (!trail.startsWith('find')) trimHits();
  if (stay) armCoverage();
  showPassage(step);
}
// Each step back knows the place that was saved when it was left, which is none when the
// reader was reading there.
function leaveHere(step) {
  // The way back to a saved place stays for as long as a later step was a look from there.
  if (historyStack.length >= 32) {
    const needed = new Set();
    for (const [k, { origin }] of [...historyStack, { origin: originPoint }].entries())
      if (origin) needed.add(historyStack.findLastIndex((x, j) => j < k && x.p === origin));
    historyStack.splice(historyStack.findIndex((_, k) => !needed.has(k)), 1);
  }
  historyStack.push({ ...step, p: active, origin: originPoint, sel: selection(), words: firstWords() });
}
let shownAt = null;
function showPassage({ to, b, trail }) {
  const r = b && interval(to, b);
  shownAt = r && to;
  if (r) drawHighlight(trail.startsWith('find') ? 'found' : 'shown', [r]);
  syncSolid();
}
function clearFound() {
  shownAt = null;
  for (const name of ['found', 'shown']) CSS.highlights?.delete(name);
  syncSolid();
}
// What was asked about a passage shows beside it, unless Ask is off.
const askedPassages = () => (state.disabled ? [] : (state.threads || []).filter((t) => t.b && t.turns.length && !lookedUp(t)));
// One passage at a time is solid: the one just shown, or else the one being asked or written
// about, which goes pale meanwhile.
function syncSolid() {
  if (!CSS.highlights) return;
  const shown = ['found', 'shown'].some((name) => CSS.highlights.has(name)),
    panel = openMargin(),
    about = panel === ask ? (['compose', 'models'].includes(askView) ? thread : null) : panel && writing,
    r = about?.b && interval(about.a, about.b);
  for (const name of ['asking', 'resting']) CSS.highlights.delete(name);
  if (r) drawHighlight(shown ? 'resting' : 'asking', [r]);
  ask.classList.toggle('resting', shown);
  for (const row of ask.querySelectorAll('.sources .row'))
    if (shownAt && row.spot && same(row.spot, shownAt)) row.setAttribute('aria-current', true);
    else row.removeAttribute('aria-current');
  // Older questions keep their passages too.
  paintPassages('asked', askedPassages());
}
// Once a question comes, goes or is answered, the page says so everywhere.
function showAsked() {
  syncSolid();
  renderMargins();
  drawTrack();
}
function travel(p, sel, keep = false, back = false) {
  finishLayout();
  clearTimeout(saveTimer);
  cancelCoverage();
  // Clearing the selection would take the caret out of a field being written in.
  const went = makeWay(keep, back),
    writes = writingIn(document.activeElement);
  if (!writes) getSelection().removeAllRanges();
  // A citation can arrive while a figure is open. Returning to it would turn the page back.
  if ($('zoom').open) unzoom(false);
  clearFound();
  active = p;
  restore(p);
  settle(false);
  if (!writes) selectedRange(sel);
  // A button that was pressed to come here can be gone.
  if (![openMargin(), openGlance()].some((panel) => panel?.contains(document.activeElement))) view.focus({ preventScroll: true });
  return went;
}
// Turning a page means reading here.
function continueVisit() {
  originPoint = null;
  clearFound();
}
function backOne() {
  const prior = historyStack.pop();
  if (!prior) return;
  if (dirty) active = capture();
  forwardStack.push({ ...prior, p: active, origin: originPoint });
  originPoint = prior.origin;
  trailNow = '';
  sinceJump = 0;
  travel(prior.p, prior.sel, true, true);
  if (!originPoint) armCoverage();
  trimHits();
  bringBack(prior.went);
}
// Back again to where Back was pressed, marked as it was if that is still the same place.
function forwardOne() {
  const next = forwardStack.pop();
  if (!next) return;
  clearTimeout(saveTimer);
  if (dirty) active = capture();
  leaveHere(next);
  // Still only a look, from wherever the reader has read to since.
  originPoint = next.origin && (originPoint || active);
  trailNow = next.trail;
  sinceJump = 0;
  const step = historyStack.at(-1);
  step.went = travel(next.p, null, true);
  if (!originPoint) armCoverage();
  trimHits(true);
  if (same(next.p, next.to)) showPassage(step);
}
// A place counts as on the page when its first character is in view.
function onPage(p) {
  if (Math.abs(p.i - active.i) > 1) return false;
  const start = at(p),
    r = new Range();
  if (!start || start[0].nodeType !== 3) return same(p, active);
  r.setStart(...start);
  r.setEnd(start[0], Math.min(start[0].length, start[1] + 1));
  const v = view.getBoundingClientRect(),
    q = r.getClientRects()[0];
  return q ? q.right > v.left && q.left < v.right && q.bottom > v.top && q.top < v.bottom : same(p, active);
}
const pageBookmark = () => state.marks.find((m) => m.kind === 'Bookmark' && (same(m.a, active) || onPage(m.a)));
// How this page begins. Only what is on it: the lines below were not read yet. A heading
// would only say the chapter again.
function firstWords() {
  const plain = (x) => x.replace(/\s+/g, ' ').trim(),
    shown = visibleText(),
    k = shown.findIndex(([i, a, b]) => {
      const some = plain(chapters[i].text.slice(a, b));
      return some && some !== plain(chapterAt(i, a) || chapters[i].title);
    });
  if (k < 0) return '';
  const [i, a] = shown[k];
  let b = shown[k][2];
  // Text out of sight, such as the end of a wide line of code, ends it.
  for (const [j, from, to] of shown.slice(k + 1)) {
    if (j !== i || chapters[i].text.slice(b, from).trim()) break;
    b = to;
  }
  const words = plain(spaced([i, a, Math.min(b, a + 200)]));
  return words.length > 50 ? words.slice(0, 50).replace(/\s\S*$/, '') + '…' : words;
}
function syncNavigation() {
  const prev = historyStack.at(-1),
    back = $('jumpBack');
  // The way back steps aside once the reader has moved on. Command [ still works.
  back.hidden = !prev || sinceJump >= 10 || onPage(prev.p);
  if (!back.hidden) {
    const [title, here] = [prev.p, active].map((p) => chapterAt(p.i, offsetOf(p)) || chapters[p.i].title),
      name = title === here ? 'Back' : 'Back to ' + title;
    back.replaceChildren(node('span', '← ' + name));
    back.title = [name, prev.words, '⌘['].filter(Boolean).join(' · ');
    if (prev.words) back.append(node('em', prev.words));
  }
  const marked = !!pageBookmark();
  bookmark.setAttribute('aria-pressed', marked);
  bookmark.title = (marked ? 'Remove bookmark' : 'Bookmark this page') + ' · ⌘D';
  bookmark.setAttribute('aria-label', marked ? 'Remove bookmark' : 'Bookmark this page');
}
function resolve(link, path, index) {
  const ref = resource(link, path);
  if (!ref) return null;
  const i = chapters[index]?.path === ref.path ? index : chapters.findIndex((c) => c.path === ref.path);
  const el = i >= 0 ? chapters[i].el : extras.get(ref.path);
  if (!el) return null;
  const dest = ref.id
    ? Array.from(el.querySelectorAll('[data-anchor]')).find((n) => n.dataset.anchor === ref.id)
    : el;
  if (!dest) return null;
  return { dest, path: ref.path, p: i < 0 ? null : toPoint(dest, 0) };
}
// Older books mark a note call only by raising a short label.
function isCall(a) {
  return (
    /noteref/.test(a.dataset.type || '') ||
    (/^[[(]?(\d{1,4}|[*†‡§]{1,3}|[a-z])[\])]?$/i.test(a.textContent.trim()) &&
      !!(a.closest('sup') || a.querySelector('sup')))
  );
}
function wireLinks(el, path, index) {
  for (const a of el.querySelectorAll('a[data-ref]')) {
    a.tabIndex = 0;
    a.setAttribute('role', 'link');
    if (isCall(a)) a.classList.add('call');
    a.onclick = (e) => {
      if (e.defaultPrevented) return;
      e.preventDefault();
      const d = resolve(a.dataset.ref, path, index);
      if (!d) {
        warn('This link’s destination isn’t in the book.');
        return;
      }
      if (d.p && !isCall(a)) {
        visit(d.p, null, { stay: !!a.closest('.entry') });
        return;
      }
      if ($('peek').hidden) peekStack = [];
      peekStack.push(d);
      showPeek(a);
    };
    a.onkeydown = (e) => {
      if (e.key === 'Enter' && !e.defaultPrevented) {
        e.preventDefault();
        a.click();
      }
    };
  }
}
let peekCall = null;
// A footnote opens beside its number, below the line when there is room.
function showPeek(call) {
  const d = peekStack.at(-1),
    peek = $('peek');
  if (!d) {
    closeGlance();
    return;
  }
  const copy = (d.dest.closest('p,aside,li') || d.dest).cloneNode(true);
  wireLinks(copy, d.path, d.p?.i);
  $('preview').replaceChildren(copy);
  $('peekBar').replaceChildren(
    ...(peekStack.length > 1
      ? [
          button('Back', () => {
            peekStack.pop();
            showPeek();
          }, 'back'),
        ]
      : []),
    node('h2', 'Footnote'),
    ...(d.p ? [button('Go to footnote', () => visit(d.p))] : []),
    button('Close', closePeek, 'close')
  );
  if (peek.hidden) {
    peekCall = call;
    glance('peek');
    const line = call?.getClientRects()[0];
    if (line) {
      const { offsetWidth: w, offsetHeight: h } = peek,
        below = line.bottom + 8,
        foot = view.getBoundingClientRect().bottom - 8,
        under = below + h <= foot || line.top - 68 < foot - below;
      peek.style.inset = 'auto';
      peek.style.left = Math.max(12, Math.min(innerWidth - w - 12, line.left - 40)) + 'px';
      peek.style.top = Math.max(60, under ? Math.min(below, foot - h) : line.top - h - 8) + 'px';
    } else peek.removeAttribute('style');
  }
  peek.scrollTop = 0;
  $('peekBar').lastChild.focus();
}
function closePeek() {
  const call = peekCall;
  closeGlance();
  if (call?.isConnected && onPage(toPoint(call, 0))) call.focus({ preventScroll: true });
}
function setupNavigation() {
  for (const s of doc.extras) {
    const el = node('div');
    el.innerHTML = s.body;
    extras.set(s.path, el);
  }
  delete doc.extras;
  for (const [i, c] of chapters.entries()) wireLinks(c.el, c.path, i);
  for (const [path, el] of [...extras, ...chapters.map((c) => [c.path, c.el])]) {
    const links = el.querySelectorAll('nav[data-type~="toc"] a,[data-ncx="navpoint"]');
    for (const link of links) {
      const ncx = link.hasAttribute('data-ncx'),
        target = ncx ? link.querySelector('[data-ncx="content"]') : link;
      const p = resolve(target?.dataset.ref, path)?.p;
      if (!p) continue;
      let level = 0;
      for (let parent = link.parentNode; parent && parent !== el; parent = parent.parentNode)
        if (parent.matches('ol,[data-ncx="navpoint"]')) level++;
      outline.push({
        title:
          wordsOf((ncx ? link.querySelector('[data-ncx="navlabel"]') : link) || node('a')) ||
          chapters[p.i].title ||
          'Section ' + (p.i + 1),
        p,
        level: Math.min(5, Math.max(0, level - (ncx ? 0 : 1))),
      });
    }
    if (outline.length) break;
  }
  if (!outline.length)
    for (const [i, c] of chapters.entries()) {
      const headings = c.el.querySelectorAll('h1,h2,h3,h4,h5,h6');
      if (!headings.length) outline.push({ title: 'Section ' + (i + 1), p: point(i, 0), level: 0 });
      for (const h of headings)
        outline.push({ title: wordsOf(h), p: toPoint(h, 0), level: +h.tagName[1] - 1 });
    }
  // Name each section as Contents does. A chapter split across files keeps its name.
  let name = '';
  const listed = new Map();
  for (const item of outline) if (!listed.has(item.p.i)) listed.set(item.p.i, item.title);
  for (const [i, c] of chapters.entries()) c.title = name = listed.get(i) || c.title || name || 'Section ' + (i + 1);
  state.marks ??= [];
  state.coverage ??= [];
  const contents = button('Contents', () => toggleNav('Contents'), 'contents');
  $('lead').append(contents);
  const find = tool('Find in book · ⌘F', () => toggleNav('Find'), 'find');
  $('aa').before(find);
  bookmark = tool('Bookmark this page', () => mark('Bookmark'), 'bookmark');
  bookmark.id = 'bookmark';
  Object.assign(panelTools, { contents, find, type: $('aa') });
  $('section').disabled = false;
  $('section').onclick = contents.onclick;
  $('jumpBack').onclick = backOne;
  tailButton('highlight', 'Highlight', () => mark('Highlight'));
  installSelectionMenu();
  view.addEventListener('click', pickPassage);
  paintMarks();
}
// A click on a saved passage picks it up: a note or a question opens, a highlight is selected
// so its actions are at hand.
function pickPassage(e) {
  if (!getSelection().isCollapsed || e.target.closest('a,img') || e.detail > 1) return;
  const hit = (name) => {
    for (const [item, r] of painted[name]?.ranges || [])
      if (r && Math.abs(item.a.i - active.i) < 2)
        for (const q of r.getClientRects())
          if (e.clientX >= q.left && e.clientX <= q.right && e.clientY >= q.top && e.clientY <= q.bottom) return item;
  };
  const note = hit('annotated');
  if (note) {
    editNote(note);
    return;
  }
  const asked = hit('asked');
  if (asked) {
    openQuestion(asked);
    return;
  }
  const marked = hit('marked');
  if (marked) selectedRange(marked);
}
function drawHighlight(name, ranges) {
  if (!CSS.highlights) return;
  const h = new Highlight();
  for (const r of ranges) if (r) h.add(r);
  // Solid over pale, where passages overlap.
  h.priority = { asking: 1, shown: 2, found: 2, sought: 2 }[name] || 0;
  CSS.highlights.set(name, h);
}
// Saved passages keep their ranges. Only what was added or removed is resolved.
const painted = {};
// While scrolling, WebKit skips sections off screen. It then searches past them
// for each highlight inside one whenever any text on the page changes.
function keepPainted() {
  const kept = new Set();
  for (const { ranges } of Object.values(painted))
    for (const r of ranges.values())
      if (r) for (const n of [r.startContainer, r.endContainer]) kept.add(n.parentElement?.closest('.chunk'));
  for (const el of book.querySelectorAll('.chunk.kept')) if (!kept.has(el)) el.classList.remove('kept');
  for (const el of kept) el?.classList.add('kept');
}
function paintPassages(name, items) {
  if (!CSS.highlights) return;
  const { highlight, ranges } = (painted[name] ??= { highlight: new Highlight(), ranges: new Map() }),
    wanted = new Set(items);
  let changed = !CSS.highlights.has(name);
  for (const [item, r] of ranges) {
    if (wanted.has(item)) continue;
    if (r) highlight.delete(r);
    ranges.delete(item);
    changed = true;
  }
  for (const item of wanted) {
    if (ranges.has(item)) continue;
    const r = interval(item.a, item.b);
    ranges.set(item, r);
    if (r) highlight.add(r);
    changed = true;
  }
  // Every page turn comes by here. Most leave the same passages painted.
  if (!changed) return;
  keepPainted();
  CSS.highlights.set(name, highlight);
}
function paintMarks() {
  paintPassages(
    'marked',
    state.marks.filter((m) => m.kind === 'Highlight')
  );
}
function findMark(kind, s) {
  return state.marks.find(
    (m) => m.kind === kind && same(m.a, s?.a || active) && ((!m.b && !s) || same(m.b, s?.b))
  );
}
function mark(kind) {
  if (readOnly) return;
  const s = kind === 'Bookmark' ? null : selection(),
    a = s?.a || active;
  const old = kind === 'Bookmark' ? pageBookmark() : findMark(kind, s);
  if (s) getSelection().removeAllRanges();
  if (old) {
    removeMark(old);
    return;
  }
  const offset = offsetOf(a);
  state.marks.push({
    id: newID(),
    kind,
    a,
    b: s?.b,
    label: s?.text.slice(0, 120) || opening(a.i, offset),
  });
  paintMarks();
  syncNavigation();
  persist();
}
// The first words from here, cut between words.
function opening(i, offset) {
  const c = chapters[i],
    end = Math.min(c.text.length, offset + 90),
    words = spaced([i, offset, end]).replace(/\s+/g, ' ').trim();
  return end < c.text.length ? words.replace(/\s\S*$/, '') + '…' : words;
}
function removeMark(mark) {
  state.marks = state.marks.filter((m) => m !== mark);
  const restore = () => {
    state.marks.push(mark);
    marksChanged(mark);
  };
  removals.push(restore);
  if (!nav.hidden && navMode === 'Marks') goneItems.set(mark, restore);
  marksChanged(mark);
}
function marksChanged(mark) {
  paintMarks();
  syncNavigation();
  persist();
  if (!nav.hidden && navMode === 'Marks') openNav('Marks', nav.scrollTop, nav.contains(document.activeElement) && mark);
}
const blockTags = 'p,h1,h2,h3,h4,h5,h6,li,dt,dd,td,th,pre,figcaption,blockquote,div,section,aside,article';
// Where a new block or line starts in a chapter's text, in order.
function breaksOf(c) {
  if (c.breaks) return c.breaks;
  c.breaks = [];
  let block = null;
  const walk = document.createTreeWalker(c.el, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_ELEMENT);
  for (let n, k = 0, line = false; (n = walk.nextNode()); ) {
    if (n.nodeType === 1) {
      line ||= n.nodeName === 'BR';
      continue;
    }
    const start = c.starts[k++],
      own = n.parentElement.closest(blockTags);
    if (!n.data.trim()) continue;
    if (start && (line || own !== block)) c.breaks.push(start);
    block = own;
    line = false;
  }
  return c.breaks;
}
// Book text for reading outside the page, where blocks no longer divide it.
function spaced([i, a, b]) {
  const c = chapters[i],
    breaks = breaksOf(c);
  let out = '',
    from = a;
  for (let k = firstTrue(breaks.length, (j) => breaks[j] > a); k < breaks.length && breaks[k] < b; k++) {
    out += c.text.slice(from, breaks[k]).trimEnd() + '\n';
    from = breaks[k];
  }
  return out + c.text.slice(from, b);
}
function listRow(label, detail, fn) {
  const b = button('', fn);
  b.removeAttribute('title');
  b.removeAttribute('aria-label');
  b.className = 'row';
  b.append(node('span', label, 'words'));
  if (detail) b.append(node('small', detail));
  return b;
}
// A row whose own action, usually Delete, waits at its end.
function listItem(row, label, action) {
  const item = node('div', '', 'item');
  item.append(row, button(label, action, 'close'));
  return item;
}
// Contents stands for Marks too, which has no button of its own.
function toggleNav(mode) {
  if (!nav.hidden && (navMode === mode || (mode === 'Contents' && navMode === 'Marks'))) closeGlance();
  else openNav(mode);
}
// The mark last gone to, for the way back to its row.
let markSeen = null;
// Marks open at this chapter, or where the list was before one was removed.
function openNav(mode, top = null, held = null) {
  const bar = node('div', '', 'bar'),
    tabs = node('div', '', 'choices');
  if (mode !== navMode) goneItems.clear();
  navMode = mode;
  nav.classList.remove('slim');
  nav.classList.toggle('spread', mode === 'Contents');
  parts = [];
  nav.replaceChildren(bar);
  for (const name of ['Contents', 'Find', 'Marks']) {
    const b = button(name, () => openNav(name));
    b.setAttribute('aria-pressed', name === mode);
    tabs.append(b);
  }
  bar.append(tabs, button('Close', () => closeGlance(), 'close'));
  if (nav.hidden) glance('nav');
  else {
    dock();
    syncTools();
  }
  if (mode === 'Find') {
    showFind();
    return;
  }
  if (mode === 'Contents') {
    drawContents();
    return;
  }
  const marks = inOrder([...state.marks, ...goneItems.keys()]),
    rows = new Map();
  if (!marks.length) nav.append(node('p', 'No highlights or bookmarks yet.', 'empty'));
  let chapter = '';
  for (const m of marks) {
    const { title } = chapters[m.a.i];
    if (title !== chapter) nav.append(node('h3', (chapter = title)));
    if (goneItems.has(m)) {
      const row = goneRow(m, m.kind + ' removed');
      nav.append(row);
      rows.set(m, row.lastChild);
      continue;
    }
    const row = listRow(m.label, '', () => {
      markSeen = m;
      visit(m.a, m.b, { trail: 'marks', keep: true });
    });
    if (m.kind === 'Highlight') row.firstChild.classList.add('quoted');
    else row.append(node('small', 'Bookmark'));
    nav.append(listItem(row, 'Remove ' + m.kind.toLowerCase(), () => removeMark(m)));
    rows.set(m, row);
  }
  const first = rows.has(held) ? held : nearest(marks),
    row = rows.get(first) || nav.querySelector('button');
  if (top === null && rows.get(first)) row.scrollIntoView({ block: 'center' });
  else nav.scrollTop = top || 0;
  if (top === null || held) row.focus({ preventScroll: true });
}
const inOrder = (items) => items.sort((x, y) => x.a.i - y.a.i || x.a.byte - y.a.byte);
// Where a list in book order opens: at this chapter, or else the one before it.
function nearest(items) {
  const title = chapterAt(active.i, offsetOf(active));
  return (
    items.find((m) => chapterAt(m.a.i, offsetOf(m.a)) === title) ||
    items.findLast((m) => m.a.i < active.i || (m.a.i === active.i && m.a.byte <= active.byte)) ||
    items[0]
  );
}
nav.addEventListener('keydown', (e) => (onContents() && stepContents(e)) || stepRows(nav, e));
let query = '',
  hits = [],
  hit = -1,
  showLater = false,
  hitLimit = Infinity,
  drawHits = () => {},
  countHits = () => {};
// A look at the last chapter isn't reading up to it. Past a gap, a few pages must be read
// before they count.
const enough = 6000;
function furthest() {
  let end = 0,
    last = 0,
    read = enough;
  for (const [i, a, b] of state.coverage || []) {
    if (chapters[i].start + a - last > enough) read = 0;
    read += b - a;
    last = chapters[i].start + b;
    if (read >= enough) end = last;
  }
  return end;
}
// The furthest text reached by reading. Search holds back what comes after it.
function reached() {
  const end = furthest();
  if (!originPoint) return Math.max(end, hereEnd());
  // The place to go back to may itself be a jump ahead.
  const from = chapters[originPoint.i].start + offsetOf(originPoint);
  return from - end > enough ? end : Math.max(end, from);
}
// Reading again hides what comes after this page, until it is read once more.
function startReread() {
  if (dirty) active = capture();
  const before = state.coverage,
    origin = originPoint,
    depth = historyStack.length;
  // Reading goes on from here, even if this page was only being visited.
  if (originPoint) {
    continueVisit();
    active = capture();
    settle(false);
  }
  const end = hereEnd(),
    from = active;
  state.coverage = before
    .map(([i, a, b]) => [i, a, Math.min(b, end - chapters[i].start)])
    .filter(([, a, b]) => a < b);
  // Matches found before could name what is hidden now.
  showLater = false;
  findHits();
  removals.push(() => {
    state.coverage = mergeRanges(before.concat(state.coverage));
    // Unless reading has gone on, the page is only being visited again.
    if (origin && !originPoint && same(active, from) && historyStack.length === depth) {
      originPoint = origin;
      settle(false);
    }
    findHits();
    if (!nav.hidden) drawHits();
    persist();
    if ($('spoilers').matches(':popover-open')) drawSpoilers();
  });
  persist();
}
function findHits() {
  hits = [];
  hit = -1;
  let later = 0;
  if (!query.trim()) return later;
  const pattern = new RegExp(query.trim().replace(/[.*+?^$\x7b\x7d()|[\]\\]/g, '\\$&').replace(/\s+/g, '\\s+'), 'giu'),
    limit = (hitLimit = showLater ? Infinity : reached());
  for (const [i, c] of chapters.entries())
    for (const m of c.text.matchAll(pattern)) {
      if (c.start + m.index + m[0].length > limit) later++;
      else hits.push({ i, a: m.index, b: m.index + m[0].length });
      if (hits.length >= 500 || later >= 500) return later;
    }
  return later;
}
function hitRow(h, k) {
  const c = chapters[h.i],
    lo = Math.max(0, h.a - 70),
    hi = Math.max(h.b, Math.min(c.text.length, h.b + 90, hitLimit - c.start)),
    before = spaced([h.i, lo, h.a]).replace(/\s+/g, ' '),
    after = spaced([h.i, h.b, hi]).replace(/\s+/g, ' '),
    row = listRow('', '', () => goHit(k));
  // The word stands in one column, with its sentence on both sides. What doesn't fit fades.
  row.classList.add('hit');
  row.dir = getComputedStyle(at(point(h.i, h.a))[0].parentElement).direction;
  row.replaceChildren(node('span', before), node('b', c.text.slice(h.a, h.b).replace(/\s+/g, ' ')), node('span', after));
  return row;
}
function goHit(k) {
  hit = k;
  const h = hits[k];
  visit(point(h.i, h.a), point(h.i, h.b), { trail: 'find ' + query.trim(), keep: true });
  for (const [j, row] of hits.entries()) {
    if (j === k) row.row?.setAttribute('aria-current', true);
    else row.row?.removeAttribute('aria-current');
  }
  if (nav.hidden) return;
  countHits();
  h.row?.scrollIntoView({ block: 'nearest' });
}
function showFind() {
  const input = node('input'),
    status = node('h3'),
    results = node('div'),
    seek = node('div', '', 'seek');
  input.type = 'search';
  input.placeholder = 'Find in book';
  input.setAttribute('aria-label', input.placeholder);
  input.value = query;
  status.role = 'status';
  seek.append(input, status);
  nav.append(seek, results);
  input.focus();
  input.select();
  // In a narrow window the list leaves after the first step, and these move on.
  const steps = node('div', '', 'steps');
  steps.append(
    button('Previous match', () => nextHit(-1), 'prev'),
    button('Next match', () => nextHit(1), 'next'),
    button('Close', () => closeGlance(), 'close')
  );
  nav.append(steps);
  const many = (n) => (n >= 500 ? '500+' : n);
  let later = 0;
  countHits = () => {
    status.hidden = !query.trim();
    status.textContent = !hits.length
      ? later
        ? 'No matches so far'
        : 'No matches'
      : hit >= 0
        ? hit + 1 + ' of ' + many(hits.length)
        : many(hits.length) + (hits.length === 1 ? ' match' : ' matches');
  };
  drawHits = () => {
    later = findHits();
    results.replaceChildren();
    countHits();
    let chapter = '';
    for (const [k, h] of hits.entries()) {
      // Several chapters can share a file, and a title ahead could give something away.
      const title = chapterAt(h.i, h.a, hitLimit) || 'Part ' + (h.i + 1);
      if (title !== chapter) results.append(node('h3', (chapter = title)));
      h.row = hitRow(h, k);
      results.append(h.row);
    }
    if (later) {
      const more = listRow('Show ' + many(later) + ' later in the book', '', () => {
        showLater = true;
        drawHits();
      });
      more.style.color = 'var(--accent)';
      results.append(more);
    }
  };
  // The list comes back to type in, or to choose from.
  const widen = () => {
    if (!nav.classList.contains('slim')) return;
    nav.classList.remove('slim');
    dock();
    hits[hit]?.row.scrollIntoView({ block: 'nearest' });
  };
  input.oninput = () => {
    widen();
    query = input.value;
    drawHits();
    nav.scrollTop = 0;
  };
  input.onclick = widen;
  drawHits();
  input.onkeydown = (e) => {
    if (e.key === 'ArrowDown') widen();
    if (e.key === 'Enter' && !e.isComposing) {
      e.preventDefault();
      nextHit(e.shiftKey ? -1 : 1);
    }
  };
}
// Matches found during a look ahead are out of reach once the reader is back.
// Going forward to where they were found brings them back.
function trimHits(both = false) {
  const less = hitLimit - reached();
  if (showLater || (both ? Math.abs(less) : less) <= enough) return;
  if (nav.hidden || navMode !== 'Find') findHits();
  else {
    const held = focusIn(nav),
      was = hits.find((h) => h.row.contains(document.activeElement));
    drawHits();
    // The words around a match can grow or shrink with what the search may show.
    const row = was && hits.find((h) => h.i === was.i && h.a === was.a)?.row;
    if (held && !nav.contains(document.activeElement)) (row || alike(nav, held.name)[held.k] || nav.querySelector('input')).focus({ preventScroll: true });
  }
}
// The first step goes to the nearest match from here, not the top of the book.
function nextHit(dir) {
  trimHits();
  if (!hits.length) return;
  if (hit >= 0) {
    goHit((hit + dir + hits.length) % hits.length);
    return;
  }
  const here = offsetOf(active),
    next = hits.findIndex((h) => h.i > active.i || (h.i === active.i && h.a >= here));
  goHit(dir > 0 ? Math.max(0, next) : (next < 0 ? hits.length : next || hits.length) - 1);
}
document.addEventListener(
  'keydown',
  (e) => {
    if (!doc || e.isComposing || $('zoom').open) return;
    if (e.metaKey && e.key === '[') {
      e.preventDefault();
      backOne();
    }
    if (e.metaKey && e.key === ']') {
      e.preventDefault();
      forwardOne();
    }
    if (e.metaKey && e.key === 'f') {
      e.preventDefault();
      openNav('Find');
    }
    if (e.metaKey && e.key === 'd') {
      e.preventDefault();
      // On a full page there is no page of the book to mark.
      if (!onFullPage()) mark('Bookmark');
    }
    if (e.metaKey && e.key.toLowerCase() === 'g') {
      e.preventDefault();
      nextHit(e.shiftKey ? -1 : 1);
    }
    if (e.metaKey && ['=', '+', '-', '0'].includes(e.key)) {
      e.preventDefault();
      resize({ '-': -1, 0: 0 }[e.key] ?? 1);
    }
    if (e.metaKey && !e.shiftKey && e.key === 'z' && !e.target.closest('textarea,input:not([type=checkbox])') && undoRemoval())
      e.preventDefault();
  },
  true
);
// The first text run on this page, or in the first chunk on screen.
function firstRun() {
  const v = view.getBoundingClientRect(),
    r = new Range();
  return firstTrue(runs.length, (j) => {
    if (!prefs.pages)
      return runs[j].t.parentElement.closest('.chunk').getBoundingClientRect().bottom >= v.top;
    r.selectNodeContents(runs[j].t);
    const rects = r.getClientRects(),
      last = rects[rects.length - 1];
    return last && last.right >= v.left;
  });
}
// From the first to the last text on this page, in book offsets.
function shownSpan() {
  const v = view.getBoundingClientRect(),
    r = new Range(),
    k = firstRun();
  if (k === runs.length) return null;
  const n = firstTrue(runs.length - k, (j) => {
    const t = runs[k + j].t;
    if (!prefs.pages) return t.parentElement.closest('.chunk').getBoundingClientRect().top >= v.bottom;
    r.selectNodeContents(t);
    const first = r.getClientRects()[0];
    return first && first.left >= v.right;
  });
  const from = runs[k],
    to = runs[k + Math.max(0, n - 1)];
  return [chapters[from.i].start + from.start, chapters[to.i].start + to.start + to.t.length];
}
// Store disjoint ranges of fully visible text. Visits, reflow and unfocused
// windows cannot earn coverage. Offsets here index the edition's JS text.
function visibleText() {
  const v = view.getBoundingClientRect(),
    r = new Range(),
    ranges = [];
  for (let k = firstRun(); k < runs.length; k++) {
    const { i, t, start } = runs[k];
    if (!prefs.pages && t.parentElement.closest('.chunk').getBoundingClientRect().top >= v.bottom) break;
    r.selectNodeContents(t);
    const b = r.getBoundingClientRect();
    if (prefs.pages ? b.left >= v.right : b.top >= v.bottom) break;
    const region = t.parentElement.closest('pre,table');
    if (
      !b.height ||
      (region && (region.scrollWidth > region.clientWidth || region.scrollHeight > region.clientHeight))
    )
      continue;
    const side = (j) => {
      r.setStart(t, j);
      r.setEnd(t, j + 1);
      const box = r.getBoundingClientRect();
      if ((box.right < v.left && prefs.pages) || (box.top < v.top && box.left < v.right)) return -1;
      if (box.left >= v.right || box.bottom > v.bottom) return 1;
      return 0;
    };
    let a = firstTrue(t.length, (j) => side(j) >= 0),
      end = firstTrue(t.length, (j) => side(j) > 0);
    if (/[\uDC00-\uDFFF]/.test(t.data.charAt(a))) a++;
    if (/[\uDC00-\uDFFF]/.test(t.data.charAt(end))) end--;
    if (a >= end) continue;
    r.setStart(t, a);
    r.setEnd(t, end);
    if (
      Array.from(r.getClientRects()).some(
        (q) => q.left < v.left || q.top < v.top || q.right > v.right || q.bottom > v.bottom
      )
    )
      continue;
    ranges.push([i, start + a, start + end]);
  }
  return ranges;
}
function mergeRanges(list) {
  const out = [];
  for (const x of list.slice().sort((a, b) => a[0] - b[0] || a[1] - b[1])) {
    const prev = out.at(-1);
    if (prev && prev[0] === x[0] && (prev[2] >= x[1] || !chapters[x[0]].text.slice(prev[2], x[1]).trim()))
      prev[2] = Math.max(prev[2], x[2]);
    else out.push([...x]);
  }
  return out;
}
function cancelCoverage() {
  clearTimeout(coverageTimer);
}
function armCoverage() {
  cancelCoverage();
  if (originPoint || readOnly || startup || covered()) return;
  coverageTimer = setTimeout(() => {
    if (
      !document.hasFocus() ||
      document.hidden ||
      originPoint ||
      startup ||
      dirty ||
      readOnly ||
      $('zoom').open ||
      covered()
    )
      return;
    state.coverage = mergeRanges(state.coverage.concat(visibleText()));
    state.seen = true;
    persist();
  }, 2000);
}
window.addEventListener('blur', cancelCoverage);
function newID() {
  return Array.from(crypto.getRandomValues(new Uint8Array(16)), (n) => n.toString(16).padStart(2, '0')).join(
    ''
  );
}
