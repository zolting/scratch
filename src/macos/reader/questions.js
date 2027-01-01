// The provider sees only the final serialized message. Coordinates, catalog,
// notes, paths, and hidden context stay in the reader.
let exceptionThread = null;
let provider = '',
  thread = null,
  busy = null,
  review = null,
  scopeUndo = null;
const ask = $('ask'),
  askBody = $('askBody'),
  question = $('question'),
  questionLimit = 8192;
// One field serves every draft, so the caret, undo and paragraphs survive a
// trip through review, models, scope or reading.
let askView = '',
  askHigh = false,
  fieldThread = null;
const fieldPlaces = new WeakMap();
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
    review = null;
    persist();
  }
  if (!ask.hidden && $('modelSearch')) compose();
  else if (askView === 'compose') drawComposer();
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
function chooseModel(refresh = false) {
  if (busy || state.disabled || readOnly) return;
  if ((!catalogs || refresh) && !loadingModels) {
    catalogs = null;
    loadingModels = true;
    send('models');
  }
  const search = node('input'),
    results = node('div');
  showAsk('models', 'Choose a model', [
    button('Refresh', () => chooseModel(true)),
    button('Back to question', () => compose(), 'back'),
  ]);
  search.id = 'modelSearch';
  search.type = 'search';
  search.placeholder = 'Search models or providers';
  search.setAttribute('aria-label', search.placeholder);
  results.className = 'models';
  const choices = () => Array.from(results.querySelectorAll('button'));
  const offer = (m, detail) => {
    const b = button(m.name, () => send('selectModel', { provider: m.provider, model: m.model }));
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
          : 'Install and sign in to an agent supported by Scratch, then refresh.';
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
    node(
      'p',
      'Used for every book until you change it. Sending shares your question, excerpts and included exchanges with the provider.'
    ),
    search,
    results
  );
  search.oninput();
  search.focus();
}
function setupQuestions(model, disabled, models) {
  state.disabled = !!disabled;
  quickModels = models || [];
  useModel(readOnly ? null : model);
  $('clearThreads').disabled = $('forget').disabled = readOnly;
  state.threads ??= [];
  state.generation ??= 0;
  for (const t of state.threads)
    for (const turn of t.turns) if (turn.status === 'sending') turn.status = 'interrupted';
  $('forget').onclick = () =>
    confirmData(
      'Remove the saved position, notes, citation links and conversations? The original EPUB and copied text will stay.',
      () => {
        stopQuestion();
        send('forget');
      }
    );
  $('clearThreads').onclick = () =>
    confirmData('Permanently delete all questions and answers for this edition?', () => {
      stopQuestion();
      thread = review = null;
      state.threads = [];
      state.generation++;
      persist();
      closePanels();
    });
  if (readOnly) return;
  paths.ask = 'M3 4h18v13H10l-5 4v-4H3zM8 10h.1M12 10h.1M16 10h.1';
  const launch = tool('Ask about this book', () => askHere(), 'ask');
  tailButton('ask', 'Ask', () => askHere(), 'Meta+J');
  const enabled = () => {
    launch.hidden = !!state.disabled;
    $('disableAsk').textContent = state.disabled ? 'Enable Ask' : 'Disable Ask';
    moveTail();
  };
  setDisabled = (value) => {
    stopQuestion();
    review = null;
    exceptionThread = null;
    state.generation++;
    // Agents still being asked were stopped. Ask them all again next time.
    if (value && loadingModels) {
      loadingModels = false;
      catalogs = null;
    }
    state.disabled = value;
    enabled();
    persist();
    if (value && !ask.hidden) closePanels();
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
    button('Cancel', () => box.replaceChildren()),
    button('Delete', action)
  );
}
function threads() {
  review = null;
  const input = node('input'),
    list = node('div');
  let saved = false;
  showAsk('threads', 'Questions', [
    ...(thread ? [button('Back to question', () => compose(), 'back')] : []),
    button('Close', leaveAsk, 'close'),
  ]);
  input.placeholder = 'Search questions';
  input.type = 'search';
  const filter = button('Saved', () => {
    saved = !saved;
    filter.setAttribute('aria-pressed', saved);
    draw();
  });
  function draw() {
    list.replaceChildren();
    for (const t of [...state.threads].sort((x, y) => x.a.i - y.a.i || x.a.byte - y.a.byte)) {
      const questions = [...t.turns.map((x) => x.question), t.draft].filter(Boolean);
      if (
        !questions.length ||
        (saved && !t.saved) ||
        !questions.some((q) => q.toLowerCase().includes(input.value.toLowerCase()))
      )
        continue;
      const found = questions.find((q) => q.toLowerCase().includes(input.value.toLowerCase())),
        from = Math.max(0, found.toLowerCase().indexOf(input.value.toLowerCase()) - 60);
      const match = found.length > 180 ? (from ? '…' : '') + found.slice(from, from + 180) + '…' : found;
      const when = t.turns.length ? ' · ' + new Date(t.turns.at(-1).date).toLocaleDateString() : ' · Draft';
      list.append(
        listRow(match, chapters[t.a.i].title + when + (t.saved ? ' · Saved' : ''), () => {
          thread = t;
          exceptionThread = null;
          compose();
        })
      );
      const remove = button('Delete thread…', () => {
        remove.replaceWith(
          button('Confirm deletion', () => {
            if (busy?.thread === t.id) stopQuestion();
            state.threads = state.threads.filter((x) => x !== t);
            if (thread === t) thread = null;
            persist();
            draw();
          })
        );
      });
      list.append(remove);
    }
    if (!list.children.length) list.append(node('p', 'No matching questions.'));
  }
  input.oninput = draw;
  input.setAttribute('aria-label', input.placeholder);
  askBody.replaceChildren(
    input,
    filter,
    button('Ask from here', () => askHere(true)),
    list
  );
  input.focus();
  draw();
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
  return !ask.hidden || busy?.thread === thread.id || (thread.b ? !!passageLines(thread) : same(thread.a, active));
}
function askHere(fresh = false) {
  if (readOnly || state.disabled) return;
  const s = selection(),
    a = s?.a || active;
  if (!fresh && resumable(s)) {
    compose();
    return;
  }
  state.threads = state.threads.filter((t) => t.draft || t.turns.length || t.saved);
  const matching = state.threads.filter((t) => same(t.a, a) && ((!s && !t.b) || same(s?.b, t.b))).reverse();
  thread = !fresh && (matching.find((t) => t.draft) || matching[0]);
  if (!thread) {
    thread = { id: newID(), a, b: s?.b, draft: '', turns: [] };
    state.threads.push(thread);
  }
  exceptionThread = s ? thread.id : null;
  getSelection().removeAllRanges();
  compose();
}
// Put an unanswered question's passage back in hand. The draft stays with it.
function leaveAsk() {
  const t = thread;
  closePanels();
  if (t?.b && (t.draft || !t.turns.length) && passageLines(t)) selectedRange(t);
}
function selectedSlices(t) {
  const list = [];
  if (!t.b || !interval(t.a, t.b)) return list;
  for (let i = t.a.i; i <= t.b.i; i++) {
    const a = i === t.a.i ? offsetOf(t.a) : 0,
      b = i === t.b.i ? offsetOf(t.b) : chapters[i].text.length;
    if (a < b) list.push([i, a, b]);
  }
  return list;
}
function extract([i, a, b]) {
  return chapters[i].text.slice(a, b);
}
function terms(s) {
  return new Set(s.toLowerCase().match(/[\p{L}\p{N}]{2,}/gu) || []);
}
function covered(range) {
  return state.coverage.some(([i, a, b]) => i === range[0] && a <= range[1] && b >= range[2]);
}
function outgoing(f) {
  return JSON.stringify({
    question: f.question,
    history: f.history,
    excerpts: f.excerpts.map(({ id, text }) => ({ id, text })),
  });
}
function eligible(turn) {
  if (turn.exception || (!state.whole && !turn.excerpts.every((x) => covered(x.range)))) return false;
  return (
    turn.status === 'verified' &&
    turn.route === modelKey() &&
    turn.generation === state.generation &&
    turn.mode !== 'selection'
  );
}
function freeze(t, mode) {
  const question = t.draft.trim();
  if (!question) throw Error('Write a question first.');
  if (length8(question) > questionLimit) throw Error(draftLimit(question));
  const selected = selectedSlices(t).filter(
    (range) => mode === 'selection' || mode === 'whole' || exceptionThread === t.id || covered(range)
  );
  if (mode === 'selection' && !selected.length) throw Error('Select a passage first.');
  const pinned = selected.map((range) => ({ range, text: extract(range) }));
  let bytes = pinned.reduce((n, x) => n + length8(x.text), 0);
  if (bytes > 16384 || pinned.length > 6) throw Error('Select a shorter passage. Nothing has been sent.');
  const list = pinned.slice(),
    history = [];
  if (mode !== 'selection') {
    let used = 0;
    for (const turn of t.turns.slice().reverse()) {
      if (!eligible(turn)) continue;
      const pair = { question: turn.question, answer: turn.answer };
      used += length8(JSON.stringify(pair));
      if (used > 8192 || history.length === 4) break;
      history.unshift(pair);
    }
    const anchorOffset = offsetOf(t.a);
    const words = terms(question + ' ' + history.map((h) => h.question).join(' '));
    const ranges = mode === 'whole' ? chapters.map((c, i) => [i, 0, c.text.length]) : state.coverage;
    const candidates = [];
    for (const [i, lo, hi] of ranges) {
      // Clip before tokenization. Never score text outside an eligible range.
      const chunk = extract([i, lo, hi]);
      for (const m of chunk.matchAll(/[^.!?\n]{1,480}[.!?\n]?|[.!?]/gu)) {
        const text = m[0],
          start = lo + m.index,
          end = start + text.length;
        if (!text.trim() || selected.some(([j, a, b]) => i === j && a < end && start < b)) continue;
        const focal = i === t.a.i && start <= anchorOffset && end > anchorOffset;
        let score = focal ? 2 : 0;
        for (const w of terms(text)) if (words.has(w)) score += 1;
        if (!score || text.trim().length < 4) continue;
        candidates.push({ range: [i, start, end], text, score });
        candidates.sort((x, y) => y.score - x.score);
        if (candidates.length > 12) candidates.pop();
      }
    }
    for (const c of candidates) {
      if (list.length === 6) break;
      if (list.some((x) => x.text === c.text) || bytes + length8(c.text) > 16384) continue;
      bytes += length8(c.text);
      list.push(c);
    }
  }
  if (!list.length) throw Error('No matching passages in this scope. Select text or read a little further.');
  const excerpts = list.map(({ text, range }) => ({ id: newID(), text, range }));
  return {
    question,
    excerpts,
    history,
    mode,
    provider,
    route: modelKey(),
    generation: state.generation,
    thread: t.id,
  };
}
function seal(f) {
  if (
    f.thread !== thread.id ||
    f.route !== modelKey() ||
    f.generation !== state.generation ||
    thread.draft.trim() !== f.question
  )
    throw Error('This review is out of date. Review again.');
  if (!f.excerpts.length) throw Error('Keep at least one excerpt.');
  const wire = outgoing(f);
  if (length8(wire) > 65536) throw Error('This message is too long. Shorten the question or selection.');
  return wire;
}
function verify(turn, result) {
  if (
    !result ||
    typeof result.answer !== 'string' ||
    !result.answer.trim() ||
    /["“”‘’«»\[\]]|\b(?:chapter|page|section|paragraph)\s*\d/i.test(result.answer) ||
    !Array.isArray(result.sources) ||
    !result.sources.length ||
    result.sources.length > 6 ||
    length8(JSON.stringify(result)) > 65536
  )
    return false;
  const sources = [];
  for (const src of result.sources) {
    const item = turn.excerpts.find((e) => e.id === src?.id);
    if (
      !item ||
      typeof src.quote !== 'string' ||
      src.quote.trim().length < 4 ||
      !/[\p{L}\p{N}]/u.test(src.quote) ||
      /[\uD800-\uDFFF]/u.test(src.quote) ||
      sources.some((x) => x.quote === src.quote)
    )
      return false;
    const off = item.text.indexOf(src.quote);
    if (off < 0) return false;
    const [i, a] = item.range;
    sources.push({ quote: src.quote, a: point(i, a + off), b: point(i, a + off + src.quote.length) });
  }
  turn.answer = result.answer;
  turn.sources = sources;
  return true;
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
  if (ask.hidden) return;
  if (askView === 'compose' && thread?.id === turn.thread) {
    const old = $(turn.id);
    if (old) {
      old.replaceWith(showTurn(turn));
      $('askStatus').textContent = turn.status === 'verified' ? 'Answer ready' : 'No answer';
    }
  }
  drawComposer();
  fitAsk();
}
function stopQuestion() {
  if (!busy) return;
  busy.status = 'interrupted';
  busy = null;
  send('stop');
  persist();
}
function invalidate() {
  stopQuestion();
  exceptionThread = null;
  state.generation++;
  review = null;
  persist();
  compose();
}
function hasGaps() {
  let i = 0,
    x = 0;
  for (const [j, a, b] of state.coverage) {
    while (i < j && x === chapters[i].text.length) {
      i++;
      x = 0;
    }
    if (j !== i || x !== a) return true;
    x = b;
  }
  return false;
}
function scopeMenu() {
  const d = node('details');
  d.id = 'askScope';
  const label = node(
    'summary',
    state.whole ? 'Whole book · spoilers possible' : hasGaps() ? 'Pages visited' : 'Read so far'
  );
  label.append(icon('down'));
  d.append(label);
  d.ontoggle = fitAsk;
  d.append(
    node(
      'p',
      'Only relevant excerpts from settled reading pages and this selection are included. Jumps alone add nothing.'
    )
  );
  d.append(
    button(state.whole ? 'Use pages visited' : 'Include whole book · may spoil later chapters', () => {
      state.whole = !state.whole;
      invalidate();
    })
  );
  d.append(
    button('Mark read through ' + chapters[active.i].title, () => {
      scopeUndo = state.coverage;
      state.whole = false;
      const visible = visibleText().at(-1),
        last = visible?.[0] ?? active.i,
        end = visible?.[2] ?? offsetOf(active);
      state.coverage = mergeRanges([
        ...state.coverage,
        ...chapters
          .slice(0, last + 1)
          .map((c, i) => [i, 0, i === last ? end : c.text.length])
          .filter((x) => x[2]),
      ]);
      invalidate();
    }),
    button('Reset pages visited', () => {
      scopeUndo = state.coverage;
      state.whole = false;
      state.coverage = [];
      invalidate();
    })
  );
  if (thread.b) d.append(button('Send the selection only…', () => reviewQuestion('selection')));
  if (scopeUndo)
    d.append(
      button('Undo coverage change', () => {
        state.coverage = scopeUndo;
        scopeUndo = null;
        invalidate();
      })
    );
  return d;
}
function sendQuestion() {
  if (!thread || state.disabled || readOnly) return;
  if (busy) {
    $('askError').textContent = 'Still answering. Your draft is kept.';
    return;
  }
  if (!provider) {
    chooseModel();
    return;
  }
  if (!review && thread.reviewed) {
    reviewQuestion(thread.reviewMode === 'selection' ? 'selection' : state.whole ? 'whole' : 'visited');
    return;
  }
  try {
    const f = review || freeze(thread, state.whole ? 'whole' : 'visited'),
      wire = seal(f);
    if (length8(JSON.stringify(state.threads)) + length8(wire) > 4194304)
      throw Error('Conversation storage is full. Delete an older conversation to continue.');
    const turn = {
      ...f,
      id: newID(),
      date: Date.now(),
      status: 'sending',
      exception: f.mode !== 'whole' && f.excerpts.some((x) => !covered(x.range)),
    };
    exceptionThread = null;
    thread.reviewed = false;
    delete thread.reviewMode;
    delete thread.removed;
    delete thread.omitHistory;
    busy = turn;
    thread.turns.push(turn);
    thread.draft = '';
    review = null;
    rememberModel();
    send('ask', { id: turn.id, wire, model: bookModel, state: snapshot() });
    compose();
    $(turn.id)?.scrollIntoView({ block: 'start' });
  } catch (err) {
    $('askError').textContent = err.message;
    fitAsk();
  }
}
function reviewQuestion(mode) {
  if (busy) {
    $('askError').textContent = 'Still answering. Your draft is kept.';
    return;
  }
  if (!provider) {
    chooseModel();
    return;
  }
  try {
    review = freeze(thread, mode);
    thread.reviewed = true;
    thread.reviewMode = mode;
    review.excerpts = review.excerpts.filter(
      (x) => !thread.removed?.some(([i, a, b]) => x.range[0] === i && x.range[1] < b && x.range[2] > a)
    );
    if (thread.omitHistory) review.history = [];
    persist();
    compose(false, true);
  } catch (err) {
    $('askError').textContent = err.message;
    fitAsk();
  }
}
function showAsk(mode, title, controls) {
  cancelCoverage();
  const opening = ask.hidden;
  for (const n of document.querySelectorAll('.panel')) n.hidden = n !== ask;
  ask.hidden = false;
  ask.dataset.view = askView = mode;
  quiet(false);
  if (opening) {
    const p = thread && passageLines(thread);
    askHigh = !!p && p.top + p.bottom > innerHeight;
    $('askStatus').textContent = '';
  }
  const bar = $('askBar');
  bar.replaceChildren(node('h2', title), ...controls);
  askBody.replaceChildren();
  $('composer').hidden = mode === 'models' || mode === 'threads';
  drawHighlight('asking', thread?.b ? [interval(thread.a, thread.b)] : []);
  fitAsk();
}
function expandControl() {
  const b = button('Expand', () => {
    ask.classList.toggle('full');
    label();
    fitAsk();
    showCaret();
    if (askView === 'compose') question.focus();
  }, 'expand');
  const label = () => {
    const full = ask.classList.contains('full');
    b.title = full ? 'Return to the page' : 'Expand to write or read';
    b.setAttribute('aria-label', b.title);
    b.replaceChildren(icon(full ? 'shrink' : 'expand'));
  };
  label();
  return b;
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
    save.textContent = thread.saved ? 'Remove from Saved' : 'Save question';
  });
  const list = node('div');
  list.append(
    save,
    button('Show passage', () => visit(thread.a, thread.b)),
    button('Ask from this page', () => askHere(true))
  );
  d.append(label, list);
  return d;
}
// Selected text is shared on its own terms. Say so before anything is sent.
function passageNote() {
  const slices = selectedSlices(thread);
  if (slices.length > 6 || slices.reduce((n, x) => n + length8(extract(x)), 0) > 16384)
    return 'This passage is too long to send. Select a shorter one.';
  if (state.whole || slices.every(covered)) return '';
  return exceptionThread === thread.id
    ? 'Outside your read pages. Only this selection is added, for this question.'
    : 'Outside your read pages, so it won’t be sent. Select it again to include it.';
}
function compose(focus = true, reviewing = false) {
  if (!reviewing) review = null;
  if (review) {
    showAsk('review', 'Review', [expandControl(), button('Close', leaveAsk, 'close')]);
    const f = review;
    askBody.append(
      node('small', provider + ' receives exactly this.'),
      node('h3', 'Question'),
      node('p', f.question),
      node('h3', f.excerpts.length === 1 ? '1 excerpt' : f.excerpts.length + ' excerpts')
    );
    for (const x of f.excerpts)
      askBody.append(
        node('blockquote', x.text),
        button('Remove excerpt', () => {
          (thread.removed ??= []).push(x.range);
          thread.omitHistory = true;
          f.excerpts = f.excerpts.filter((y) => x !== y);
          f.history = [];
          persist();
          compose(false, true);
        })
      );
    if (f.history.length) askBody.append(node('h3', 'Earlier exchanges'));
    for (const h of f.history)
      askBody.append(
        node('p', h.question + '\n' + h.answer),
        button('Remove exchange', () => {
          thread.omitHistory = true;
          f.history = [];
          persist();
          compose(false, true);
        })
      );
    if (thread.removed?.length || thread.omitHistory)
      askBody.append(
        button('Restore removed context', () => {
          thread.removed = [];
          thread.omitHistory = false;
          reviewQuestion(f.mode);
        })
      );
    askBody.scrollTop = 0;
  } else {
    showAsk('compose', 'Ask', [
      button('Questions', threads, 'contents'),
      moreMenu(),
      expandControl(),
      button('Close · Esc keeps your draft', leaveAsk, 'close'),
    ]);
    if (thread.b) {
      const quote = node('blockquote', selectedSlices(thread).map(extract).join(' ').slice(0, 600)),
        note = passageNote();
      quote.id = 'askPassage';
      askBody.append(quote);
      if (note) askBody.append(node('small', note, 'caution'));
    }
    for (const turn of thread.turns) askBody.append(showTurn(turn));
    askBody.scrollTop = askBody.scrollHeight;
  }
  drawComposer();
  fitAsk();
  // A held Return must never reach Send, so review starts on its text.
  if (review) askBody.focus({ preventScroll: true });
  else if (focus) question.focus({ preventScroll: true });
}
// The limit is UTF-8 bytes, so accents, CJK and emoji use it up faster than a
// character count suggests. Report size. Never understate what is over, or
// overstate what is left.
function draftLimit(text) {
  const left = questionLimit - length8(text),
    kb = (n) => (n / 1024).toFixed(1) + ' KB';
  if (left < 0) return 'Too long to send: ' + kb(Math.ceil(-left / 102.4) * 102.4) + ' over the 8 KB limit. The whole draft is kept.';
  if (left >= 820) return '';
  return left < 103 ? 'Almost at the 8 KB limit.' : kb(Math.floor(left / 102.4) * 102.4) + ' left of 8 KB.';
}
function drawComposer() {
  if (!thread) return;
  const here = busy?.thread === thread.id;
  if (fieldThread !== thread) {
    fieldThread = thread;
    question.value = '';
  }
  if (question.value !== thread.draft) {
    question.value = thread.draft;
    const place = fieldPlaces.get(thread) || [thread.draft.length, thread.draft.length, 0];
    question.setSelectionRange(place[0], place[1]);
  }
  question.placeholder = thread.turns.length ? 'Ask a follow-up…' : 'Ask about this passage…';
  question.setAttribute('aria-label', question.placeholder);
  const recipient = button(provider || 'Choose a model', () => chooseModel());
  recipient.replaceChildren(node('span', provider || 'Choose a model'), icon('down'));
  recipient.id = 'modelChoice';
  // The main button already asks for the first choice.
  recipient.hidden = !provider;
  recipient.disabled = !!busy;
  recipient.title = provider ? 'Change model · ' + bookModel.model : 'Choose a model';
  recipient.setAttribute('aria-label', provider ? 'Change model, ' + provider : 'Choose a model');
  const check = button('Review', () =>
    review ? compose() : reviewQuestion(state.whole ? 'whole' : 'visited')
  );
  check.id = 'reviewQuestion';
  check.textContent = review ? 'Edit question' : 'Review';
  check.title = review ? 'Return to your draft' : 'Review exactly what will be sent';
  check.setAttribute('aria-label', check.title);
  check.hidden = !provider || (thread.reviewed && !review);
  $('askRoute').replaceChildren(recipient, scopeMenu());
  const starred = quickModels.some((m) => m.favorite && isModel(m, bookModel)) ? 'Your favorite from Agents. ' : '';
  $('askShares').textContent = provider
    ? starred + (thread.turns.some(eligible)
      ? 'The model gets your question, matching excerpts and earlier exchanges.'
      : 'The model gets your question and matching excerpts.')
    : 'Choose a model once for all your books. Nothing is shared until you send.';
  $('askError').textContent = '';
  const action = $('submitQuestion');
  action.before(check);
  for (const old of document.querySelectorAll('#reviewQuestion')) if (old !== check) old.remove();
  action.textContent = here
    ? 'Stop'
    : busy
      ? 'Waiting…'
      : !provider
        ? 'Choose model'
        : thread.reviewed && !review
          ? 'Review first'
          : 'Send';
  action.onclick = (e) => {
    // The second click of a double-click lands on Stop. It was meant for Send.
    if (here && e.detail > 1) return;
    if (!here) {
      sendQuestion();
      return;
    }
    stopQuestion();
    compose();
  };
  drawDraft();
}
// Everything that changes with each keystroke.
function drawDraft() {
  const text = thread.draft.trim(),
    here = busy?.thread === thread.id,
    verb = !provider ? 'choose model' : thread.reviewed ? 'review' : 'send';
  const hint = here
    ? 'You can write your next question'
    : review
      ? '⌘↩ send'
      : '⌘↩ ' + verb + ' · ↩ new line';
  if ($('askHint').textContent !== hint) $('askHint').textContent = hint;
  const limit = text ? draftLimit(text) : '';
  if ($('askLimit').textContent !== limit) $('askLimit').textContent = limit;
  const over = length8(text) > questionLimit;
  $('askLimit').classList.toggle('over', over);
  $('submitQuestion').disabled = !here && (!!busy || (!!provider && !review && (!text || over)));
  $('reviewQuestion').disabled = !review && (!!busy || !text || over);
}
function installComposer() {
  Object.assign(paths, {
    expand: 'M14 4h6v6M20 4l-7 7M10 20H4v-6M4 20l7-7',
    shrink: 'M19 11h-6V5M13 11l7-7M5 13h6v6M11 13l-7 7',
    more: 'M5 12h.1M12 12h.1M19 12h.1',
  });
  const keep = () => {
    if (fieldThread) fieldPlaces.set(fieldThread, [question.selectionStart, question.selectionEnd, question.scrollTop]);
  };
  question.addEventListener('input', () => {
    thread.draft = question.value;
    $('askError').textContent = '';
    drawDraft();
    fitAsk();
    if (question.selectionEnd === question.value.length) showCaret();
    keep();
    saveDraft();
  });
  for (const type of ['keyup', 'pointerup', 'blur']) question.addEventListener(type, keep);
  question.addEventListener('paste', (e) => {
    const text = e.clipboardData?.getData('text/plain') || '',
      length = question.value.length - (question.selectionEnd - question.selectionStart) + text.length;
    if (length <= question.maxLength) return;
    // A cut-off paste looks complete. Leave the draft alone instead.
    e.preventDefault();
    $('askError').textContent = 'That text is too long for a question. Nothing was pasted.';
    fitAsk();
  });
  // Return always starts a new line. Only Command Return submits, and one press
  // takes one step, so it can't pass through a review it has just opened.
  ask.addEventListener('keydown', (e) => {
    if (
      e.key === 'Enter' &&
      e.metaKey &&
      !(e.shiftKey || e.altKey || e.ctrlKey) &&
      (e.target === question || askView === 'review')
    ) {
      // WebKit reports the Return that confirms an IME choice as key code 229.
      if (e.isComposing || e.keyCode === 229) return;
      e.preventDefault();
      if (!e.repeat && (review || thread.draft.trim())) sendQuestion();
      return;
    }
    const open = ask.querySelector('details.more[open], #askScope[open]');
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
    if (ask.hidden) CSS.highlights?.delete('asking');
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
  const full = ask.classList.contains('full'),
    docked = !full && innerWidth >= book.clientWidth + 424,
    passage = thread && passageLines(thread),
    gutter = (view.clientWidth - book.clientWidth) / 2,
    top = 60,
    bottom = docked || full ? 54 : 10,
    room = innerHeight - top - bottom;
  ask.classList.toggle('docked', docked);
  ask.classList.toggle('high', !docked && !full && askHigh);
  book.style.setProperty('--slide', Math.min(0, Math.max(24 - gutter, gutter - 400)) + 'px');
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
  if (docked || full) size(room, !beside);
  else if (!beside || !size(Math.min(room, beside), false)) size(Math.min(room, Math.max(innerHeight * 0.78, 300)), true);
  if (full) ask.style.height = room + 'px';
  askBody.scrollTop = read;
  question.scrollTop = written;
  ask.style.top = docked
    ? Math.max(top, Math.min(innerHeight - bottom - ask.offsetHeight, passage ? passage.top - 14 : top)) + 'px'
    : '';
}
function showTurn(turn) {
  const section = node('section');
  section.id = turn.id;
  section.append(node('small', new Date(turn.date).toLocaleString()));
  const asked = node('p', turn.question, 'asked');
  section.append(asked);
  if (turn.question.includes('\n') || turn.question.length > 160) {
    asked.classList.add('long');
    const more = button('Show full question', () => {
      more.textContent = asked.classList.toggle('long') ? 'Show full question' : 'Show less';
      more.setAttribute('aria-label', more.textContent);
      more.title = '';
    });
    section.append(more);
  }
  if (turn.status === 'verified') {
    const box = node('div');
    box.append(node('p', turn.answer, 'answer'));
    for (const src of turn.sources) {
      const detail = node('details');
      detail.append(node('summary', '“' + src.quote + '”'));
      const excerpt = turn.excerpts.find((x) => x.range[0] === src.a.i && x.text.includes(src.quote));
      if (excerpt) detail.append(node('blockquote', excerpt.text));
      detail.append(button('Show in book', () => visit(src.a, src.b)));
      box.append(detail);
    }
    if (
      !state.whole &&
      (turn.mode === 'whole' || !turn.excerpts.every((x) => covered(x.range))) &&
      turn.generation !== state.generation
    ) {
      const d = node('details');
      d.append(node('summary', 'Earlier scope · reveal'), box);
      section.append(d);
    } else section.append(box);
  } else
    section.append(
      node(
        'p',
        {
          sending: 'Reading excerpts…',
          unsupported: 'I couldn’t verify that in the supplied passages.',
          interrupted: 'Interrupted. Delivery uncertain.',
          unavailable: 'Model unavailable or timed out. Delivery uncertain.',
          setup: 'Check your agent sign-in or choose another model. Nothing was sent.',
          unsaved: 'Couldn’t save. Nothing was sent.',
        }[turn.status],
        'error'
      )
    );
  const shared = node('details');
  shared.append(
    node('summary', 'What was shared'),
    node('small', turn.provider),
    node('pre', outgoing(turn))
  );
  section.append(shared);
  if (['setup', 'unavailable', 'interrupted', 'unsaved'].includes(turn.status))
    section.append(
      button('Retry…', () => {
        if (thread.draft) {
          $('askError').textContent = 'Send or clear your current draft first.';
          fitAsk();
          return;
        }
        thread.draft = turn.question;
        thread.reviewed = true;
        thread.reviewMode = turn.mode;
        compose();
        persist();
      })
    );
  if (turn.status !== 'sending')
    section.append(
      button('Ask again from here', () => {
        const original = turn.question;
        askHere(true);
        thread.draft = original;
        thread.saved = true;
        persist();
        compose();
      })
    );
  return section;
}
