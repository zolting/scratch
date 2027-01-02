// Everything asked about the book, by chapter or by date. Words looked up stay with
// their chapter and never count as discussions.
let indexOrder = 'chapter',
  indexQuery = '',
  indexTop = 0,
  indexSaved = false,
  indexTurn = '',
  drawIndex = () => {};
// Groups the reader opened or closed, until the book closes.
const indexGroups = new Map();
const indexed = (t) => !!(t.turns.length || t.draft.trim());
const justWord = (t) => t.turns.length < 2 && !!lookedUp(t) && !t.draft.trim();
const counted = (n, name) => n + ' ' + name + (n === 1 ? '' : 's');
const lastAsked = (t) => t.turns.at(-1)?.date ?? Infinity;
// An answer's words without its Markdown, on one line.
const plainAnswer = (text) =>
  text
    .replace(/^\s*(`{3,}|~{3,}).*$/gm, '')
    .replace(/^ {0,3}(?:#{1,6} +|> ?)/gm, '')
    .replace(/^(\s*)(?:[-*•]|\d{1,3}[.)]) +/gm, '$1')
    .replace(/\*\*([^*\n]+)\*\*|\*([^*\s][^*\n]*)\*|`([^`\n]+)`/g, '$1$2$3')
    .replace(/\[([^\]\n]+)\]\([^)\s]+\)/g, '$1')
    .replace(/\s+/g, ' ')
    .trim();
// How an answer starts, past any heading.
function gist(turn) {
  if (turn.status === 'sending') return 'Answering…';
  const text = turn.answer || '';
  return shorten(plainAnswer(text.slice(0, 2000).replace(/^ {0,3}#{1,6} .*$/gm, '')) || plainAnswer(text.slice(0, 2000)), 200) || troubles(turn) || '';
}
function dayOf(date) {
  const day = new Date(date),
    now = new Date(),
    days = Math.round((new Date(now).setHours(0, 0, 0, 0) - new Date(day).setHours(0, 0, 0, 0)) / 864e5),
    year = day.getFullYear() === now.getFullYear() ? {} : { year: 'numeric' };
  return ['Today', 'Yesterday'][days] || day.toLocaleDateString(undefined, { month: 'long', day: 'numeric', ...year });
}
// A question with no passage belongs to the page it was asked on. Only one asked from the
// index is about the book itself.
const chapterOf = (t) => (t.about ? 'About the book itself' : chapterAt(t.a.i, offsetOf(t.a)) || 'Part ' + (t.a.i + 1));
// The latest chapter comes first, since that is where the reader usually is.
function indexGroupsOf(list) {
  const groups = [],
    place = (t) => chapters[t.a.i].start + offsetOf(t.a),
    join = (title, t, at) => {
      if (groups.at(-1)?.title !== title) groups.push({ title, at, list: [] });
      groups.at(-1).list.push(t);
    };
  if (indexOrder === 'recent') {
    for (const t of [...list].sort((x, y) => lastAsked(y) - lastAsked(x)))
      join(t.turns.length ? dayOf(lastAsked(t)) : 'Drafts', t, 0);
    return groups;
  }
  for (const t of list.filter((x) => !x.about).sort((x, y) => place(x) - place(y))) join(chapterOf(t), t, place(t));
  const here = chapters[active.i].start + offsetOf(active),
    title = chapterAt(active.i, offsetOf(active));
  (groups.find((g) => g.title === title) || groups.findLast((g) => g.at <= here) || groups[0] || {}).here = true;
  groups.reverse();
  const about = list.filter((x) => x.about);
  if (about.length) groups.unshift({ title: chapterOf(about[0]), list: about });
  return groups;
}
function questionRow(t) {
  const first = t.turns[0],
    last = t.turns.at(-1),
    more = t.turns.length - 1,
    row = listRow(t.word ? wordText(t) : first?.question || t.draft.trim(), '', () => openQuestion(t)),
    notes = [
      indexOrder === 'recent' && chapterOf(t),
      indexOrder === 'chapter' && last && dayOf(last.date),
      t.saved && 'Saved',
      (!last || t.draft.trim()) && 'Draft',
    ].filter(Boolean);
  row.firstChild.classList.add(t.word ? 'term' : 'asked');
  if (last) row.append(node('span', more ? counted(more, 'follow-up') + ' · ' + last.question.replace(/\s+/g, ' ') : gist(last), 'gist'));
  row.append(node('small', notes.join(' · ')));
  const item = listItem(row, 'Delete question', () => {
    const next = item.nextElementSibling || item.previousElementSibling;
    dropQuestion(t);
    drawIndex();
    ([...askBody.querySelectorAll('[data-thread]')].find((x) => x.dataset.thread === next?.dataset.thread)?.firstChild || askBody).focus();
  });
  item.dataset.thread = t.id;
  return item;
}
// Words in the order they come, each one once.
function wordsRow(list) {
  const box = node('div', '', 'terms'),
    seen = new Map();
  for (const t of list) {
    const text = wordText(t);
    seen.set(text.toLowerCase(), { t, text });
  }
  for (const { t, text } of seen.values()) {
    const b = button(text, () => openQuestion(t));
    b.title = gist(t.turns[0]);
    b.dataset.thread = t.id;
    box.append(b);
  }
  return [box, seen.size];
}
function groupBox(group, open) {
  const box = node('details', '', 'group'),
    head = node('summary'),
    talks = group.list.filter((t) => !justWord(t)),
    [terms, words] = wordsRow(group.list.filter(justWord)),
    counts = [talks.length && counted(talks.length, 'discussion'), words && counted(words, 'word')].filter(Boolean),
    key = indexOrder + group.title,
    // What a closed chapter holds, in its latest question.
    latest = talks.reduce((x, y) => (x && lastAsked(x) >= lastAsked(y) ? x : y), null);
  head.append(node('b', group.title), node('small', counts.join(' · ')));
  if (latest) head.append(node('span', latest.word ? wordText(latest) : latest.turns[0]?.question || latest.draft, 'gist'));
  head.onclick = () => indexGroups.set(key, !box.open);
  box.dataset.group = key;
  box.open = indexGroups.get(key) ?? open;
  box.append(head, ...talks.map(questionRow));
  if (words) box.append(terms);
  return box;
}
// What a search reads of each exchange, kept while its answer stays the same.
const searchTexts = new WeakMap();
function searchText(t, turn) {
  const old = searchTexts.get(turn);
  if (old && old.answer === turn.answer) return old;
  const name = lookedUp(t) === turn ? wordText(t) : turn.question.replace(/\s+/g, ' '),
    text = plainAnswer(turn.answer || ''),
    now = { answer: turn.answer, name, text, all: folded(name + ' ' + text) };
  searchTexts.set(turn, now);
  return now;
}
// Where the first of these words is, in a text that may have accents and ligatures.
function findWords(text, words) {
  let out = folded(text),
    places = null;
  if (out.length !== text.length) {
    out = '';
    places = [];
    for (let k = 0; k < text.length; ) {
      const c = String.fromCodePoint(text.codePointAt(k)),
        f = folded(c);
      for (let j = 0; j < f.length; j++) places.push([k, k + c.length]);
      out += f;
      k += c.length;
    }
  }
  for (const w of words) {
    const at = out.indexOf(w),
      end = at + w.length - 1;
    if (at >= 0) return places ? [places[at][0], places[end][1]] : [at, end + 1];
  }
  return null;
}
function foundRow({ t, turn, name, text }, words) {
  const row = listRow(name, '', () => openQuestion(t, turn, words)),
    more = t.turns.length - 1,
    found = findWords(text, words),
    from = found && found[0] > 90 ? whole(text, found[0] - 60) : 0,
    notes = [turn ? dayOf(turn.date) : 'Draft', chapterOf(t), more > 0 && 'in a discussion with ' + counted(more, 'follow-up')].filter(Boolean);
  row.firstChild.classList.add(turn && turn === lookedUp(t) ? 'term' : 'asked');
  if (text) {
    const line = node('span', '', 'gist two');
    // Start on a whole word.
    const before = text.slice(from, found ? found[0] : 0);
    line.append((from ? '…' + before.replace(/^\S*\s/, '') : before) || '');
    if (found) line.append(node('b', text.slice(...found)));
    line.append(text.slice(found ? found[1] : 0, (found ? found[1] : 0) + 240));
    row.append(line);
  }
  row.append(node('small', notes.join(' · ')));
  row.dataset.turn = turn?.id || t.id;
  return row;
}
function searchIndex(typed) {
  const phrase = folded(typed).replace(/\s+/g, ' '),
    each = phrase.split(' '),
    words = [...new Set([phrase, ...each])],
    fits = (all) => each.every((w) => all.includes(w)),
    found = [];
  for (const t of state.threads) {
    if (indexSaved && !t.saved) continue;
    for (const turn of t.turns) {
      const { name, text, all } = searchText(t, turn);
      if (fits(all)) found.push({ t, turn, name, text, date: turn.date });
    }
    if (t.draft.trim() && fits(folded(t.draft))) found.push({ t, name: t.draft.trim(), text: '', date: Infinity });
  }
  return [found.sort((x, y) => y.date - x.date), words];
}
// Returning from a discussion finds the same search, place and row.
function showIndex(back = false) {
  const input = node('input'),
    finder = node('div', '', 'finder'),
    tools = node('div', '', 'tools'),
    orders = node('div', '', 'choices'),
    list = node('div'),
    status = node('h3'),
    from = back && thread;
  if (!back) {
    indexQuery = '';
    indexTop = 0;
  }
  showAsk('index', 'Questions', [pageControl(), button('Close', leaveAsk, 'close')]);
  for (const [order, name] of [
    ['chapter', 'By chapter'],
    ['recent', 'Recent'],
  ]) {
    const b = button(name, () => {
      indexOrder = order;
      drawIndex();
      askBody.scrollTop = 0;
    });
    b.dataset.order = order;
    orders.append(b);
  }
  const saved = button('Saved', () => {
      indexSaved = !indexSaved;
      drawIndex();
    }),
    fresh = button('New question', () => askAbout());
  fresh.className = 'fresh';
  tools.append(orders, saved, fresh);
  input.type = 'search';
  input.placeholder = 'Search questions and answers';
  input.setAttribute('aria-label', input.placeholder);
  input.value = indexQuery;
  input.oninput = () => {
    indexQuery = input.value;
    drawIndex();
    askBody.scrollTop = 0;
  };
  status.role = 'status';
  finder.append(input, tools);
  askBody.replaceChildren(finder, status, list);
  drawIndex = () => {
    const held = list.contains(document.activeElement) && document.activeElement,
      owner = held && held.closest('[data-thread],[data-group]'),
      k = owner && [...owner.querySelectorAll('button')].indexOf(held),
      top = askBody.scrollTop,
      typed = indexQuery.trim();
    if (!state.threads.some((t) => t.saved)) indexSaved = false;
    saved.hidden = !indexSaved && !state.threads.some((t) => t.saved);
    saved.setAttribute('aria-pressed', indexSaved);
    for (const b of orders.children) b.setAttribute('aria-pressed', b.dataset.order === indexOrder);
    orders.hidden = fresh.hidden = !!typed;
    tools.hidden = !!typed && saved.hidden;
    status.hidden = !typed;
    list.replaceChildren();
    if (typed) {
      const [found, words] = searchIndex(typed);
      status.textContent = found.length ? counted(found.length, 'match').replace('matchs', 'matches') : 'No matches';
      for (const x of found.slice(0, 200)) list.append(foundRow(x, words));
      if (found.length > 200) list.append(node('p', 'Only the latest 200 are shown.', 'empty'));
    } else {
      const shown = state.threads.filter((t) => indexed(t) && (!indexSaved || t.saved)),
        groups = indexGroupsOf(shown),
        // A short list needs no folding.
        all = indexOrder === 'recent' || indexSaved || shown.filter((t) => !justWord(t)).length <= 8;
      for (const g of groups) list.append(groupBox(g, all || g.here));
      if (!groups.length) list.append(node('p', 'No questions yet.', 'empty'));
    }
    askBody.scrollTop = top;
    fitAsk();
    if (!owner) return;
    const now = [...list.querySelectorAll('[data-thread],[data-group]')].find(
      (x) => x.dataset.thread === owner.dataset.thread && x.dataset.group === owner.dataset.group
    );
    (now?.matches('button') ? now : now?.querySelector('summary') || now?.querySelectorAll('button')[k] || input).focus();
  };
  drawIndex();
  askBody.scrollTop = indexTop;
  const row = from && [...list.querySelectorAll('[data-thread],[data-turn]')].find((x) => x.dataset.thread === from.id || (x.dataset.turn || '') === indexTurn);
  if (row) {
    const group = row.closest('details');
    if (group) group.open = true;
    (row.matches('button') ? row : row.firstChild).focus({ preventScroll: true });
    row.scrollIntoView({ block: 'nearest' });
  } else if (back) askBody.focus();
  else {
    input.focus({ preventScroll: true });
    const now = indexOrder === 'chapter' && list.querySelectorAll('.group')[indexGroupsOf(state.threads.filter(indexed)).findIndex((g) => g.here)];
    if (now && now.offsetTop > askBody.clientHeight * 0.7) now.scrollIntoView({ block: 'start' });
  }
}
function openQuestion(t, turn = null, words = []) {
  indexTop = askBody.scrollTop;
  indexTurn = turn?.id;
  thread = t;
  if (turn) {
    unfolded.add(turn.id);
    sought = { turn, words };
    following = false;
  }
  compose();
}
function dropQuestion(t) {
  if (busy?.thread === t.id) stopQuestion();
  state.threads = state.threads.filter((x) => x !== t);
  if (thread === t) thread = null;
  if (word === t) closeWord(false);
  removals.push(() => {
    state.threads.push(t);
    persist();
    if (!ask.hidden && askView === 'index') drawIndex();
  });
  persist();
}
// Up and Down move through the list, as they do in Contents.
function installIndex() {
  askBody.addEventListener('keydown', (e) => {
    const step = { ArrowDown: 1, ArrowUp: -1 }[e.key];
    if (!step || askView !== 'index' || e.isComposing) return;
    const stops = [...askBody.querySelectorAll('input,summary,.row,.terms button')].filter((x) => x.getClientRects().length),
      to = stops[stops.indexOf(document.activeElement) + step];
    e.preventDefault();
    to?.focus();
  });
}
