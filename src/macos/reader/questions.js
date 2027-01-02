// The provider sees only the final serialized message. Coordinates, catalog,
// notes and paths stay in the reader.
let provider = '',
  thread = null,
  busy = null;
const ask = $('ask'),
  askBody = $('askBody'),
  question = $('question'),
  questionLimit = 8192;
// One field serves every draft, so the caret, undo and paragraphs survive a
// trip through models, past questions or reading.
let askView = '',
  askHigh = false,
  fieldThread = null;
const fieldPlaces = new WeakMap();
// Called before a panel changes, so the newest caret is the one that comes back.
// Only the caret: text that came back selected would be replaced by the next key.
function keepCaret() {
  const field = writing && $('notes').querySelector('textarea');
  if (field) fieldPlaces.set(writing, [field.selectionEnd, field.selectionEnd]);
  if (fieldThread) fieldPlaces.set(fieldThread, [question.selectionEnd, question.selectionEnd, question.scrollTop]);
}
let setDisabled = () => {};
let bookModel = {},
  quickModels = [],
  catalogs = null,
  loadingModels = false;
function modelKey() {
  return JSON.stringify([bookModel.provider, bookModel.model]);
}
function useModel(model) {
  bookModel = model || {};
  provider = bookModel.model ? bookModel.label + ' · ' + bookModel.name : '';
}
const isModel = (a, b) => a.provider === b.provider && a.model === b.model;
// The last model used in any book is the default for the next one.
function rememberModel() {
  if (!provider) return;
  quickModels = [{ ...bookModel }, ...quickModels.filter((m) => !isModel(m, bookModel))];
}
function receiveModel(model) {
  const old = modelKey();
  useModel(model);
  rememberModel();
  if (old !== modelKey()) {
    state.generation++;
    mapError = '';
    persist();
  }
  if (resumeWord()) return;
  if (!ask.hidden && $('modelSearch')) leaveModels();
  else if (askView === 'compose') drawComposer();
  else if (askView === 'map') drawMap();
}
// Agents answer one at a time. Each joins the end of the list, so nothing
// already on screen moves or loses focus.
let showCatalog = null;
function receiveModels({ group, done }) {
  if (done) loadingModels = false;
  catalogs ??= [];
  if (group) catalogs.push(group);
  if (!ask.hidden && $('modelSearch')) showCatalog(group);
}
let leaveModels = () => compose(),
  modelsFrom = null;
function chooseModel(refresh = false, place = null) {
  if (busy || state.disabled || readOnly) return;
  // Back to where it was opened from.
  if (!refresh) {
    const from = (modelsFrom = place ? place.from : !ask.hidden && !wordWaiting ? askPlace() : null);
    leaveModels =
      from?.view === 'map' ? () => showMap() : () => compose(true, from?.view === 'compose' ? { ...from, full: onFullPage() } : null);
  }
  if ((!catalogs || refresh) && !loadingModels) {
    catalogs = null;
    loadingModels = true;
    send('models');
  }
  const search = node('input'),
    results = node('div');
  showAsk('models', marginTitle('Model', ['Back', () => leaveModels()]), [button('Refresh', () => chooseModel(true)), askControl(), closeControl(leaveAsk)], place);
  search.id = 'modelSearch';
  search.type = 'search';
  search.placeholder = 'Search models';
  search.setAttribute('aria-label', search.placeholder);
  results.className = 'models';
  const choices = () => Array.from(results.querySelectorAll('button'));
  const offer = (m, detail) => {
    const b = button(m.name, () => {
      wordModel = m;
      send('selectModel', { provider: m.provider, model: m.model });
    });
    b.title = m.model;
    if (detail) b.append(node('small', detail));
    b.setAttribute('aria-label', [m.name, m.label, detail].filter((x, i, all) => x && all.indexOf(x) === i).join(', '));
    b.setAttribute('aria-pressed', isModel(m, bookModel));
    results.append(b);
  };
  search.onkeydown = (e) => {
    if (e.isComposing || e.keyCode === 229) return;
    if (e.key === 'ArrowDown') choices()[0]?.focus();
    else if (e.key === 'Enter' && search.value.trim() && !e.repeat) choices()[0]?.click();
    else return;
    e.preventDefault();
  };
  results.onkeydown = (e) => {
    const step = { ArrowDown: 1, ArrowUp: -1 }[e.key];
    if (!step) return;
    e.preventDefault();
    (choices()[choices().indexOf(document.activeElement) + step] || (step < 0 ? search : document.activeElement)).focus();
  };
  const typed = () => search.value.trim().toLowerCase(),
    fits = (m) => [m.label, m.name, m.model].join(' ').toLowerCase().includes(typed()),
    status = node('p');
  showCatalog = (group) => {
    const rows = (group?.models || [])
      .map((m) => ({ provider: group.provider, label: group.label, model: m.id, name: m.name }))
      .filter(fits)
      .sort((a, b) => (b.model === group.current) - (a.model === group.current));
    const login = !rows.length && !typed() && group?.login;
    if (rows.length || login) results.append(node('h3', group.label));
    if (login) results.append(node('small', login));
    for (const m of rows)
      offer(m, m.model === group.current ? 'Default in ' + group.label : m.name !== m.model ? m.model : '');
    const empty = !results.querySelector('h3');
    status.textContent = loadingModels
      ? catalogs?.length
        ? 'Checking other agents…'
        : 'Checking installed agents…'
      : !empty
        ? ''
        : typed()
          ? 'No matching models.'
          : 'No agents found. Install Codex, Claude, OpenCode or Gemini, sign in, then refresh.';
    status.hidden = !status.textContent;
    results.append(status);
  };
  search.oninput = () => {
    const held = results.contains(document.activeElement) ? document.activeElement.getAttribute('aria-label') : null;
    results.replaceChildren();
    for (const [title, rows] of [
      ['Recent', quickModels.filter((m) => !m.favorite && fits(m)).slice(0, 4)],
      ['Favorites from Agents', quickModels.filter((m) => m.favorite && fits(m))],
    ]) {
      if (rows.length) results.append(node('h3', title));
      for (const m of rows) offer(m, m.label);
    }
    for (const group of catalogs || []) showCatalog(group);
    showCatalog();
    if (held) choices().find((b) => b.getAttribute('aria-label') === held)?.focus();
  };
  askBody.replaceChildren(
    search,
    node('small', 'The model sees your questions and the parts of the book they’re about.', 'aside'),
    results
  );
  if (place) search.value = place.typed;
  search.oninput();
  search.focus();
  if (place) askBody.scrollTop = place.top;
}
function setupQuestions(model, disabled, models) {
  state.disabled = !!disabled;
  quickModels = models || [];
  useModel(readOnly ? null : model);
  $('clearThreads').disabled = $('forget').disabled = readOnly;
  state.threads ??= [];
  state.generation ??= 0;
  for (const t of state.threads)
    for (const turn of t.turns) {
      if (turn.status === 'sending') turn.status = 'interrupted';
      // Earlier versions saved a copy of every passage. The book already has it.
      if (!readOnly)
        for (const x of turn.excerpts)
          if (x.text !== undefined) {
            x.sum = checksum(x.text);
            delete x.text;
          }
    }
  // A word was still being looked up when the book closed.
  if (!readOnly) state.threads = state.threads.filter((t) => !spent(t));
  paintPassages('asked', askedPassages());
  $('forget').onclick = () =>
    confirmData(
      'Delete your place, highlights, notes and questions for this book? The EPUB file stays.',
      () => {
        stopQuestion();
        stopPreparing();
        send('forget');
      }
    );
  $('clearThreads').onclick = () =>
    confirmData('Delete every question and answer for this book?', () => {
      stopQuestion();
      dropWord();
      thread = null;
      state.threads = [];
      // Undoing an earlier removal must not bring one back.
      removals.splice(0, removals.length, ...removals.filter((x) => !x.question));
      state.generation++;
      persist();
      closePanels();
      showAsked();
    });
  paths.ask = 'M3 4h18v13H10l-5 4v-4H3zM8 10h.1M12 10h.1M16 10h.1';
  if (readOnly) return;
  // Labelled, since this is the only way back to what was asked before.
  const launch = tool(
    'Questions',
    () => toggleMargin(ask, leaveAsk, () => (state.threads.some(indexed) || state.map ? showIndex() : askHere())),
    'ask'
  );
  launch.append(node('span', 'Questions'));
  launch.id = 'launch';
  panelTools.ask = launch;
  installWords();
  installIndex();
  tailButton('ask', 'Ask', () => askHere(), 'Meta+J');
  const enabled = () => {
    launch.hidden = !!state.disabled;
    $('disableAsk').textContent = state.disabled ? 'Enable Ask' : 'Disable Ask';
    moveTail();
  };
  setDisabled = (value) => {
    stopQuestion();
    stopPreparing();
    dropWord();
    state.generation++;
    // Agents still being asked were stopped. Ask them all again next time.
    if (value && loadingModels) {
      loadingModels = false;
      catalogs = null;
    }
    state.disabled = value;
    enabled();
    showAsked();
    persist();
    if (value && (!ask.hidden || cover?.place?.panel === ask)) closePanels();
  };
  $('disableAsk').hidden = false;
  $('disableAsk').onclick = () => send('disable', !state.disabled);
  enabled();
  installComposer();
  document.addEventListener(
    'keydown',
    (e) => {
      if (e.metaKey && e.key === 'j' && !e.isComposing && !$('zoom').open) {
        e.preventDefault();
        askHere();
      }
    },
    true
  );
}
function confirmData(label, action) {
  const box = $('confirm');
  box.replaceChildren(
    node('p', label),
    Object.assign(button('Delete', action), { className: 'danger' }),
    button('Cancel', () => box.replaceChildren())
  );
  box.scrollIntoView({ block: 'nearest' });
}
// The passage if any of it is on this page.
function passageLines(t) {
  const v = view.getBoundingClientRect(),
    r = t.b ? interval(t.a, t.b) : null;
  const lines = Array.from(r?.getClientRects() || []).filter(
    (q) => q.width > 0 && q.right > v.left && q.left < v.right && q.bottom > v.top && q.top < v.bottom
  );
  if (!lines.length) return null;
  return {
    top: Math.max(v.top, Math.min(...lines.map((q) => q.top))),
    bottom: Math.min(v.bottom, Math.max(...lines.map((q) => q.bottom))),
  };
}
// Without a selection, return to the question already open or still on this page.
function resumable(s) {
  if (s || !thread || !state.threads.includes(thread)) return false;
  // It may be waiting under Contents, Find or Marks.
  const under = cover?.place;
  return (!ask.hidden && askView !== 'index') || (under?.view === 'compose' && under.thread === thread) || busy?.thread === thread.id || (thread.b ? !!passageLines(thread) : !thread.about && same(thread.a, active));
}
function askHere(fresh = false) {
  if (readOnly || state.disabled) return;
  if (dirty) active = capture();
  const s = selection(),
    a = s?.a || active;
  if (!fresh && resumable(s)) {
    const place = leftAt.ask;
    if (openMargin() === ask && askView === 'compose') {
      if (openGlance()) closeGlance(false);
    } else if (ask.hidden && canReopen(place) && place.view === 'compose' && place.thread === thread) reopen({ ...place, full: false }, false);
    else compose();
    handKeyboard(question);
    return;
  }
  state.threads = state.threads.filter((t) => t === word || (!spent(t) && (t.draft || t.turns.length || t.saved)));
  const matching = state.threads.filter((t) => !t.about && same(t.a, a) && ((!s && !t.b) || same(s?.b, t.b))).reverse();
  thread = !fresh && (matching.find((t) => t.draft) || matching[0]);
  if (!thread) {
    thread = { id: newID(), a, b: s?.b, draft: '', turns: [] };
    state.threads.push(thread);
  }
  getSelection().removeAllRanges();
  compose();
}
// A question about the book itself keeps its page only to know how far the reader is.
function askAbout() {
  if (dirty) active = capture();
  thread = state.threads.find((t) => t.about && !indexed(t));
  if (!thread) {
    thread = { id: newID(), a: active, draft: '', turns: [], about: true };
    state.threads.push(thread);
  }
  compose();
}
// Put an unanswered question's passage back in hand. The draft stays with it.
function leaveAsk() {
  // Models opened from a word's card go back to it.
  if (wordWaiting && resumeWord()) return;
  const t = ['index', 'map'].includes(askView) ? null : thread;
  closePanels();
  if (t?.b && (t.draft || !t.turns.length) && passageLines(t)) selectedRange(t);
}
function selectedSlices(t) {
  const list = [];
  if (!t.b || !interval(t.a, t.b)) return list;
  for (let i = t.a.i; i <= t.b.i; i++) {
    const a = i === t.a.i ? offsetOf(t.a) : 0,
      b = i === t.b.i ? offsetOf(t.b) : chapters[i].text.length;
    if (chapters[i].text.slice(a, b).trim()) list.push([i, a, b]);
  }
  return list;
}
function extract([i, a, b]) {
  return chapters[i].text.slice(a, b);
}
// Saved with a range in place of its words, to notice if the text ever differs.
function checksum(text) {
  let h = 2166136261;
  for (let i = 0; i < text.length; i++) h = Math.imul(h ^ text.charCodeAt(i), 16777619);
  return (h >>> 0).toString(36);
}
const excerpt = (range) => ({ id: newID(), range, sum: checksum(extract(range)) });
const passages = (excerpts, limit) =>
  excerpts.map(({ id, range }) => ({ id, where: whereIs(range, limit), text: spaced(range) }));
