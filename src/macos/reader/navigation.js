// A visit changes the visible anchor, never the saved reading anchor.
let visitedAt = 0,
  originDepth = 0,
  originPoint = null,
  historyStack = [],
  outline = [],
  peekStack = [],
  coverageTimer,
  bookmark,
  removed;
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
                Array.isArray(u.excerpts) &&
                u.excerpts.every((x) => x && range(x.range) && extract(x.range) === x.text) &&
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
// Read the final glyph rectangles only after WebKit commits the selection.
function installSelectionMenu() {
  const menu = $('selection');
  let dragging = false,
    frame = 0;
  function position() {
    frame = 0;
    menu.hidden = true;
    const s = getSelection();
    if (
      dragging ||
      document.querySelector('.panel:not([hidden])') ||
      !s.rangeCount ||
      s.isCollapsed ||
      !book.contains(s.anchorNode) ||
      !book.contains(s.focusNode)
    )
      return;
    const range = s.getRangeAt(0);
    const v = view.getBoundingClientRect();
    const visible = Array.from(range.getClientRects()).filter(
      (r) =>
        r.width > 0 &&
        r.height > 0 &&
        r.right > v.left &&
        r.left < v.right &&
        r.bottom > v.top &&
        r.top < v.bottom
    );
    if (!visible.length) return;
    const first = visible[0],
      last = visible.at(-1);
    const backwards = s.focusNode === range.startContainer && s.focusOffset === range.startOffset;
    const end = backwards ? first : last;
    menu.hidden = false;
    const gap = 8,
      w = menu.offsetWidth,
      h = menu.offsetHeight;
    const above = first.top - gap - h,
      below = last.bottom + gap;
    const fitsAbove = above >= v.top + gap,
      fitsBelow = below + h <= v.bottom - gap;
    const top =
      backwards && fitsAbove
        ? above
        : fitsBelow
          ? below
          : fitsAbove
            ? above
            : backwards
              ? end.top - gap - h
              : end.bottom + gap;
    const center = (Math.max(v.left, end.left) + Math.min(v.right, end.right)) / 2;
    menu.style.left = Math.round(Math.max(gap, Math.min(innerWidth - w - gap, center - w / 2))) + 'px';
    menu.style.top = Math.round(Math.max(gap, Math.min(innerHeight - h - gap, top))) + 'px';
  }
  function schedule() {
    if (!dragging && !frame) frame = requestAnimationFrame(position);
  }
  document.addEventListener(
    'pointerdown',
    (e) => {
      if (e.button !== 0 || menu.contains(e.target)) return;
      dragging = true;
      menu.hidden = true;
    },
    true
  );
  window.addEventListener(
    'pointerup',
    () => {
      if (!dragging) return;
      dragging = false;
      cancelAnimationFrame(frame);
      position();
    },
    true
  );
  function cancel() {
    dragging = false;
    cancelAnimationFrame(frame);
    frame = 0;
    menu.hidden = true;
  }
  window.addEventListener('pointercancel', cancel);
  window.addEventListener('blur', cancel);
  document.addEventListener('selectionchange', schedule);
  view.addEventListener('scroll', schedule, true);
  window.addEventListener('resize', schedule);
  new ResizeObserver(() => {
    if (!menu.hidden) schedule();
  }).observe(menu);
  menu.onmousedown = (e) => e.preventDefault();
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
function closePanels() {
  for (const n of document.querySelectorAll('.panel')) n.hidden = true;
  $('aa').setAttribute('aria-pressed', false);
  view.focus({ preventScroll: true });
}
function visit(p, b) {
  if (!p || offsetOf(p) === null) {
    receive('warning', 'This location is unavailable.');
    return;
  }
  clearTimeout(saveTimer);
  cancelCoverage();
  if (dirty) active = capture();
  if (!originPoint) {
    originPoint = active;
    originDepth = historyStack.length;
  }
  visitedAt = performance.now();
  if (historyStack.length >= 32) {
    historyStack.splice(originDepth === 0 ? 1 : 0, 1);
    originDepth = Math.max(0, originDepth - 1);
  }
  historyStack.push({ p: active, sel: selection(), question: !ask.hidden ? thread : null });
  travel(p);
  const r = b && interval(p, b);
  if (r && CSS.highlights) CSS.highlights.set('found', new Highlight(r));
}
function travel(p, sel) {
  clearTimeout(saveTimer);
  cancelCoverage();
  getSelection().removeAllRanges();
  closePanels();
  CSS.highlights?.delete('found');
  active = p;
  restore(p);
  settle(false);
  selectedRange(sel);
}
function continueVisit() {
  if (originPoint && performance.now() - visitedAt >= 2000) originPoint = null;
}
function backOne() {
  const prior = historyStack.pop();
  if (!prior) return;
  if (historyStack.length <= originDepth) originPoint = null;
  travel(prior.p, prior.sel);
  if (prior.question && state.threads.includes(prior.question) && !state.disabled) {
    thread = prior.question;
    compose();
  }
}
function returnHome() {
  const dest = originPoint,
    sel = historyStack[originDepth]?.sel,
    question = historyStack[originDepth]?.question;
  originPoint = null;
  historyStack = [];
  if (dest) travel(dest, sel);
  else closePanels();
  if (question && state.threads.includes(question) && !state.disabled) {
    thread = question;
    compose();
  }
}
function syncNavigation() {
  const prev = historyStack.at(-1);
  $('visit').hidden = !prev;
  if (prev) $('undoJump').textContent = '← ' + chapters[prev.p.i].title.slice(0, 22);
  $('return').hidden = !originPoint || historyStack.length < 2;
  $('adopt').hidden = !originPoint;
  bookmark.setAttribute(
    'aria-pressed',
    state.marks.some((m) => m.kind === 'Bookmark' && same(m.a, active))
  );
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
function wireLinks(el, path, index) {
  for (const a of el.querySelectorAll('a[data-ref]')) {
    a.tabIndex = 0;
    a.setAttribute('role', 'link');
    a.onclick = (e) => {
      e.preventDefault();
      const d = resolve(a.dataset.ref, path, index);
      if (!d) {
        receive('warning', 'This destination is unavailable offline.');
        return;
      }
      if (d.p && !/noteref/.test(a.dataset.type || '')) {
        visit(d.p);
        return;
      }
      if ($('peek').hidden) peekStack = [];
      peekStack.push(d);
      showPeek();
    };
    a.onkeydown = (e) => {
      if (e.key === 'Enter') {
        e.preventDefault();
        a.click();
      }
    };
  }
}
function showPeek() {
  const d = peekStack.at(-1);
  if (!d) {
    closePanels();
    return;
  }
  const copy = (d.dest.closest('p,aside,li') || d.dest).cloneNode(true);
  wireLinks(copy, d.path, d.p?.i);
  $('preview').replaceChildren(copy);
  $('peekBack').hidden = peekStack.length < 2;
  if ($('peek').hidden) togglePanel('peek');
  $('peek').scrollTop = 0;
  $('peekClose').focus();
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
          (ncx ? link.querySelector('[data-ncx="navlabel"]') : link)?.textContent.trim() ||
          chapters[p.i].title,
        p,
        level: Math.min(5, Math.max(0, level - (ncx ? 0 : 1))),
      });
    }
    if (outline.length) break;
  }
  if (!outline.length)
    for (const [i, c] of chapters.entries()) {
      const headings = c.el.querySelectorAll('h1,h2,h3,h4,h5,h6');
      if (!headings.length) outline.push({ title: c.title, p: point(i, 0), level: 0 });
      for (const h of headings)
        outline.push({ title: h.textContent, p: toPoint(h, 0), level: +h.tagName[1] - 1 });
    }
  state.marks ??= [];
  state.coverage ??= [];
  const contents = button('Contents', () => openNav('Contents'), 'contents');
  $('back').after(contents);
  const find = tool('Find in book', () => openNav('Find'), 'find');
  $('aa').before(find);
  bookmark = tool('Bookmark this passage', () => mark('Bookmark'), 'bookmark');
  $('section').disabled = false;
  $('section').onclick = contents.onclick;
  $('undoJump').onclick = backOne;
  $('return').onclick = returnHome;
  $('adopt').onclick = () => {
    originPoint = null;
    settle(false);
    armCoverage();
  };
  $('peekBack').onclick = () => {
    peekStack.pop();
    showPeek();
  };
  $('peekClose').onclick = closePanels;
  $('highlight').onclick = () => mark('Highlight');
  $('saveMark').onclick = bookmark.onclick;
  installSelectionMenu();
  paintMarks();
}
function drawHighlight(name, ranges) {
  if (!CSS.highlights) return;
  const h = new Highlight();
  for (const r of ranges) if (r) h.add(r);
  CSS.highlights.set(name, h);
}
function paintMarks() {
  drawHighlight(
    'marked',
    state.marks.filter((m) => m.kind === 'Highlight').map((m) => interval(m.a, m.b))
  );
}
function mark(kind) {
  if (readOnly) return;
  const s = selection(),
    a = s?.a || active;
  const old = state.marks.find((m) => m.kind === kind && same(m.a, a) && ((!m.b && !s) || same(m.b, s?.b)));
  if (old) removeMark(old);
  else
    state.marks.push({
      id: newID(),
      kind,
      a,
      b: s?.b,
      label: s?.text.slice(0, 120) || chapters[a.i].text.slice(offsetOf(a), offsetOf(a) + 64),
    });
  getSelection().removeAllRanges();
  paintMarks();
  syncNavigation();
  persist();
}
function removeMark(mark) {
  removed = mark;
  state.marks = state.marks.filter((m) => m !== mark);
  paintMarks();
  syncNavigation();
  persist();
  $('warning').hidden = false;
  $('warning').replaceChildren(
    node('span', mark.kind + ' removed '),
    button('Undo', () => {
      if (removed) state.marks.push(removed);
      removed = null;
      paintMarks();
      syncNavigation();
      persist();
      $('warning').hidden = true;
      if (!nav.hidden) openNav('Marks');
    })
  );
}
function listRow(label, detail, fn) {
  const b = button(label, fn);
  b.className = 'row';
  if (detail) b.append(node('small', detail));
  return b;
}
function openNav(mode) {
  nav.replaceChildren();
  const bar = node('div', '', 'bar');
  nav.append(bar);
  for (const name of ['Contents', 'Find', 'Marks']) {
    const b = button(name, () => openNav(name));
    b.setAttribute('aria-pressed', name === mode);
    bar.append(b);
  }
  bar.append(button('Close', closePanels, 'close'));
  if (nav.hidden) togglePanel('nav');
  if (mode === 'Find') {
    showFind();
    return;
  }
  if (mode === 'Contents') {
    let current;
    for (const item of outline) {
      const b = listRow(item.title, '', () => visit(item.p));
      b.style.paddingLeft = 8 + item.level * 14 + 'px';
      nav.append(b);
      if (item.p.i < active.i || (item.p.i === active.i && item.p.byte <= active.byte)) current = b;
    }
    if (current) {
      current.setAttribute('aria-current', true);
      current.scrollIntoView({ block: 'nearest' });
    }
  } else {
    if (!state.marks.length) nav.append(node('p', 'Select text to highlight it, or bookmark your place.'));
    for (const m of [...state.marks].sort((x, y) => x.a.i - y.a.i || x.a.byte - y.a.byte)) {
      nav.append(
        listRow(m.label, m.kind + ' · ' + chapters[m.a.i].title, () => visit(m.a, m.b)),
        button('Remove ' + m.kind.toLowerCase(), () => {
          removeMark(m);
          openNav('Marks');
        })
      );
    }
  }
}
let query = '',
  hits = [],
  hit = -1;
