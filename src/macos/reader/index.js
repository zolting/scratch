// Everything asked about the book, by chapter or by date. Words looked up stay with
// their chapter and never count as discussions.
let indexOrder = 'chapter',
  indexQuery = '',
  indexTop = 0,
  indexSaved = false,
  indexTurn = '',
  indexFor = null,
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
    .replace(/^[ \t]*(`{3,}|~{3,}).*$/gm, '')
    .replace(/^ {0,3}(?:#{1,6} +|> ?)/gm, '')
    .replace(/^[-*_ \t|:]+$/gm, (line) => (line.match(/[-*_]/g)?.length > 2 ? '' : line))
    .replace(/^[ \t]*\|(.+)\|[ \t]*$/gm, (_, row) => row.split('|').map((x) => x.trim()).join(', '))
    .replace(/^[ \t]*(?:[-*•]|\d{1,3}[.)]) +/gm, '')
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
// What is said under a question: its answer, or what was asked last.
function sinceAsked(t) {
  const more = t.turns.length - 1,
    last = t.turns.at(-1);
  return more ? counted(more, 'follow-up') + ' · ' + last.question.replace(/\s+/g, ' ') : gist(last);
}
const dayNames = [{}, { year: 'numeric' }].map((year) => new Intl.DateTimeFormat(undefined, { month: 'long', day: 'numeric', ...year }));
function dayOf(date) {
  const day = new Date(date),
    now = new Date(),
    days = Math.round((new Date(now).setHours(0, 0, 0, 0) - new Date(day).setHours(0, 0, 0, 0)) / 864e5);
  return ['Today', 'Yesterday'][days] || dayNames[+(day.getFullYear() !== now.getFullYear())].format(day);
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
  const about = list.filter((x) => x.about).sort((x, y) => lastAsked(y) - lastAsked(x));
  if (about.length) groups.unshift({ title: chapterOf(about[0]), list: about });
  return groups;
}
function goneQuestion(t) {
  const row = goneRow(t, 'Question deleted');
  row.dataset.thread = t.id;
  return row;
}
function questionRow(t) {
  if (goneItems.has(t)) return goneQuestion(t);
  const first = t.turns[0],
    last = t.turns.at(-1),
    row = listRow(t.word ? wordText(t) : first?.question || t.draft.trim(), '', () => openQuestion(t)),
    notes = [
      indexOrder === 'recent' && chapterOf(t),
      indexOrder === 'chapter' && last && dayOf(last.date),
      t.saved && 'Saved',
      (!last || t.draft.trim()) && 'Draft',
    ].filter(Boolean);
  row.firstChild.classList.add(t.word ? 'term' : 'asked');
  if (last) row.append(node('span', sinceAsked(t), 'gist'));
  row.append(node('small', notes.join(' · ')));
  const item = listItem(row, 'Delete question', () => {
    dropQuestion(t);
    drawIndex();
    askBody.querySelector(`[data-thread="${t.id}"] button`)?.focus({ preventScroll: true });
  });
  item.dataset.thread = t.id;
  return item;
}
// Words in the order they come, each one once, as last looked up.
function wordsRow(list) {
  const box = node('div', '', 'terms'),
    seen = new Map();
  for (const t of list) {
    const text = wordText(t);
    const key = text.toLowerCase(),
      old = seen.get(key);
    if (!old || lastAsked(t) > lastAsked(old.t)) seen.set(key, { t, text });
  }
  for (const { t, text } of seen.values()) {
    const b = button(text, () => openQuestion(t));
    b.title = gist(t.turns[0]);
    b.dataset.thread = t.id;
    box.append(b);
  }
  return [box, [...seen.values()].map((x) => x.text)];
}
function groupBox(group, open) {
  const box = node('details', '', 'group'),
    head = node('summary'),
    rows = group.list.filter((t) => goneItems.has(t) || !justWord(t)),
    talks = rows.filter((t) => !goneItems.has(t)),
    [terms, words] = wordsRow(group.list.filter((t) => !rows.includes(t))),
    counts = [talks.length && counted(talks.length, 'discussion'), words.length && counted(words.length, 'word')].filter(Boolean),
    key = indexOrder + group.title,
    // What a closed chapter holds, in its latest question.
    latest = talks.reduce((x, y) => (x && lastAsked(x) >= lastAsked(y) ? x : y), null);
  head.append(node('b', group.title), node('small', counts.join(' · ')));
  if (latest) {
    const last = latest.turns.at(-1);
    head.append(node('span', last && last !== lookedUp(latest) ? last.question : latest.word ? wordText(latest) : latest.draft, 'gist'));
  } else head.append(node('span', words.slice(0, 20).join(', '), 'gist'));
  head.onclick = () => indexGroups.set(key, !box.open);
  box.dataset.group = key;
  // One with something to undo is open, and stays so once it is undone.
  if (talks.length < rows.length) indexGroups.set(key, true);
  box.open = indexGroups.get(key) ?? open;
  box.append(head, ...rows.map(questionRow));
  if (words.length) box.append(terms);
  return box;
}
// What a search reads of each exchange, kept while its answer stays the same.
const searchTexts = new WeakMap();
function searchText(t, turn) {
  const old = searchTexts.get(turn);
  if (old && old.answer === turn.answer) return old;
  const name = lookedUp(t) === turn ? wordText(t) : turn.question.replace(/\s+/g, ' '),
    text = plainAnswer(turn.answer || ''),
    said = folded(text),
    now = { answer: turn.answer, name, text, said, all: folded(name) + ' ' + said };
  searchTexts.set(turn, now);
  return now;
}
// Where the first of these words is. Folding a text can add or remove letters, so count
// its length piece by piece up to there.
function findWords(text, words, out = folded(text)) {
  const w = words.find((x) => x && out.includes(x));
  if (!w) return null;
  const first = out.indexOf(w),
    end = first + w.length;
  let from = -1,
    at = 0,
    size = 0;
  for (const [piece] of text.matchAll(/[^]{1,200}(?![\p{M}ﾞﾟ\u1160-\u11ff])|[^]/gu)) {
    const all = folded(piece),
      { length } = all,
      // The fewest letters of this piece that pass.
      where = (test) => firstTrue(piece.length, (n) => test(folded(piece.slice(0, n))));
    if (from < 0 && size + length > first) from = at + where((s) => size + s.length > first) - 1;
    if (size + length >= end) {
      // A character can take several letters, and is another one until the last.
      let to = at + where((s) => s.startsWith(all.slice(0, end - size)));
      while (/^\p{M}/u.test(text.slice(to, to + 1))) to++;
      return [whole(text, from), to];
    }
    size += length;
    at += piece.length;
  }
  return null;
}
function foundRow({ t, turn, name, text, said }, words) {
  if (goneItems.has(t)) return goneQuestion(t);
  const row = listRow(name, '', () => openQuestion(t, turn, words)),
    more = t.turns.length - 1,
    found = findWords(text, words, said),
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
  row.dataset.of = t.id;
  return row;
}
function searchIndex(typed) {
  const each = folded(typed).split(/\s+/).filter(Boolean),
    phrase = each.join(' '),
    // Without the whole phrase, the longest word says the most.
    words = [...new Set([phrase, ...each.toSorted((x, y) => y.length - x.length)])],
    fits = (all) => each.every((w) => all.includes(w)),
    found = [];
  // An accent alone leaves nothing to look for.
  if (!each.length) return [found, each];
  for (const t of [...state.threads, ...goneItems.keys()]) {
    if (indexSaved && !t.saved) continue;
    const from = found.length;
    for (const turn of t.turns) {
      const x = searchText(t, turn);
      if (fits(x.all)) found.push({ ...x, t, turn, date: turn.date });
    }
    if (t.draft.trim() && fits(folded(t.draft))) found.push({ t, name: t.draft.trim(), text: '', date: Infinity });
    // One line stands for all of a deleted one.
    if (goneItems.has(t)) found.splice(from, Infinity, ...found.slice(from).sort((x, y) => y.date - x.date).slice(0, 1));
  }
  return [found.sort((x, y) => y.date - x.date), words];
}
function forgetSearch() {
  indexQuery = indexTurn = '';
  indexTop = 0;
  indexFor = null;
}
// Returning from a discussion finds the same search, place and row.
function showIndex(back = false, place = null) {
  const input = node('input'),
    finder = node('div', '', 'finder'),
    tools = node('div', '', 'tools'),
    orders = node('div', '', 'choices'),
    list = node('div'),
    status = node('h3'),
    from = back && !place && thread;
  // The search belongs to the discussion opened from it, not to one begun in the book since.
  if (place) {
    [indexQuery, indexTurn, indexFor] = place.search;
    indexTop = place.top;
  } else if (!back || (thread && thread !== indexFor)) forgetSearch();
  showAsk('index', marginTitle('Questions', null), [askControl(), closeControl(leaveAsk)], place);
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
  fresh.title = 'Ask about the book';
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
      owner = held && held.closest('[data-thread],[data-group],[data-turn]'),
      k = owner && [...owner.querySelectorAll('button')].indexOf(held),
      top = askBody.scrollTop,
      typed = indexQuery.trim();
    saved.hidden = !state.threads.some((t) => t.saved && indexed(t));
    if (saved.hidden) indexSaved = false;
    saved.setAttribute('aria-pressed', indexSaved);
    for (const b of orders.children) b.setAttribute('aria-pressed', b.dataset.order === indexOrder);
    orders.hidden = fresh.hidden = !!typed;
    tools.hidden = !!typed && saved.hidden;
    status.hidden = !typed;
    list.replaceChildren();
    if (typed) {
      const [found, words] = searchIndex(typed);
      const { length } = found.filter((x) => !goneItems.has(x.t));
      status.textContent = length ? counted(length, 'match').replace('matchs', 'matches') : 'No matches';
      for (const x of found.slice(0, 200)) list.append(foundRow(x, words));
      if (found.length > 200) list.append(node('p', 'Only the latest 200 are shown.', 'empty'));
    } else {
      const shown = [...state.threads, ...goneItems.keys()].filter((t) => indexed(t) && (!indexSaved || t.saved)),
        groups = indexGroupsOf(shown),
        // A short list needs no folding.
        all = indexOrder === 'recent' || indexSaved || shown.filter((t) => !justWord(t)).length <= 8;
      for (const g of groups) {
        const box = groupBox(g, all || g.here);
        if (g.here) box.dataset.here = '';
        list.append(box);
      }
      if (!groups.length) list.append(node('p', 'No questions yet.', 'empty'));
      if (canPrepare() && !indexSaved) {
        // Out of the way once it is done.
        if (preparing || unread().length) list.prepend(mapRow());
        else list.append(mapRow());
      }
    }
    askBody.scrollTop = top;
    fitAsk();
    if (!owner) return;
    const now = [...list.querySelectorAll('[data-thread],[data-group],[data-turn]')].find((x) =>
      ['thread', 'group', 'turn'].every((name) => x.dataset[name] === owner.dataset[name])
      // A question just brought back to a search.
    ) || list.querySelector(`[data-of="${owner.dataset.thread}"]`);
    (now?.matches('button') ? now : now?.querySelector('summary') || now?.querySelectorAll('button')[k] || now?.querySelector('button') || input).focus({ preventScroll: true });
  };
  drawIndex();
  askBody.scrollTop = indexTop;
  const row = from && [...list.querySelectorAll('[data-thread],[data-turn]')].find((x) => x.dataset.thread === from.id || x.dataset.turn === indexTurn);
  if (row) {
    const group = row.closest('details');
    if (group) {
      group.open = true;
      indexGroups.set(group.dataset.group, true);
    }
    (row.matches('button') ? row : row.firstChild).focus({ preventScroll: true });
    row.scrollIntoView({ block: 'nearest' });
  } else if (back) {
    const undo = list.querySelector('.gone button');
    (undo || askBody).focus({ preventScroll: true });
    undo?.scrollIntoView({ block: 'nearest' });
  } else {
    input.focus({ preventScroll: true });
    const now = list.querySelector('[data-here]');
    if (now && now.offsetTop > askBody.clientHeight * 0.7) now.scrollIntoView({ block: 'start' });
  }
}
function openQuestion(t, turn = null, words = []) {
  indexTop = askBody.scrollTop;
  indexTurn = turn?.id || t.id;
  indexFor = t;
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
  const back = () => {
    state.threads.push(t);
    persist();
    showAsked();
    if (!ask.hidden && askView === 'index') drawIndex();
  };
  back.question = true;
  removals.push(back);
  if (!ask.hidden) goneItems.set(t, back);
  persist();
  showAsked();
}
// Up and Down move through the list, as they do in Contents.
const indexStops = () => [...askBody.querySelectorAll('input,summary,.row,.terms button,.gone button')].filter((x) => x.getClientRects().length);
function installIndex() {
  askBody.addEventListener('keydown', (e) => {
    const step = { ArrowDown: 1, ArrowUp: -1 }[e.key];
    if (!step || askView !== 'index' || e.isComposing) return;
    const stops = indexStops(),
      // A row's own button counts as the row. The buttons above the list count as the field.
      k = Math.max(0, stops.indexOf(document.activeElement.closest('.item')?.firstChild || document.activeElement)),
      to = document.activeElement.closest('.tools') && step < 0 ? stops[0] : stops[k + step];
    if (!to) return;
    e.preventDefault();
    to.focus();
  });
}