// What a passage takes up in a request. Spacing out its blocks can double it.
const sent = (range, limit) => length8(spaced(range)) + length8(whereIs(range, limit));
// Each heading in Contents with its place in the whole book. One file often holds
// several chapters, and a name like “Chapter 2” needs the part above it.
let headings = null;
const lettersOf = (s) => s.normalize('NFKD').replace(/[^\p{L}\p{N}]/gu, '').toLowerCase();
// A chapter's letters alone, each with the place it ends. The last one is kept while
// its headings are placed.
let spelled = {};
function spell(text) {
  if (spelled.text === text) return spelled;
  const parts = [],
    places = [];
  for (let k = 0; k < text.length; k++)
    for (const x of lettersOf(text[k])) {
      parts.push(x);
      places.push(k + 1);
    }
  return (spelled = { text, letters: parts.join(''), places });
}
// Where a title ends in the book, which may space, punctuate or number it
// differently, or put an epigraph first. When the book never spells it out, wait for
// some of the text after its place.
function titleEnd({ text, start }, from, title) {
  const { letters, places } = spell(text),
    first = firstTrue(places.length, (k) => places[k] > from);
  // “Chapter 17: Mara Dies” may have its number spelled out. A few letters alone would
  // match anywhere.
  const named = lettersOf(title.replace(/^(?:\p{L}+\s+)?(?:\d+|[IVXLC]+)\s*[.:)–—-]\s*/u, ''));
  for (const wanted of [lettersOf(title), named.length > 3 ? named : '']) {
    const at = wanted ? letters.indexOf(wanted, first) : -1;
    if (at >= 0) return start + places[at + wanted.length - 1];
  }
  return start + (places[Math.min(first + title.length + 400, places.length) - 1] ?? from);
}
function bookHeadings() {
  if (headings) return headings;
  const above = [];
  headings = outline.map(({ title, p, level }) => {
    above.length = Math.min(above.length, level);
    const at = chapters[p.i].start + offsetOf(p),
      own = titleEnd(chapters[p.i], offsetOf(p), title),
      { title: parent, end: partEnd = 0 } = above.findLast((x) => x && x.at <= at) || {};
    above[level] = { title, at, end: own };
    return {
      at,
      // Known once the page holds all of it, and of the part it names.
      end: Math.max(own, partEnd),
      i: p.i,
      title: title.slice(0, 120),
      full: (parent && parent !== doc.title ? parent.slice(0, 60) + ' · ' : '') + title.slice(0, 120),
    };
  });
  spelled = {};
  return headings.sort((x, y) => x.at - y.at || x.i - y.i);
}
function opensHere([from, to]) {
  const list = bookHeadings(),
    k = firstTrue(list.length, (j) => list[j].at >= from);
  return k < list.length && list[k].at < to;
}
function chapterAt(i, offset, limit = Infinity) {
  const list = limit === Infinity ? bookHeadings() : bookHeadings().filter((h) => h.end <= limit),
    c = chapters[i],
    // Files with only a picture all start at one place in the text.
    k = firstTrue(list.length, (j) => list[j].at > c.start + offset || (list[j].at === c.start + offset && list[j].i > i)),
    found = list[k - 1];
  if (found?.i === i) return found.full;
  // What comes well before a file's first heading belongs to the chapter before.
  const next = list[k];
  if (next?.i === i && next.at < c.start + 200) return next.full;
  // Contents may skip a file. It goes by its own first heading, or the one before it.
  const own = !headings.some((h) => h.i === i) && c.el.querySelector('h1,h2,h3,h4'),
    at = own ? offsetOf(toPoint(own, 0)) : 0;
  return headings.some((h) => h.i === i) || at >= 200 || (own && titleEnd(c, at, c.title) > limit)
    ? found?.full || ''
    : c.title.slice(0, 180);
}
const whereIs = ([i, a], limit) =>
  `${chapterAt(i, a, limit)} (${Math.round((100 * (chapters[i].start + a)) / doc.total)}%)`.trim();
// A selected word alone could be any of several on the page. Show it in its sentence.
function inContext(f, limit) {
  const x = f.focus.length === 1 && f.excerpts.find((e) => e.id === f.focus[0]);
  if (!x || x.range[2] - x.range[1] > 400) return '';
  const [i, a, b] = x.range,
    { text, start } = chapters[i],
    from = whole(text, Math.max(0, a - 240)),
    to = whole(text, Math.min(text.length, limit - start, b + 240)),
    gap = (at) => (breaksOf(chapters[i]).includes(at) ? '\n' : '');
  return (
    (from < a ? spaced([i, from, a]) + gap(a) : '') +
    '⟦' +
    spaced(x.range) +
    '⟧' +
    (b < to ? gap(b) + spaced([i, b, to]) : '')
  );
}
// “lead?” could be in any language. This question tells which, or else earlier
// ones. Only a code for it leaves this Mac.
const commonWords = {
  en: 'the of is and what why how who does did this that it was he she they in to mean here you your my about',
  fr: 'le les des du est et que qui quoi pourquoi comment dans pas pour ce ça une il elle où ici au veut dire sens tu ne vous je cette avec traduis',
  es: 'el los las del es y qué que quién por cómo en no para este una se',
  de: 'der die das ist und was warum wie wer nicht ein eine zu den von er sie',
  it: 'il gli del della è e che chi perché come non per questo una di',
  pt: 'o os do da é e que quem por como não para este uma em',
};
// The lead is the share of words that must set a language apart from the next one.
function languageOf(texts, lead = 0) {
  // Some scripts name their language, unless they are only quoted in another one.
  const count = (script) => texts.join(' ').match(script)?.length || 0,
    kana = count(/[\p{sc=Hiragana}\p{sc=Katakana}]/gu),
    hangul = count(/\p{sc=Hangul}/gu),
    han = count(/\p{sc=Han}/gu),
    others = count(/(?:(?![\p{sc=Hiragana}\p{sc=Katakana}\p{sc=Hangul}\p{sc=Han}])\p{L})+/gu);
  const written = hangul > kana + han ? 'ko' : kana > han / 10 ? 'ja' : 'zh';
  if (kana + hangul + han > 4 * others) return written;
  const words = texts.flatMap((x) => x.toLowerCase().match(/\p{L}+/gu) || []),
    [first, second] = Object.entries(commonWords)
      .map(([code, list]) => {
        const known = new Set(list.split(' '));
        return [words.filter((w) => known.has(w)).length, code];
      })
      .sort((x, y) => y[0] - x[0]);
  return first[0] - second[0] > lead * words.length ? first[1] : kana + hangul + han > others ? written : '';
}
function readerLanguage(question) {
  const asked = state.threads.flatMap((t) => t.turns).sort((x, y) => y.date - x.date);
  return languageOf([question]) || languageOf(asked.slice(0, 20).map((u) => u.question)) || navigator.language;
}
// What the model's search words should be in. The start is often a licence or a
// preface in another language, so look where the reader is. A Dutch or Latin page has
// a few English or French words, so a language not listed above stays unnamed.
const bookLanguage = (ranges) => languageOf(ranges.map(extract), 0.09);
function outgoing(f) {
  const turns = state.threads.find((t) => t.id === f.thread).turns;
  return JSON.stringify({
    book: f.book,
    chapter: f.chapter,
    chapters: f.chapters,
    scope: f.mode === 'whole' ? 'whole' : 'here',
    question: f.question,
    language: f.language,
    written: f.written,
    asked: f.asked,
    history: f.history.map(({ turn, length }) => {
      const { question, answer } = turns.find((u) => u.id === turn);
      return { question, answer: length < answer.length ? answer.slice(0, length).trimEnd() + '\n\n[…]' : answer };
    }),
    focus: f.focus,
    context: f.context,
    page: f.page,
    excerpts: passages(f.excerpts, f.limit),
    map: f.map,
    web: f.web,
  });
}
// Avoiding spoilers, a question sees the book up to the furthest place read, or to the end
// of its passage or of the page on screen when that is later.
// A question about the book itself is asked from wherever the reader is now.
const placeOf = (t) => (t.about ? { a: dirty ? capture() : active } : t);
function limitOf(t) {
  if (state.whole) return doc.total;
  const { a: from, b: last = from } = placeOf(t);
  return Math.max(chapters[last.i].start + offsetOf(last), pageEnd(), reached());
}
const endOf = ([i, , b]) => chapters[i].start + b;
// Earlier exchanges go along unless they were sent with a later limit. An answer can
// repeat anything it was shown, and so can the ones after it. Older versions didn't
// save the limit, so what those follow-ups saw is unknown.
const allowed = (turn, limit, whole) =>
  turn.status === 'verified' &&
  (whole || turn.mode !== 'whole') &&
  (turn.limit ?? (turn.history.length ? doc.total : Math.max(...turn.excerpts.map((x) => endOf(x.range))))) <= limit;