function showFind() {
  const input = node('input'),
    results = node('div');
  input.type = 'search';
  input.placeholder = 'Find in book';
  input.value = query;
  nav.append(input, results);
  input.focus();
  input.select();
  input.oninput = () => {
    query = input.value;
    results.replaceChildren();
    hits = [];
    hit = -1;
    if (!query.trim()) return;
    const pattern = new RegExp(query.replace(/[.*+?^$\x7b\x7d()|[\]\\]/g, '\\$&'), 'giu');
    for (const [i, c] of chapters.entries()) {
      let group;
      for (const m of c.text.matchAll(pattern)) {
        const x = m.index,
          y = x + m[0].length;
        const allowed = state.coverage.find(([j, a, b]) => j === i && x >= a && y <= b);
        if (!group) {
          group = node('h3', 'Section ' + (i + 1));
          results.append(group);
        }
        const snippet = (lo, hi) => '…' + c.text.slice(Math.max(lo, x - 44), Math.min(hi, y + 56)) + '…';
        const b = listRow(allowed ? snippet(allowed[1], allowed[2]) : 'Reveal unread match', '', () => {
          if (b.dataset.hidden === 'true') {
            b.dataset.hidden = 'false';
            b.textContent = snippet(0, c.text.length);
            b.setAttribute('aria-label', b.textContent);
            return;
          }
          hit = hits.indexOf(b);
          visit(point(i, x), point(i, y));
        });
        b.dataset.hidden = String(!allowed);
        hits.push(b);
        results.append(b);
        if (hits.length >= 200) {
          results.append(node('small', 'Showing the first 200 matches. Refine your search.'));
          return;
        }
      }
    }
    if (!hits.length) results.append(node('p', 'No matches.'));
  };
  input.oninput();
  input.onkeydown = (e) => {
    if (e.key === 'Enter' && !e.isComposing) {
      e.preventDefault();
      nextHit(e.shiftKey ? -1 : 1);
    }
  };
}
function nextHit(dir) {
  if (!hits.length) return;
  const shown = hits.filter((b) => b.dataset.hidden === 'false');
  if (!shown.length) {
    hits[0].focus();
    return;
  }
  const index = shown.indexOf(hits[hit]);
  shown[index < 0 ? (dir === 1 ? 0 : shown.length - 1) : (index + dir + shown.length) % shown.length].click();
}
document.addEventListener(
  'keydown',
  (e) => {
    if (!doc || e.isComposing || $('zoom').open) return;
    if (e.metaKey && e.key === '[') {
      e.preventDefault();
      backOne();
    }
    if (e.metaKey && e.key === 'f') {
      e.preventDefault();
      openNav('Find');
    }
    if (e.metaKey && e.key === 'd') {
      e.preventDefault();
      mark('Bookmark');
    }
    if (e.metaKey && e.key.toLowerCase() === 'g') {
      e.preventDefault();
      nextHit(e.shiftKey ? -1 : 1);
    }
  },
  true
);
// Store disjoint ranges of fully visible text. Visits, reflow and unfocused
// windows cannot earn coverage. Offsets here index the edition's JS text.
function visibleText() {
  const v = view.getBoundingClientRect(),
    r = new Range(),
    ranges = [];
  const first = firstTrue(runs.length, (j) => {
    if (!prefs.pages)
      return runs[j].t.parentElement.closest('.chunk').getBoundingClientRect().bottom >= v.top;
    r.selectNodeContents(runs[j].t);
    const rects = r.getClientRects(),
      last = rects[rects.length - 1];
    return last && (prefs.pages ? last.right >= v.left : last.bottom >= v.top);
  });
  for (let k = first; k < runs.length; k++) {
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
  if (originPoint || readOnly || startup || document.querySelector('.panel:not([hidden])')) return;
  coverageTimer = setTimeout(() => {
    if (
      !document.hasFocus() ||
      document.hidden ||
      originPoint ||
      startup ||
      dirty ||
      readOnly ||
      $('zoom').open ||
      document.querySelector('.panel:not([hidden])')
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
