// Contents is a page of the book. Each chapter has a bar for its length and how much of it
// was read, and beside it what was left there. See docs/epub/navigation.md.
const onContents = () => !nav.hidden && navMode === 'Contents',
  // A place in the whole book. Each file counts for one more than its text, or pictures in
  // files of their own would all share one place.
  spotIn = (i, offset) => chapters[i].start + i + offset,
  spotOf = (p) => spotIn(p.i, offsetOf(p)),
  bookEnd = () => doc.total + chapters.length;
let parts = [];
// Each entry of the outline with the text it stands for, up to the next one. Some books
// list a place twice, or out of order.
let spans = null;
function outlineSpans() {
  if (spans) return spans;
  const from = outline.map((item) => spotOf(item.p)),
    order = [...new Set(from)].sort((a, b) => a - b);
  return (spans = outline.map((item, k) => ({ item, from: from[k], to: order[firstTrue(order.length, (j) => order[j] > from[k])] ?? bookEnd() })));
}
// The entry a place belongs to. What comes before the first one goes with it.
function partAt(x) {
  let found = null;
  for (const part of parts) if (part.from <= x && (!found || part.from >= found.from)) found = part;
  return found || parts.reduce((a, b) => (b.from < a.from ? b : a));
}
function drawContents() {
  const head = node('h2', 'Contents');
  head.append(node('small', 'Pages'));
  nav.append(head);
  parts = outlineSpans().map(({ item, from, to }) => {
    // The start of the chapter being read is only a look. The place in it stays saved.
    const row = listRow(item.title, '', () => visit(item.p, null, { stay: !row.matches('[aria-current]') })),
      part = { item, from, to, row, reach: node('span', '', 'reach'), count: node('small'), left: node('div', '', 'leavings'), all: false },
      el = node('section', '', 'stretch');
    row.style.setProperty('--level', item.level);
    row.append(part.reach, part.count);
    el.append(row, part.left);
    nav.append(el);
    return part;
  });
  freshContents();
  const now = nav.querySelector('.row[aria-current]') || nav.querySelector('.row');
  if (!now) return;
  // The top of the page shows when this chapter is on it.
  if (now.getBoundingClientRect().bottom > nav.getBoundingClientRect().bottom - 60) now.scrollIntoView({ block: 'center' });
  now.focus({ preventScroll: true });
}
// The page a place is on, from its first word, or from the picture when its file has none.
function pageOf(p) {
  if (!prefs.pages || sketch) return null;
  const c = chapters[p.i],
    from = offsetOf(p),
    k = c.text.slice(from).search(/\S/);
  let shown = [...c.el.querySelectorAll('img, svg')].find((x) => x.getClientRects().length);
  if (k >= 0) {
    const [t, offset] = at(point(p.i, from + k));
    shown = new Range();
    shown.setStart(t, offset);
    shown.setEnd(t, offset + 1);
  }
  const box = shown?.getClientRects()[0];
  return box ? page + Math.floor((box.left - view.getBoundingClientRect().left) / stride) : null;
}
// Pages, progress and what was left can all change while it is open.
function freshContents() {
  if (!onContents() || !parts.length) return;
  const held = document.activeElement,
    its = parts.find((x) => x.left.contains(held)),
    k = its && [...its.left.children].indexOf(held),
    here = spotOf(active),
    end = bookEnd(),
    now = partAt(here),
    longest = Math.max(...parts.map((x) => x.to - x.from)),
    starts = new Map(parts.map((x) => [x.from, pageOf(x.item.p)])),
    read = (state.coverage || []).map(([i, a, b]) => [spotIn(i, a), spotIn(i, b)]);
  for (const part of parts) {
    const { from, to, row, reach, count, item } = part,
      size = to - from,
      first = starts.get(from),
      last = to < end ? starts.get(to) : prefs.pages && !sketch ? lastPage + 1 : null,
      pages = first == null || last == null ? 0 : last - first,
      ahead = last == null ? 0 : last - 1 - page,
      seen = [],
      // What comes before the first entry has no place in its bar.
      inside = part === now && here >= from;
    let sum = 0;
    for (const [a, b] of read) {
      const lo = Math.max(a, from),
        hi = Math.min(b, to);
      if (lo >= hi) continue;
      sum += hi - lo;
      // A word or two between two pages read is no gap.
      if (seen.length && lo - seen.at(-1)[1] < size * 0.01) seen.at(-1)[1] = hi;
      else seen.push([lo, hi]);
    }
    const spot = (x, cls) => {
      const i = node('i', '', cls);
      i.style.left = ((x - from) / size) * 100 + '%';
      return i;
    };
    // A heading with hardly any text of its own only holds the ones under it.
    reach.hidden = size < 200;
    reach.style.width = (size / longest) * 100 + '%';
    reach.replaceChildren(
      ...seen.map(([a, b]) => {
        const i = spot(a, b < to - 1 ? 'read short' : 'read');
        i.style.width = ((b - a) / size) * 100 + '%';
        // The tick already ends it.
        if (part === now && Math.abs(b - here) < longest * 0.02) i.classList.remove('short');
        return i;
      }),
      ...(inside ? [spot(here, 'here')] : [])
    );
    count.textContent = inside ? (ahead > 0 ? ahead + ' left' : last == null ? '' : 'last page') : pages > 0 ? pages : '';
    row.classList.toggle('bare', reach.hidden && !count.textContent);
    if (part === now) row.setAttribute('aria-current', true);
    else row.removeAttribute('aria-current');
    row.setAttribute(
      'aria-label',
      [
        item.title,
        inside ? last != null && (ahead > 0 ? counted(ahead, 'page') + ' left of ' + pages : 'last page') : pages > 0 && counted(pages, 'page'),
        sum && Math.max(1, Math.round((sum / size) * 100)) + '% read',
      ]
        .filter(Boolean)
        .join(', ')
    );
  }
  nav.classList.toggle('uncounted', !prefs.pages);
  drawLeavings();
  // The button that had the keyboard was drawn again, or its note is gone.
  if (!its || its.left.contains(document.activeElement)) return;
  const again = [...its.left.children];
  (again.find((b) => b.about === held.about) || again[Math.min(k, again.length - 1)] || its.row).focus({ preventScroll: true });
}
// Notes and questions, in the order of the book. A chapter with many shows the first two.
function drawLeavings() {
  const all = new Map(parts.map((x) => [x, []])),
    asked = state.disabled ? [] : state.threads.filter((t) => t.turns.length && !t.about && !lookedUp(t));
  for (const m of [...state.notes, ...asked]) all.get(partAt(spotOf(m.a))).push(m);
  for (const [part, list] of all) {
    list.sort((a, b) => spotOf(a.a) - spotOf(b.a));
    const some = part.all || list.length < 4 ? list : list.slice(0, 2);
    part.left.replaceChildren(...some.map(leaving));
    if (some.length === list.length) continue;
    const more = button(list.length - 2 + ' more', () => {
      part.all = true;
      freshContents();
      part.left.children[2].focus({ preventScroll: true });
    });
    more.title = '';
    more.about = part;
    more.setAttribute('aria-label', more.textContent + ' in ' + part.item.title);
    more.className = 'more-left';
    part.left.append(more);
  }
}
function leaving(m) {
  const turn = m.turns?.[0],
    words = (turn ? turn.question : m.body.trim() || m.text || '').replace(/\s+/g, ' ').slice(0, 200),
    b = button('', () => {
      // Its sentence takes the color once it is open beside it.
      visit(m.a, readOnly ? m.b : null);
      if (turn) openQuestion(m);
      else editNote(m);
    });
  b.title = '';
  b.about = m;
  b.setAttribute('aria-label', (turn ? 'Question: ' : 'Note: ') + words);
  b.append(icon(turn ? 'ask' : 'notes'), node('span', words, turn ? 'asked-here' : ''));
  return b;
}
// Up and Down go through the chapters, or through what was left. Right and Left cross over.
function stepContents(e) {
  const now = document.activeElement,
    own = parts.find((x) => x.row === now || x.left.contains(now)),
    left = [...nav.querySelectorAll('.leavings button')],
    down = { ArrowDown: 1, ArrowUp: -1 }[e.key],
    inside = own && own.row !== now;
  let to = null;
  // In one column, they are all one list.
  if (own && down && nav.classList.contains('alone')) {
    const all = [...nav.querySelectorAll('.stretch button')];
    to = all[all.indexOf(now) + down] || now;
  } else if (inside && down) to = left[left.indexOf(now) + down] || now;
  else if (inside && e.key === 'ArrowLeft') to = own.row;
  else if (own && !inside && e.key === 'ArrowRight') to = own.left.firstChild;
  else return false;
  e.preventDefault();
  to?.focus({ preventScroll: true });
  to?.scrollIntoView({ block: 'nearest' });
  return true;
}
// The page is only covered, so Tab goes by it. macOS can leave buttons out of Tab, and then
// nothing else would be left to go to. What else takes the keyboard there gives it back.
document.addEventListener('keydown', (e) => {
  if (e.key !== 'Tab' || e.metaKey || e.ctrlKey || !onContents() || e.defaultPrevented) return;
  const stops = stopsIn(document.body).filter((x) => !x.disabled && !$('page').contains(x)),
    now = stops.indexOf(document.activeElement),
    from = now < 0 ? stops.indexOf(stopsIn(nav)[0]) - !e.shiftKey : now;
  e.preventDefault();
  stops.at((from + (e.shiftKey ? -1 : 1)) % stops.length).focus();
});
document.addEventListener(
  'focusin',
  (e) => {
    if (!onContents() || !view.contains(e.target)) return;
    e.stopPropagation();
    (nav.contains(e.relatedTarget) ? e.relatedTarget : nav.querySelector('.row[aria-current]') || stopsIn(nav)[0]).focus({ preventScroll: true });
  },
  true
);