function eligible(turn, limit = limitOf(thread)) {
  return turn.route === modelKey() && turn.generation === state.generation && allowed(turn, limit, state.whole);
}
// Whether the company behind one model may see what was asked of another. OpenCode
// reaches many companies, and its model names don't always say which.
function sameCompany(a, b) {
  // A damaged record names no company.
  const agent = (route) => {
    try {
      const parts = JSON.parse(route);
      return parts.length === 2 && parts.every((x) => typeof x === 'string') && parts[0];
    } catch {
      return false;
    }
  };
  return !!agent(a) && (a === b || (agent(a) === agent(b) && ['codex', 'claude', 'gemini'].includes(agent(a))));
}
// Exchanges from anywhere else in the book, newest first. Only the company that
// answered them may see them again.
function remembered(f) {
  const sent = new Set([...f.history, ...(f.recalled || [])].map((x) => x.turn));
  return state.threads
    .flatMap((t) => t.turns.map((turn) => ({ t, turn })))
    .filter(
      ({ t, turn }) =>
        !sent.has(turn.id) &&
        turn.id !== f.id &&
        sameCompany(turn.route, f.route) &&
        allowed(turn, f.limit, f.mode === 'whole') &&
        // Older versions could leave part of a selection out of what they sent.
        (t.about || chapters[(t.b || t.a).i].start + offsetOf(t.b || t.a) <= f.limit)
    )
    .sort((x, y) => y.turn.date - x.turn.date);
}
const shorten = (text, n) => (text.length > n ? text.slice(0, whole(text, n)).trimEnd() + '…' : text);
// What was asked before, without the answers. A word's question is often just “meaning?”.
function askedBefore(f) {
  const before = remembered(f),
    all = before.filter(({ t, turn }) => lookedUp(t) !== turn),
    rows = [];
  let bytes = 0;
  for (const { t, turn } of all) {
    const words = t.b && turn === t.turns[0] ? spaced([t.a.i, offsetOf(t.a), t.a.i === t.b.i ? offsetOf(t.b) : chapters[t.a.i].text.length]) : '',
      row = (words.trim() ? '“' + shorten(words.trim().replace(/\s+/g, ' '), 60) + '” ' : '') + shorten(turn.question.replace(/\s+/g, ' '), 140);
    bytes += length8(row);
    if (rows.length === 40 || bytes > askedLimit) break;
    rows.push(row);
  }
  return { rows, older: all.length - rows.length, ...wordList(before.filter((x) => !all.includes(x))) };
}
// The exchanges that best match what the model recalls and the reader's question. Words that are
// common in the book, or in the exchanges, say little about which one is meant.
function recall(query, f) {
  const before = remembered(f);
  if (!before.length) return [];
  const plainWords = new Set([...Object.values(commonWords), 'on me'].flatMap(terms)),
    telling = (text) => terms(text).filter((w) => !plainWords.has(w)),
    rows = before.map(({ t, turn }) => {
      const said = telling(turn.answer);
      return { turn, t, asked: new Set(telling(turn.question + ' ' + selectedSlices(t).map(extract).join(' '))), said: new Set(said), length: said.length };
    }),
    // “What did you compare her to?”: a word no exchange holds tells nothing.
    wanted = new Set(telling(query + ' ' + f.question).filter((w) => rows.some((r) => r.asked.has(w) || r.said.has(w)))),
    mean = rows.reduce((n, r) => n + r.length, 0) / rows.length,
    seen = new Map();
  if (!wanted.size) return [];
  let all = 0;
  for (const [i, c] of chapters.entries()) {
    if (c.start >= f.limit) break;
    for (const range of passagesOf(i, f.limit)) {
      all++;
      for (const w of new Set(terms(spaced(range)))) if (wanted.has(w)) seen.set(w, (seen.get(w) || 0) + 1);
    }
  }
  const weight = new Map(
    [...wanted].map((w) => [
      w,
      Math.log(1 + all / ((seen.get(w) || 0) + 0.5)) *
        Math.log(1 + (rows.length + 1) / (1 + rows.filter((r) => r.asked.has(w) || r.said.has(w)).length)),
    ])
  );
  for (const r of rows) {
    // A long answer has more words to match by chance.
    const share = 1 / (0.5 + (0.5 * r.length) / (mean || 1));
    r.score = [...wanted].reduce((n, w) => n + (r.asked.has(w) ? 2 : r.said.has(w) ? share : 0) * weight.get(w), 0);
  }
  const clear = 0.8 * Math.max(0, ...telling(f.question).map((w) => weight.get(w) || 0)),
    top = Math.max(...rows.map((r) => r.score));
  return rows
    .filter((r) => r.score > 0 && r.score >= Math.max(clear, top / 2))
    .sort((x, y) => y.score - x.score)
    .slice(0, 3);
}
// Whole paragraphs, with short neighbors joined and long ones split by sentence. Where
// the limit falls inside a chapter, what follows it must not decide where they are cut.
function passagesOf(i, limit) {
  const c = chapters[i],
    stop = whole(c.text, Math.min(c.text.length, limit - c.start)),
    out = [];
  if (stop === c.text.length && c.passages) return c.passages;
  const ends = [...breaksOf(c).filter((at) => at < stop), stop];
  let from = 0;
  for (const [k, end] of ends.entries()) {
    if (end - from < 400 && k < ends.length - 1) continue;
    while (end - from > 1600) {
      const stops = [...c.text.slice(from + 600, from + 1400).matchAll(/[.!?…]["”’)]*\s/g)],
        last = stops.at(-1),
        to = last ? from + 600 + last.index + last[0].length : whole(c.text, from + 1400);
      out.push([i, from, to]);
      from = to;
    }
    if (c.text.slice(from, end).trim()) out.push([i, from, end]);
    from = end;
  }
  if (stop === c.text.length) c.passages = out;
  return out;
}
// Never cut a character in half.
function whole(text, at) {
  return at < text.length && /[\uDC00-\uDFFF]/.test(text[at]) ? at - 1 : at;
}
// Chinese, Japanese and Thai don't put spaces between words. Pairs of characters
// stand in for them.
const unspaced = '[\\p{sc=Han}\\p{sc=Hiragana}\\p{sc=Katakana}\\p{sc=Thai}ー]',
  wordParts = new RegExp(unspaced + '+|(?:(?!' + unspaced + ')[\\p{L}\\p{M}\\p{N}])+', 'gu'),
  unspacedStart = new RegExp('^' + unspaced, 'u');
// Accents and ligatures are often typed without, or differ between editions.
const folded = (s) => s.normalize('NFKD').replace(/[\u0300-\u036f]/g, '').normalize('NFKC').toLowerCase().replace(/ς/g, 'σ').replace(/œ/g, 'oe').replace(/æ/g, 'ae').replace(/ß/g, 'ss');
function terms(s) {
  const out = [];
  for (const w of folded(s).match(wordParts) || []) {
    if (unspacedStart.test(w)) {
      const c = [...w];
      if (c.length === 1) out.push(w);
      for (let k = 1; k < c.length; k++) out.push(c[k - 1] + c[k]);
    } else if (w.length > 1) out.push(w.length > 4 && w.endsWith('s') && !w.endsWith('ss') ? w.slice(0, -1) : w);
  }
  return out;
}
// Contents pages and indexes name what comes later and say nothing about it.
function mostlyLinks([i, a, b]) {
  const c = chapters[i];
  c.links ??= [...c.el.querySelectorAll('a[data-ref]')]
    .filter((x) => !isCall(x) && x.textContent.trim())
    .map((x) => [offsetOf(toPoint(x, 0)), x.textContent.length]);
  let linked = 0;
  // Links come in order and never nest, so at most one reaches in from before.
  for (let k = Math.max(0, firstTrue(c.links.length, (j) => c.links[j][0] >= a) - 1); c.links[k]?.[0] < b; k++)
    linked += Math.max(0, Math.min(b, c.links[k][0] + c.links[k][1]) - Math.max(a, c.links[k][0]));
  return linked > c.text.slice(a, b).trim().length / 2;
}
// Where the page on screen ends.
function pageEnd() {
  const page = visibleText().at(-1);
  return page ? chapters[page[0]].start + page[2] : 0;
}
// A page with only a picture still has a place. While the text is scrolling, the saved
// place is still the one it left.
function hereEnd() {
  const p = dirty ? capture() : active;
  return pageEnd() || chapters[p.i].start + offsetOf(p);
}
// The page on screen and the text around the passage, up to the limit, most useful
// first. A selection speaks for itself, unless the reader has turned the page since.
function nearby(asked, limit) {
  const t = placeOf(asked),
    a = chapters[t.a.i].start + offsetOf(t.a),
    b = t.b ? chapters[t.b.i].start + offsetOf(t.b) : a,
    seen = visibleText(),
    top = seen.length ? chapters[seen[0][0]].start + seen[0][1] : 0,
    end = Math.min(limit, pageEnd(), top + 6000),
    page = t.b && a < end && b > top ? [b, b] : [top, end],
    out = [];
  const take = (from, to) => {
    for (const [i, c] of chapters.entries()) {
      const lo = Math.max(from, c.start) - c.start,
        hi = Math.min(to, c.start + c.text.length) - c.start;
      if (lo >= hi) continue;
      const range = [i, whole(c.text, lo), whole(c.text, hi)];
      if (c.text.slice(range[1], range[2]).trim()) out.push(range);
    }
  };
  // Start with a whole paragraph when one begins soon enough.
  const opening = (from, to) => {
    const c = chapters.findLast((x) => x.start <= from),
      list = breaksOf(c),
      next = list[firstTrue(list.length, (j) => c.start + list[j] >= from)];
    return from > c.start && c.start + next < to ? c.start + next : from;
  };
  take(...page);
  const count = out.length,
    from = Math.max(0, a - 3500),
    to = Math.min(limit, b + 3500);
  // The same text never goes twice.
  for (const [lo, hi] of [
    [from, a],
    [b, to],
  ]) {
    if (lo < page[0]) take(lo === from ? opening(lo, Math.min(hi, page[0])) : lo, Math.min(hi, page[0]));
    if (hi > page[1]) take(Math.max(lo, page[1]), hi);
  }
  // In a prepared book, whatever was read since the last summary goes too, if there is room.
  const told = !t.b && mapEnd(limit);
  if (told && out.length) {
    const gaps = [];
    let at = told;
    for (const [lo, hi] of out.map(([i, x, y]) => [chapters[i].start + x, chapters[i].start + y]).sort((x, y) => x[0] - y[0])) {
      if (lo > at) gaps.push([at, lo]);
      at = Math.max(at, hi);
    }
    // After turning back, that is further on.
    if (limit > at) gaps.push([at, limit]);
    if (gaps.reduce((n, [lo, hi]) => n + hi - lo, 0) < 12000) for (const gap of gaps) take(...gap);
  }
  return { ranges: out, page: out.slice(0, count) };
}
const contextLimit = 24576,
  searchLimit = 24576,
  passageLimit = 16384,
  historyLimit = 64000,
  askedLimit = 3072,
  wordsLimit = 2048,
  wireLimit = 229376;
// What goes with the question: the selection and the text around it. The model
// asks for anything else, so a question that doesn't need the book stays small.
function gather(t) {
  const selected = selectedSlices(t),
    limit = limitOf(t),
    around = nearby(t, limit),
    picked = [];
  let bytes = 0;
  if (selected.reduce((n, x) => n + length8(spaced(x)), 0) > passageLimit || selected.length > 6)
    throw Error('Select a shorter passage.');
  const page = [];
  for (let range of [...selected, ...around.ranges]) {
    const shown = around.page.includes(range);
    let n = sent(range, limit);
    // A long selection leaves less room. Keep the start of the page rather than none of it.
    if (shown && bytes + n > contextLimit) {
      const [i, a, b] = range,
        { text } = chapters[i],
        fits = firstTrue(b - a, (k) => bytes + sent([i, a, a + k + 1], limit) > contextLimit);
      range = [i, a, whole(text, a + fits)];
      if (!text.slice(a, range[2]).trim()) continue;
      n = sent(range, limit);
    }
    if (picked.length === 14 || bytes + n > contextLimit) continue;
    bytes += n;
    picked.push(range);
    if (shown) page.push(range);
  }
  if (!picked.length) throw Error('There’s no text here to ask about yet.');
  const rest = picked.splice(selected.length).sort((x, y) => x[0] - y[0] || x[1] - y[1]);
  return { ranges: [...picked, ...rest], focus: selected.length, page };
}
// The passages that best match a search, in reading order. Text past the limit is
// never even scored. What the model already has is left out.
function lookup(query, limit, taken) {
  const wanted = new Set(terms(query)),
    // The text only has pairs of Chinese or Japanese characters. Look for the words
    // themselves too, since one may be a single character or a longer name.
    unspacedWords = new Set((folded(query).match(wordParts) || []).filter((w) => unspacedStart.test(w))),
    // Names start with a capital. Scripts without spaces have none to tell them by.
    names = new Set([...unspacedWords, ...(query.match(wordParts) || []).filter((w) => /^\p{Lu}/u.test(w)).flatMap(terms)]),
    overlaps = (list, [i, a, b]) => list.some(([j, x, y]) => i === j && a < y && x < b),
    pool = [],
    seen = new Map();
  for (const [i, c] of chapters.entries()) {
    if (c.start >= limit) break;
    for (const range of passagesOf(i, limit)) {
      if (mostlyLinks(range)) continue;
      const counts = new Map(),
        text = spaced(range),
        words = terms(text),
        same = unspacedWords.size ? folded(text) : '',
        p = { range, counts, length: words.length, k: pool.length };
      for (const w of words) if (wanted.has(w)) counts.set(w, (counts.get(w) || 0) + 1);
      for (const w of unspacedWords) if (same.includes(w)) counts.set(w, same.split(w).length - 1);
      for (const w of counts.keys()) {
        const s = seen.get(w);
        seen.set(w, { n: (s?.n || 0) + 1, first: s?.first || p });
      }
      pool.push(p);
    }
  }
  const mean = pool.reduce((n, p) => n + p.length, 0) / (pool.length || 1);
  // Rank by the words that set a paragraph apart, so common ones count for little
  // and names for more.
  for (const p of pool) {
    p.score = 0;
    for (const [w, n] of p.counts)
      p.score +=
        ((names.has(w) ? 1.5 : 1) * Math.log(1 + (pool.length - seen.get(w).n + 0.5) / (seen.get(w).n + 0.5)) * n * 2.2) /
        (n + 1.2 * (0.25 + (0.75 * p.length) / mean));
  }
  // Every word is common in the first few pages, so a weak match there still counts.
  const enough = Math.min(0.5, pool.reduce((n, p) => Math.max(n, p.score), 0) / 2),
    best = pool
      .filter((p) => p.score > enough && !overlaps(taken, p.range))
      .sort((x, y) => y.score - x.score)
      .slice(0, 22),
    found = [];
  let bytes = 0;
  const add = (p) => {
    const n = sent(p.range, limit);
    if (found.length === 24 || (found.length && bytes + n > searchLimit) || overlaps([...taken, ...found], p.range)) return;
    bytes += n;
    found.push(p.range);
  };
  if (best.length) {
    add(best[0]);
    // The best match may say “he”. The paragraph before it often says who.
    const before = pool[best[0].k - 1];
    if (before?.range[0] === best[0].range[0]) add(before);
  }
  // A name is explained where it first comes up, which ranking alone can miss.
  const known = [...names].filter((w) => seen.has(w));
  for (const w of known.sort((x, y) => seen.get(x).n - seen.get(y).n).slice(0, 4)) add(seen.get(w).first);
  best.forEach(add);
  return found.sort((x, y) => x[0] - y[0] || x[1] - y[1]);
}
// As much of a text as fits, ending with a whole paragraph unless that loses too much.
function fitting(text, bytes) {
  if (length8(text) <= bytes) return text.length;
  const end = whole(text, new TextDecoder().decode(new TextEncoder().encode(text).slice(0, Math.max(0, bytes - 3))).length - 1),
    stop = text.lastIndexOf('\n\n', end);
  return stop > end / 2 ? stop : Math.max(0, end);
}
// Earlier exchanges, newest first until the room runs out. The latest always
// goes. Each is kept as a reference, since the thread already holds its words.
function earlier(t) {
  const limit = limitOf(t),
    rows = [];
  let left = historyLimit;
  for (const turn of t.turns.slice().reverse()) {
    if (!eligible(turn, limit)) continue;
    left -= length8(turn.question);
    const length = fitting(turn.answer, left);
    if (length < 1) break;
    left -= length8(turn.answer.slice(0, length));
    rows.unshift({ turn: turn.id, length });
    if (length < turn.answer.length) break;
  }
  return rows;
}
// The chapters a question about the whole book may name. Later titles can give
// the story away.
function chapterTitles(limit) {
  let titles = bookHeadings()
    .filter((h, k, all) => h.end <= limit && h.title && h.title !== all[k - 1]?.title)
    .map((h) => h.title);
  // A long list loses every other title rather than the start of the book.
  while (titles.reduce((n, x) => n + length8(x), 0) > 4096) titles = titles.filter((_, k) => k % 2 === 0);
  return titles;
}
function freeze(t, question) {
  const { ranges, focus, page } = gather(t),
    { a } = placeOf(t),
    excerpts = ranges.map(excerpt),
    limit = limitOf(t),
    f = {
      book: [$('title').textContent, doc.author].filter(Boolean).join(' by ').slice(0, 200),
      limit,
      chapter: chapterAt(a.i, offsetOf(a), limit),
      chapters: t.b ? [] : chapterTitles(limit),
      question,
      language: readerLanguage(question),
      written: bookLanguage(ranges),
      excerpts,
      focus: excerpts.slice(0, focus).map((x) => x.id),
      page: excerpts.filter((x) => page.includes(x.range)).map((x) => x.id),
      history: earlier(t),
      // A word is explained by its sentence.
      map: t.word && !t.turns.length ? [] : summariesUpTo(limit),
      mode: state.whole ? 'whole' : 'here',
      // A page on the web may tell the end. A word is explained by the book.
      web: !!state.whole && !(t.word && !t.turns.length),
      provider,
      route: modelKey(),
      generation: state.generation,
      thread: t.id,
    };
  return { ...f, asked: askedBefore(f), context: inContext(f, limit) };
}
// The model asks for passages by their words. What it gets is found here, kept
// to the limit this question was sent with and recorded before it leaves.
let reading = '';
function searchBook({ id, query }) {
  if (!busy || busy.id !== id || busy.generation !== state.generation) return;
  reading = 'Reading what it found in the book…';
  const found = lookup(query, busy.limit, busy.excerpts.map((x) => x.range)).map(excerpt);
  (busy.searches ??= []).push(query);
  busy.excerpts.push(...found);
  send('found', { id, wire: JSON.stringify({ passages: passages(found, busy.limit) }), state: snapshot() });
  showProgress();
}
// Earlier answers come back only when the model asks for them. Sent with every
// search, a mistake in one would spread to the next.
function searchAsked({ id, query }) {
  if (!busy || busy.id !== id || busy.generation !== state.generation) return;
  reading = 'Reading what you asked before…';
  const found = recall(query, busy);
  (busy.recalled ??= []).push(...found.map(({ turn }) => ({ turn: turn.id })));
  const asked = found.map(({ t, turn }) => ({
    where: t.about ? 'about the book as a whole' : whereIs([t.a.i, offsetOf(t.a), offsetOf(t.a) + 1], busy.limit),
    question: lookedUp(t) === turn ? '“' + wordText(t) + '”' : shorten(turn.question, 500),
    answer: turn.answer.slice(0, fitting(turn.answer, 2400)).trim(),
  }));
  send('found', { id, wire: JSON.stringify({ asked }), state: snapshot() });
  showProgress();
}
// The model asks for the web in words of its own, which another session then looks up. They
// are all that leaves. The record of them is saved before that.
let webPages = [];
function searchWeb({ id, query }) {
  if (!busy || busy.id !== id || busy.generation !== state.generation || busy.mode !== 'whole') return;
  reading = 'Searching the web…';
  (busy.web ??= []).push(query);
  send('found', { id, wire: JSON.stringify({ web: true }), state: snapshot() });
  showProgress();
}
function receivePages({ id, pages }) {
  if (!busy || busy.id !== id || busy.generation !== state.generation) return;
  reading = pages?.length ? 'Reading what it found on the web…' : 'Thinking…';
  webPages.push(...(pages || []).filter((p) => typeof p?.id === 'string' && typeof p.title === 'string' && typeof p.text === 'string' && webHost(p.url)));
  showProgress();
}
// The site a page is on, or nothing when the address isn't one for a browser.
function webHost(url) {
  try {
    const { protocol, hostname, username, password } = new URL(url);
    return typeof url === 'string' && ['http:', 'https:'].includes(protocol) && !username && !password ? hostname.replace(/^www\./, '') : '';
  } catch {
    return '';
  }
}
// Models straighten quotes and dashes and collapse spaces. Match through that
// and point at the book's own characters.
function plainText(text) {
  const same = { '‘': "'", '’': "'", '“': '"', '”': '"', '–': '-', '—': '-' };
  let out = '';
  const places = [];
  for (let i = 0; i < text.length; i++) {
    if (/\s/.test(text[i])) continue;
    out += same[text[i]] || text[i];
    places.push(i);
  }
  return { out, places };
}
function locate(text, quote) {
  const source = plainText(text),
    wanted = plainText(quote.replace(/^[\s"“”'‘’…]+|[\s"“”'‘’…]+$/g, '')).out,
    k = wanted.length < 4 || !/[\p{L}\p{N}]/u.test(wanted) ? -1 : source.out.indexOf(wanted);
  return k < 0 ? null : [source.places[k], source.places[k + wanted.length - 1] + 1];
}
// An answer stands on its own. A quote becomes a link only when the book has it.
function verify(turn, result) {
  if (!result || typeof result.answer !== 'string' || !result.answer.trim()) return false;
  const sources = [],
    pages = [];
  for (const src of Array.isArray(result.sources) ? result.sources.slice(0, 12) : []) {
    const page = webPages.find((p) => p.id === src?.id);
    if (page && !pages.some((p) => p.url === page.url)) pages.push({ title: page.title, url: page.url });
    const item = turn.excerpts.find((e) => e.id === src?.id),
      text = item && extract(item.range),
      found = item && typeof src.quote === 'string' && locate(text, src.quote);
    if (!found) continue;
    const [i, a] = item.range,
      quote = text.slice(...found);
    if (!sources.some((x) => x.quote === quote))
      sources.push({ quote, a: point(i, a + found[0]), b: point(i, a + found[1]) });
  }
  turn.answer = result.answer.trim();
  turn.sources = sources;
  if (pages.length) turn.pages = pages;
  turn.unknown = guesses(turn);
  return true;
}
// A model can take a name from memory, search for it, then trust its own search.
// Point out the ones this much of the book never mentions.
function guesses(turn) {
  const names = new Set(
      ((turn.searches || []).join(' ').match(/(?<![\p{L}\p{N}])\p{Lu}[\p{L}’'-]{2,}/gu) || []).map((name) =>
        name.replace(/[’'](?:s?$)/, '')
      )
    ),
    said = (text, name) =>
      new RegExp('(?<![\\p{L}\\p{N}])' + name.replace(/[’']/g, "[’']") + '(?![\\p{L}\\p{N}])', 'u').test(text),
    asked = [turn.book, turn.question, ...webPages.map((p) => p.title + ' ' + p.text)].join(' '),
    read = names.size
      ? chapters
          .filter((c) => c.start < turn.limit)
          .map((c, i) => spaced([i, 0, Math.min(c.text.length, turn.limit - c.start)]))
      : [];
  return [...names].filter(
    (name) =>
      said(turn.answer, name) &&
      !said(asked, name) &&
      !read.some((text) => said(text, name))
  );
}
function finishQuestion({ id, response, error }) {
  if (!busy || busy.id !== id || busy.generation !== state.generation) return;
  const turn = busy;
  busy = null;
  turn.status =
    error === 'save'
      ? 'unsaved'
      : error === 'setup'
        ? 'setup'
        : error === 'invalid'
          ? 'unsupported'
          : !response
            ? 'unavailable'
            : verify(turn, response)
              ? 'verified'
              : 'unsupported';
  persist();
  const from = state.threads.find((t) => t.id === turn.thread);
  if (word !== from) forgetWord(from);
  // A word that waited for this question is next.
  if (word && !word.turns.length) lookUp();
  else drawWord();
  renderMargins();
  if (ask.hidden) return;
  refreshAsk(turn);
  if (following && askView === 'compose' && thread?.turns.at(-1) === turn) showLatest();
}
// Draw an exchange again once it is over, with the buttons that go with it.
function refreshAsk(turn) {
  if (ask.hidden) return;
  if (askView === 'index') {
    drawIndex();
    return;
  }
  if (askView === 'map') drawMap();
  if (askView === 'compose' && thread?.id === turn.thread) {
    const old = $(turn.id);
    if (old) {
      settleTurn(old, turn);
      $('askStatus').textContent = turn.status === 'verified' ? 'Answer ready' : 'No answer';
      drawOutline();
    }
  }
  drawComposer();
  fitAsk();
}
// The question and the answer stay where they are, with any selection or mark in them.
function settleTurn(section, turn) {
  const own = [...section.children].filter((x) => x.matches('.asked,.whole,.answer') || x.remove());
  let last = null;
  for (const x of [...showTurn(turn).children]) {
    const mine = own.find((y) => y.classList[0] === x.classList[0]);
    if (!mine) last ? last.after(x) : section.prepend(x);
    else if (mine.matches('.answer')) drawAnswer(mine, turn.answer || '');
    last = mine || x;
  }
}
// The answer grows below its question. The view moves only until that question
// reaches the top, and not at all once the reader scrolls.
let following = true;
function receivePart({ id, text, reset }) {
  if (!busy || busy.id !== id || busy.generation !== state.generation) return;
  busy.answer = (reset ? '' : busy.answer || '') + text;
  showProgress();
}
function showProgress() {
  if (word?.id === busy.thread) drawWord();
  if (ask.hidden || askView !== 'compose' || thread?.id !== busy.thread) return;
  const section = $(busy.id);
  if (!section) return;
  drawAnswer(section.querySelector('.answer'), busy.answer || '');
  const wait = section.querySelector('.error');
  wait.textContent = waiting(busy);
  wait.hidden = !wait.textContent;
  fitAsk();
  if (following && thread.turns.at(-1) === busy) showLatest();
}
const waiting = (turn) => (turn.answer ? '' : turn.searches || turn.recalled || turn.web ? reading : 'Thinking…');
function stopQuestion() {
  if (!busy) return;
  busy.status = 'interrupted';
  busy = null;
  send('stop');
  persist();
  // A word that waited for this question can be looked up now.
  if (word && !word.turns.length) drawWord();
}
function askError(text) {
  $('askError').textContent = text;
  fitAsk();
}
// A retry sends its own question and leaves the draft alone.
function sendQuestion(again = '') {
  if (!thread || state.disabled || readOnly) return;
  if (busy) {
    askError('Still answering. Your draft is kept.');
    return;
  }
  if (!provider) {
    chooseModel();
    return;
  }
  const words = again || thread.draft.trim();
  if (!words) return;
  if (length8(words) > questionLimit) {
    askError(draftLimit(words));
    return;
  }
  try {
    submit(thread, words, again ? null : () => (thread.draft = ''));
    compose();
  } catch (err) {
    askError(err.message);
  }
}
function submit(t, words, sent) {
  const f = freeze(t, words),
    wire = outgoing(f);
  if (length8(wire) > wireLimit) throw Error('That’s too much to send. Shorten the question or the selection.');
  if (length8(JSON.stringify(state.threads)) + length8(wire) > 4194304)
    throw Error('Questions for this book have run out of room. Delete some older ones to continue.');
  const turn = { ...f, id: newID(), date: Date.now(), status: 'sending' };
  // Worked out again for each question, so not worth saving.
  for (const key of ['chapters', 'context', 'language', 'page', 'web', 'written']) delete turn[key];
  turn.asked = f.asked.rows.length;
  if (f.asked.words.length) turn.words = f.asked.words.length;
  turn.map = f.map.length;
  busy = turn;
  webPages = [];
  // A word looked up beside a discussion doesn't move it.
  if (thread === t) {
    following = true;
    // Earlier exchanges fold as the discussion goes on. The one this may be about stays open.
    unfolded.clear();
    unhidden.clear();
    if (t.turns.length) unfolded.add(t.turns.at(-1).id);
  }
  t.turns.push(turn);
  sent?.();
  rememberModel();
  send('ask', { id: turn.id, wire, model: bookModel, state: snapshot() });
}
function askPlace() {
  if (askView === 'models')
    return { view: 'models', thread, from: modelsFrom, word: wordWaiting, typed: $('modelSearch').value, top: askBody.scrollTop };
  if (askView === 'compose' && !thread) return null;
  return {
    view: askView,
    thread: askView === 'compose' ? thread : null,
    empty: askView === 'compose' && !indexed(thread),
    hold: readingHold(),
    from: mapFrom,
    search: [indexQuery, indexTurn, indexFor],
    top: askBody.scrollTop,
  };
}
const canReopenAsk = ({ view, thread: t, word: w, from }) =>
  !state.disabled && (view === 'models' ? !busy && (!!w || from?.view === 'map' || state.threads.includes(t)) : view === 'compose' ? state.threads.includes(t) : view === 'map' || state.threads.some(indexed) || !!state.map);
function reopenAsk(place) {
  if (place.view === 'models') {
    thread = place.thread;
    // A word without an answer leaves with its card. It is still waiting here.
    if (place.word && !state.threads.includes(place.word)) state.threads.push(place.word);
    wordWaiting = place.word;
    chooseModel(false, place);
  } else if (place.view === 'map') showMap(place.from, place);
  else if (place.view === 'index') showIndex(true, place);
  else {
    thread = place.thread;
    compose(false, place);
  }
}
// The line at the top of what is being read, whatever a new width does to the lines. An
// answer still being followed has no such line.
const readBlocks = (box) => [...box.querySelectorAll('.answer > *, .asked, .row, summary')].filter((x) => x.getClientRects().length);
function readingHold() {
  if (askView === 'compose' && following && busy?.thread === thread?.id) return null;
  const top = askBody.getBoundingClientRect().top,
    block = readBlocks(askBody).find((x) => x.getBoundingClientRect().bottom > top + 8),
    box = block?.closest('section') || askBody;
  return block ? { id: box.id, k: readBlocks(box).indexOf(block), y: block.getBoundingClientRect().top - top } : null;
}
function holdReading(held) {
  const box = held && $(held.id),
    block = box && readBlocks(box)[held.k];
  if (block) askBody.scrollTop += block.getBoundingClientRect().top - askBody.getBoundingClientRect().top - held.y;
  else if (askView === 'compose') showLatest();
}
function showAsk(mode, title, controls, place = null) {
  cancelCoverage();
  closeWord(false);
  marginTurn++;
  const opening = ask.hidden;
  if (opening) hidePanels();
  else {
    hideGlances();
    if (mode !== 'index') goneItems.clear();
  }
  ask.hidden = false;
  syncTools();
  ask.dataset.view = askView = mode;
  quiet(false);
  if (place) ask.classList.toggle('full', !!place.full);
  if (opening) {
    // Anything new starts beside the page.
    if (!place) {
      ask.classList.remove('full', 'wide');
      forgetSearch();
    }
    const p = thread && passageLines(thread);
    askHigh = !!p && p.top + p.bottom > innerHeight;
    $('askStatus').textContent = '';
  }
  const bar = $('askBar');
  bar.replaceChildren(title, ...controls);
  labelPage(ask);
  askBody.replaceChildren();
  $('askOutline').hidden = true;
  CSS.highlights?.delete('sought');
  $('composer').hidden = mode !== 'compose';
  syncSolid();
  fitAsk();
}
function moreMenu() {
  const d = node('details', '', 'more'),
    label = node('summary');
  label.append(icon('more'));
  label.title = 'More';
  label.setAttribute('aria-label', 'More');
  const save = button(thread.saved ? 'Remove from Saved' : 'Save question', () => {
    thread.saved = !thread.saved;
    persist();
    save.textContent = save.title = thread.saved ? 'Remove from Saved' : 'Save question';
    save.setAttribute('aria-label', save.title);
  });
  const list = node('div'),
    t = thread;
  // Near the foot of the window it opens upward. With too little room either way it scrolls.
  d.ontoggle = () => {
    list.className = list.style.maxHeight = '';
    if (!d.open) return;
    const own = label.getBoundingClientRect(),
      box = list.getBoundingClientRect(),
      below = innerHeight - 8 - box.top,
      above = own.top - 8;
    if (box.height > below && above > below) list.className = 'above';
    list.style.maxHeight = Math.floor(Math.max(box.height > below ? above : 0, below)) + 'px';
  };
  list.append(
    button(t.about ? 'Ask about the book' : 'Ask about this page', () => (t.about ? askAbout() : askHere(true))),
    save
  );
  if (!t.about) list.append(button('Show in book', () => showInBook(t.a, t.b)));
  if (canPrepare()) {
    const map = button(mapName(), () => showMap('compose'));
    map.id = 'mapItem';
    list.append(map);
  }
  list.append(
    button('Delete question', () => {
      dropQuestion(t);
      // Back to the search it was opened from, and to no other.
      if (t !== indexFor) forgetSearch();
      if (indexed(t) || state.threads.some(indexed)) showIndex(true);
      else closePanels();
    })
  );
  d.append(label, list);
  return d;
}
function askControl() {
  const b = pageControl(ask);
  b.id = 'askPage';
  return b;
}
function showInBook(a, b) {
  visit(a, b, { trail: 'ask ' + thread?.id });
}
// The start of an exchange goes to the top, so a long answer reads from its first line.
function showTurnTop(id) {
  const section = $(id);
  if (section) askBody.scrollTop += section.firstChild.getBoundingClientRect().top - askBody.getBoundingClientRect().top - 4;
}
// One folded exchange stays in sight above the latest, as a sign that there are more.
function showLatest() {
  const last = $(thread.turns.at(-1)?.id),
    above = last?.previousElementSibling;
  if (last) showTurnTop(above?.matches('.folded') ? above.id : last.id);
}
// Exchanges open above the latest one, and folded ones brought back from a long run.
const unfolded = new Set(),
  unhidden = new Set();
// An exchange found by searching, with the words to show in it.
let sought = null;
function showSought({ turn, words }) {
  showTurnTop(turn.id);
  const r = findIn($(turn.id).querySelector('.answer'), words) || findIn($(turn.id).querySelector('.asked'), words);
  if (!r) return;
  // The rest of a long question may hold them.
  if (r.startContainer.parentElement.closest('.asked.long')) $(turn.id).querySelector('.whole').click();
  drawHighlight('sought', [r]);
  const at = r.getBoundingClientRect(),
    v = askBody.getBoundingClientRect();
  if (at.bottom > v.bottom - 30) askBody.scrollTop += at.top - v.top - v.height / 3;
}
// The text as it reads, where bold can split a word and each block starts a new one.
function findIn(box, words) {
  const walk = document.createTreeWalker(box, NodeFilter.SHOW_TEXT),
    places = [];
  let text = '',
    block = null;
  while (walk.nextNode()) {
    const { currentNode: t } = walk,
      own = t.parentElement.closest('p,li,h4,td,th,pre,blockquote');
    for (let k = own === block ? 0 : -1; k < t.length; k++) {
      const c = k < 0 || /\s/.test(t.data[k]) ? ' ' : t.data[k];
      if (c === ' ' && (!text || text.endsWith(' '))) continue;
      text += c;
      places.push([t, Math.max(0, k)]);
    }
    block = own;
  }
  const found = findWords(text, words);
  if (!found) return null;
  const r = new Range(),
    [last, k] = places[found[1] - 1];
  r.setStart(...places[found[0]]);
  r.setEnd(last, k + 1);
  return r;
}
// The latest exchange is whole. The two before it and the first keep a line each, and a
// long run between them keeps one line in all.
function turnNodes(some) {
  const { turns } = thread,
    runs = [];
  for (const turn of some) {
    const k = turns.indexOf(turn),
      away = k > 0 && k < turns.length - 3 && !unfolded.has(turn.id) && !unhidden.has(turn.id);
    if (away && runs.at(-1)?.away) runs.at(-1).turns.push(turn);
    else runs.push({ away, turns: [turn] });
  }
  return runs.flatMap(({ away, turns: list }) => {
    if (!away || list.length < 2) return list.map((turn) => showTurn(turn));
    const b = button(list.length + ' follow-ups', () => {
      for (const turn of list) unhidden.add(turn.id);
      b.replaceWith(...turnNodes(list));
      drawOutline();
      fitAsk();
      $(list[0].id).querySelector('button').focus({ preventScroll: true });
    });
    b.className = 'run';
    b.turns = list;
    b.setAttribute('aria-expanded', false);
    b.append(icon('down'));
    return b;
  });
}
function foldTurn(turn, open) {
  if (open) unfolded.add(turn.id);
  else unfolded.delete(turn.id);
  const old = $(turn.id);
  // A folded exchange stays in the list, even in the middle of a long run.
  if (old) {
    unhidden.add(turn.id);
    old.replaceWith(showTurn(turn));
  } else {
    const run = [...askBody.querySelectorAll('.run')].find((b) => b.turns.includes(turn));
    run.replaceWith(...turnNodes(run.turns));
  }
  drawOutline();
  fitAsk();
}
// Beside a full-page discussion: its questions, and the headings of the open answers.
let outlineStops = [];
function drawOutline() {
  const box = $('askOutline'),
    { scrollTop } = box,
    held = box.contains(document.activeElement) && document.activeElement.dataset.stop;
  outlineStops = [];
  box.replaceChildren();
  if (thread)
    for (const turn of thread.turns) {
      const name = lookedUp(thread) === turn ? wordText(thread) : turn.question;
      const go = button(shorten(name.replace(/\s+/g, ' '), 90), () => {
        following = false;
        if (!$(turn.id)?.querySelector('.answer')) foldTurn(turn, true);
        showTurnTop(turn.id);
      });
      go.title = '';
      go.dataset.stop = turn.id;
      box.append(go);
      outlineStops.push([go, $(turn.id)]);
      for (const [k, h] of ($(turn.id)?.querySelectorAll('.answer h4') || []).entries()) {
        const b = button(h.textContent, () => {
          following = false;
          askBody.scrollTop += h.getBoundingClientRect().top - askBody.getBoundingClientRect().top - 12;
        });
        b.title = '';
        b.className = 'inner';
        b.dataset.stop = turn.id + ' ' + k;
        box.append(b);
        outlineStops.push([b, h]);
      }
    }
  box.hidden = outlineStops.length < 2;
  box.scrollTop = scrollTop;
  if (held) outlineStops.find(([b]) => b.dataset.stop === held)?.[0].focus({ preventScroll: true });
  markOutline();
}
// It follows the reading, and stays where the reader scrolled it in between.
function markOutline() {
  const box = $('askOutline');
  if (box.hidden || !ask.classList.contains('wide')) {
    box.dataset.at = '';
    return;
  }
  // A folded exchange isn't being read.
  const top = askBody.getBoundingClientRect().top + 110,
    now =
      outlineStops.findLast(([, el]) => el?.isConnected && !el.matches('.folded') && el.getBoundingClientRect().top <= top) ||
      outlineStops.find(([, el]) => el?.isConnected && !el.matches('.folded')) ||
      outlineStops[0];
  for (const stop of outlineStops) {
    if (stop === now) stop[0].setAttribute('aria-current', true);
    else stop[0].removeAttribute('aria-current');
  }
  if (box.dataset.at === now[0].dataset.stop) return;
  box.dataset.at = now[0].dataset.stop;
  const at = now[0].offsetTop;
  if (at < box.scrollTop || at + now[0].offsetHeight > box.scrollTop + box.clientHeight) box.scrollTop = at - box.clientHeight / 3;
}
function compose(focus = true, place = null) {
  if (resumeWord()) return;
  const others = state.threads.some((t) => t !== thread && indexed(t)) || thread.turns.length,
    title = marginTitle('Ask', others ? ['All questions', () => showIndex(true)] : null);
  if (others) title.id = 'allQuestions';
  showAsk('compose', title, [moreMenu(), askControl(), closeControl(leaveAsk)], place);
  if (thread.b) {
    const quote = node('blockquote', selectedSlices(thread).map(spaced).join(' ').replace(/\s+/g, ' ').trim().slice(0, 600));
    quote.id = 'askPassage';
    askBody.append(quote);
  }
  askBody.append(...turnNodes(thread.turns));
  drawComposer();
  fitAsk();
  drawOutline();
  const found = sought;
  sought = null;
  if (found && thread.turns.includes(found.turn)) showSought(found);
  else if (place) holdReading(place.hold);
  else showLatest();
  if (focus) handKeyboard(question);
}
// The limit is UTF-8 bytes, so accents, CJK and emoji use it up faster than a
// character count suggests. Report size. Never understate what is over, or
// overstate what is left.
function draftLimit(text) {
  const left = questionLimit - length8(text),
    kb = (n) => (n / 1024).toFixed(1) + ' KB';
  if (left < 0)
    return 'Too long to send: ' + kb(Math.ceil(-left / 102.4) * 102.4) + ' over the 8 KB limit. The whole draft is kept.';
  if (left >= 820) return '';
  return left < 103 ? 'Almost at the 8 KB limit.' : kb(Math.floor(left / 102.4) * 102.4) + ' left of 8 KB.';
}
function drawComposer() {
  if (!thread) return;
  const here = busy?.thread === thread.id;
  if (fieldThread !== thread) {
    keepCaret();
    fieldThread = thread;
    question.value = '';
  }
  if (question.value !== thread.draft) {
    question.value = thread.draft;
    const place = fieldPlaces.get(thread) || [thread.draft.length, thread.draft.length, 0];
    question.setSelectionRange(place[0], place[1]);
  }
  question.placeholder = thread.turns.length
    ? 'Ask a follow-up…'
    : thread.b
      ? 'Ask about this passage…'
      : thread.about
        ? 'Ask about the book…'
        : 'Ask about this page or the book…';
  question.setAttribute('aria-label', question.placeholder);
  const recipient = button(provider || 'Choose a model', () => chooseModel());
  recipient.replaceChildren(node('span', bookModel.name || 'Choose a model'), icon('down'));
  recipient.id = 'modelChoice';
  // The main button already asks for the first choice.
  recipient.hidden = !provider;
  recipient.disabled = !!busy;
  recipient.title = provider;
  recipient.setAttribute('aria-label', provider ? 'Change model, ' + provider : 'Choose a model');
  $('askRoute').replaceChildren(recipient, spoilerChoice());
  $('askError').textContent = '';
  const action = $('submitQuestion'),
    asked = busy?.id;
  action.textContent = here ? 'Stop' : !provider ? 'Choose model' : 'Send';
  action.title = here ? 'Stop' : action.textContent + ' · ⌘↩';
  action.onclick = (e) => {
    // The second click of a double-click lands on Stop. It was meant for Send.
    if (here && e.detail > 1) return;
    if (!here) {
      sendQuestion();
      return;
    }
    if (busy?.id === asked) stopQuestion();
    compose();
  };
  drawDraft();
}
// Everything that changes with each keystroke.
function drawDraft() {
  const text = thread.draft.trim(),
    here = busy?.thread === thread.id;
  const limit = text ? draftLimit(text) : '';
  if ($('askLimit').textContent !== limit) $('askLimit').textContent = limit;
  const over = length8(text) > questionLimit;
  $('askLimit').classList.toggle('over', over);
  $('submitQuestion').disabled = !here && (!!busy || (!!provider && (!text || over)));
}
function installComposer() {
  paths.more = 'M5 12h.1M12 12h.1M19 12h.1';
  for (const type of ['wheel', 'pointerdown', 'keydown'])
    askBody.addEventListener(type, () => (following = false), { passive: true });
  askBody.addEventListener('scroll', markOutline, { passive: true });
  question.addEventListener('input', () => {
    thread.draft = question.value;
    $('askError').textContent = '';
    drawDraft();
    fitAsk();
    if (question.selectionEnd === question.value.length) showCaret();
    keepCaret();
    saveDraft();
  });
  for (const type of ['keyup', 'pointerup', 'blur']) question.addEventListener(type, keepCaret);
  question.addEventListener('paste', (e) => {
    const text = e.clipboardData?.getData('text/plain') || '',
      length = question.value.length - (question.selectionEnd - question.selectionStart) + text.length;
    if (length <= question.maxLength) return;
    // A cut-off paste looks complete. Leave the draft alone instead.
    e.preventDefault();
    $('askError').textContent = 'That text is too long for a question. Nothing was pasted.';
    fitAsk();
  });
  // Return always starts a new line. Only Command Return submits.
  ask.addEventListener('keydown', (e) => {
    if (
      e.key === 'Enter' &&
      e.metaKey &&
      !(e.shiftKey || e.altKey || e.ctrlKey) &&
      e.target === question
    ) {
      // WebKit reports the Return that confirms an IME choice as key code 229.
      if (e.isComposing || e.keyCode === 229) return;
      e.preventDefault();
      if (!e.repeat && thread.draft.trim()) sendQuestion();
      return;
    }
    const open = ask.querySelector('details.more[open]');
    if (e.key !== 'Escape' || e.isComposing || !open) return;
    e.stopPropagation();
    e.preventDefault();
    open.open = false;
    open.querySelector('summary').focus();
  });
  ask.addEventListener('click', (e) => {
    const open = ask.querySelector('details.more[open]');
    if (open && !open.querySelector('summary').contains(e.target)) open.open = false;
  });
  window.addEventListener('resize', () => {
    fitAsk();
    showCaret();
  });
  new MutationObserver(() => {
    if (!ask.hidden) return;
    CSS.highlights?.delete('sought');
    syncSolid();
    $('spoilers').hidePopover();
    dropWaiting();
  }).observe(ask, { attributeFilter: ['hidden'] });
}
// A new width moves the line being written. Keep it in view.
function showCaret() {
  if (ask.hidden || askView !== 'compose') return;
  const { scrollHeight: all, clientHeight: shown, selectionEnd: at, value } = question,
    y = at === value.length ? all : (at / value.length) * all;
  if (y < question.scrollTop + 30 || y > question.scrollTop + shown - 30)
    question.scrollTop = at === value.length ? all : y - shown / 2;
}
// Grow with the draft. Dock beside the book when its column can slide clear,
// otherwise use a sheet on the side away from the passage. The sheet stops short
// of the passage until a longer draft needs the room, then quotes it instead.
function fitAsk() {
  if (ask.hidden) return;
  if ($('spoilers').matches(':popover-open')) queueMicrotask(placeSpoilers);
  dock();
  const full = ask.classList.contains('full'),
    docked = ask.classList.contains('docked'),
    passage = askView !== 'index' && thread && passageLines(thread),
    head = document.querySelector('header').offsetHeight,
    edge = 12,
    top = 60,
    bottom = docked ? edge : innerHeight - view.getBoundingClientRect().bottom + 8,
    room = innerHeight - top - bottom;
  ask.classList.toggle('high', !docked && !full && askHigh);
  const beside = !passage
    ? 0
    : docked
      ? room
      : full
        ? 0
        : askHigh
          ? passage.top - top - 10
          : innerHeight - bottom - passage.bottom - 10;
  const size = (limit, quoted) => {
    const quote = $('askPassage');
    if (quote) quote.hidden = !quoted;
    ask.style.maxHeight = limit + 'px';
    ask.style.height = '';
    if (askView !== 'compose') return askBody.scrollHeight <= askBody.clientHeight + 1;
    question.style.height = 'auto';
    const natural = question.scrollHeight + question.offsetHeight - question.clientHeight,
      fixed = ask.offsetHeight - askBody.offsetHeight - question.offsetHeight,
      keep = Math.min(askBody.scrollHeight, thread.turns.length ? limit * 0.34 : 120),
      most = Math.max(44, limit - fixed - keep);
    question.style.height = (full && !thread.turns.length ? most : Math.min(natural, most)) + 'px';
    return natural <= most && askBody.scrollHeight <= askBody.clientHeight + 1;
  };
  const read = askBody.scrollTop,
    written = question.scrollTop;
  // The margins of a full page hold the outline and the quotations when there is room.
  const column = full ? $('askFoot').offsetWidth || askBody.clientWidth : 0;
  ask.classList.toggle('wide', full && askView === 'compose' && innerWidth - column >= 580);
  // Only a question not yet asked sits at its line. Anything longer takes the margin's height.
  const tall = docked && (askView !== 'compose' || thread.turns.length > 0);
  ask.classList.toggle('tall', tall);
  // A full page lies inside the line around its sheet.
  const sheet = innerHeight - head - edge - 2;
  if (full) size(sheet, !beside);
  else if (docked) size(room, !beside);
  else if (!beside || !size(Math.min(room, beside), false))
    size(Math.min(room, Math.max(innerHeight * 0.78, 300)), true);
  if (full) ask.style.height = sheet + 'px';
  else if (tall) ask.style.height = room + 'px';
  // The search field stays put while the list under it grows and shrinks.
  else if (askView === 'index' && !docked) ask.style.height = ask.style.maxHeight;
  askBody.scrollTop = read;
  question.scrollTop = written;
  markOutline();
  ask.style.top = docked
    ? Math.max(top, Math.min(innerHeight - bottom - ask.offsetHeight, !tall && passage ? passage.top - 50 : top)) + 'px'
    : '';
  // An open menu goes where there is room now.
  ask.querySelector('details.more[open]')?.ontoggle();
}
// Answers use a little Markdown. Everything becomes text in a known element, so
// nothing a model writes can turn into markup.
function inline(el, text) {
  for (const part of text.split(/(`[^`\n]+`|\*\*[^*\n]+\*\*|\*[^*\s](?:[^*\n]*[^*\s])?\*|\[[^\]\n]+\]\([^)\s]+\))/)) {
    const [, name, mark, n] =
      (/^`.+`$/.test(part) && [0, 'code', part, 1]) ||
      (/^\*\*.+\*\*$/.test(part) && [0, 'strong', part, 2]) ||
      (/^\*.+\*$/.test(part) && [0, 'em', part, 1]) ||
      [];
    // A link keeps its words. Nothing in an answer leads out of the book.
    el.append(name ? node(name, mark.slice(n, -n)) : part.replace(/^\[([^\]\n]+)\]\([^)\s]+\)$/, '$1'));
  }
  return el;
}
const fenced = /^\s*(`{3,}|~{3,})/;
// Blank lines divide an answer, except inside a code block.
function partsOf(text) {
  const parts = [];
  let part = [],
    fence = '';
  const end = () => {
    if (part.length) parts.push(part.join('\n'));
    part = [];
  };
  for (const line of text.split('\n')) {
    const mark = line.match(fenced)?.[1];
    if (!line.trim() && !fence) {
      end();
      continue;
    }
    part.push(line);
    if (mark && !fence) fence = mark;
    else if (mark && line.trim().startsWith(fence)) fence = '';
  }
  end();
  return parts;
}
function drawTable(rows) {
  const table = node('table'),
    cells = (row) => row.trim().replace(/^\||\|$/g, '').split(/(?<!\\)\|/);
  for (const [k, row] of rows.entries()) {
    if (k === 1) continue;
    const tr = node('tr');
    for (const cell of cells(row)) tr.append(inline(node(k ? 'td' : 'th'), cell.trim().replace(/\\\|/g, '|')));
    table.append(tr);
  }
  const box = node('div', '', 'table');
  box.append(table);
  return box;
}
function drawPart(text) {
  const part = node('div'),
    lines = text.split('\n');
  let lists = [],
    plain = [];
  const rest = () => {
    if (plain.length) part.append(inline(node('p'), plain.join('\n')));
    plain = [];
  };
  // The lines from k on that pass a test.
  const run = (k, test) => {
    let n = k;
    while (n < lines.length && test(lines[n])) n++;
    return lines.slice(k, n);
  };
  for (let k = 0; k < lines.length; k++) {
    const line = lines[k],
      heading = line.match(/^ {0,3}#{1,6} +(.+?)[ #]*$/),
      item = line.match(/^(\s*)(?:[-*•]|(\d{1,3})[.)]) +(.+)$/),
      fence = line.match(fenced)?.[1],
      rule = /^\s*([-*_])(?:\s*\1){2,}\s*$/.test(line);
    if (!item && !rule && lists.length && /^\s{2,}\S/.test(line)) {
      inline(lists.at(-1).list.lastChild, '\n' + line.trim());
      continue;
    }
    if (!item || rule) lists = [];
    if (fence) {
      rest();
      const code = run(k + 1, (x) => !x.trim().startsWith(fence));
      part.append(node('pre', code.join('\n')));
      k += code.length + 1;
    } else if (rule) rest();
    else if (heading) {
      rest();
      part.append(inline(node('h4'), heading[1].replace(/\*\*/g, '')));
    } else if (item) {
      rest();
      const [, { length: depth }, number, words] = item,
        kind = number ? 'OL' : 'UL';
      while (lists.length > 1 && depth < lists.at(-1).depth) lists.pop();
      const top = lists.at(-1);
      if (!top || depth > top.depth + 1 || top.list.nodeName !== kind) {
        const list = node(kind.toLowerCase()),
          inner = top && depth > top.depth + 1;
        if (number) list.start = +number;
        if (top && !inner) lists.pop();
        (inner ? top.list.lastChild : lists.at(-1)?.list.lastChild || part).append(list);
        lists.push({ list, depth });
      }
      lists.at(-1).list.append(inline(node('li'), words));
    } else if (/^\s*>/.test(line)) {
      rest();
      const quoted = run(k, (x) => /^\s*>/.test(x));
      part.append(inline(node('blockquote'), quoted.map((x) => x.replace(/^\s*> ?/, '')).join('\n').trim()));
      k += quoted.length - 1;
    } else if (/^\s*\|.*\|\s*$/.test(line) && /^\s*\|[\s|:-]+\|\s*$/.test(lines[k + 1] || '')) {
      rest();
      const rows = run(k, (x) => /^\s*\|/.test(x));
      part.append(drawTable(rows));
      k += rows.length - 1;
    } else if (line.trim()) plain.push(line);
  }
  rest();
  return part;
}
// Only what changed is drawn again, so a selection in an earlier paragraph
// survives while the rest arrives.
function drawAnswer(box, text) {
  const parts = partsOf(text);
  let k = 0;
  while (k < parts.length && box.children[k]?.source === parts[k]) k++;
  while (box.children.length > k) box.lastChild.remove();
  for (; k < parts.length; k++) box.append(Object.assign(drawPart(parts[k]), { source: parts[k] }));
  box.hidden = !parts.length;
  return box;
}
const troubles = (turn) =>
  ({
    unsupported: 'No answer came back.',
    interrupted: 'Stopped.',
    unavailable: turn.answer ? 'The model stopped before it finished.' : 'The model didn’t answer.',
    setup: 'Sign in to this agent again, or choose another model.',
    unsaved: 'Couldn’t save, so nothing was sent.',
  })[turn.status];
function showTurn(turn) {
  const section = node('section');
  section.id = turn.id;
  const latest = turn === thread.turns.at(-1),
    name = lookedUp(thread) === turn ? 'Define “' + wordText(thread) + '”' : turn.question;
  if (!latest && !unfolded.has(turn.id)) {
    const row = listRow(name, '', () => {
      foldTurn(turn, true);
      $(turn.id).querySelector('.fold').focus({ preventScroll: true });
    });
    row.firstChild.classList.add('asked');
    row.append(node('span', gist(turn), 'gist'));
    row.setAttribute('aria-expanded', false);
    section.className = 'folded';
    section.append(row);
    return section;
  }
  const asked = node('p', name, 'asked');
  asked.title = new Date(turn.date).toLocaleString();
  section.append(asked);
  if (turn.question.includes('\n') || turn.question.length > 160) {
    asked.classList.add('long');
    const more = button('Show full question', () => {
      more.textContent = asked.classList.toggle('long') ? 'Show full question' : 'Show less';
      more.setAttribute('aria-label', more.textContent);
      more.title = '';
    });
    more.className = 'whole';
    section.append(more);
  }
  if (!latest) {
    const fold = button(
      'Fold',
      () => {
        foldTurn(turn, false);
        $(turn.id).querySelector('.row').focus({ preventScroll: true });
      },
      'down'
    );
    fold.className = 'fold';
    fold.setAttribute('aria-expanded', true);
    section.append(fold);
  }
  section.append(drawAnswer(node('div', '', 'answer'), turn.answer || ''));
  if (turn.status === 'verified') {
    if (turn.unknown?.length)
      section.append(
        node('p', 'Not in this much of the book: ' + turn.unknown.join(', ') + '. The model may be relying on memory.', 'error')
      );
    const sources = node('div', '', 'sources'),
      { pages = [] } = turn;
    if (turn.sources.length || pages.length) section.append(sources);
    for (const src of turn.sources) {
      // A quotation can run from a heading into its text. Keep them apart.
      const words = spaced([src.a.i, offsetOf(src.a), offsetOf(src.b)]).replace(/\s+/g, ' ');
      const row = listRow(words, '', () => showInBook(src.a, src.b));
      row.firstChild.classList.add('quoted');
      row.spot = src.a;
      row.setAttribute('aria-label', 'Show in book: ' + words);
      sources.append(row);
    }
    for (const { title, url } of pages) {
      // Some agents only give the site's name for a title.
      const site = title === webHost(url) ? '' : webHost(url),
        row = listRow(title, site, () => send('browse', url));
      row.setAttribute('aria-label', 'Open in your browser: ' + title + (site && ', ' + site));
      row.title = url;
      sources.append(row);
    }
  } else {
    const note = node(
      'p',
      turn.status === 'sending'
        ? waiting(turn)
        : troubles(turn),
      'error'
    );
    note.hidden = !note.textContent;
    section.append(note);
    if (turn.status !== 'sending')
      section.append(
        button('Try again', () => {
          if (busy) {
            askError('Still answering another question.');
            return;
          }
          thread.turns = thread.turns.filter((t) => t !== turn);
          sendQuestion(turn.question);
          if (!busy) {
            thread.turns.push(turn);
            const { textContent } = $('askError');
            compose();
            if (textContent) askError(textContent);
          }
        })
      );
  }
  if (turn.status === 'sending') return section;
  const shared = node('details', '', 'shared');
  shared.append(node('summary', 'What was shared'), node('small', turn.provider));
  // Long threads hold many of these. Read the passages only when one opens.
  shared.addEventListener(
    'toggle',
    () => {
      const n = turn.history.length;
      if (n) shared.append(node('small', n === 1 ? 'One earlier exchange' : n + ' earlier exchanges', 'aside'));
      // Questions go as a list. The model may then ask for a few of the answers.
      const { asked = 0, recalled = [] } = turn;
      if (asked) shared.append(node('small', asked === 1 ? 'One other question you asked' : 'A list of ' + asked + ' other questions you asked', 'aside'));
      const { words = 0 } = turn;
      if (words) shared.append(node('small', words === 1 ? 'One word you looked up' : 'A list of ' + words + ' words you looked up', 'aside'));
      const { map = 0 } = turn;
      if (map) shared.append(node('small', map === 1 ? 'The summary of one part of the book' : 'Summaries of ' + map + ' parts of the book', 'aside'));
      if (recalled.length)
        shared.append(node('small', recalled.length === 1 ? 'One earlier answer' : recalled.length + ' earlier answers', 'aside'));
      // The words are the model's own. While spoilers are avoided, they could name something still ahead.
      if (turn.searches)
        shared.append(
          node('small', 'Searched the book' + (turn.mode === 'whole' ? ' for ' + turn.searches.join(' · ') : ''), 'aside')
        );
      if (turn.web) shared.append(node('small', 'Searched the web for ' + turn.web.join(' · '), 'aside'));
      for (const x of turn.excerpts) shared.append(node('blockquote', spaced(x.range).trim()));
    },
    { once: true }
  );
  section.append(shared);
  return section;
}
