// The provider sees only the final serialized message. Coordinates, catalog,
// notes, paths, and hidden context stay in the reader.
let exceptionThread = null;
let provider = '',
  thread = null,
  busy = null,
  review = null,
  scopeUndo = null;
const ask = $('ask');
let setDisabled = () => {};
let bookModel = {},
  catalogs = null,
  loadingModels = false;
function modelKey() {
  return JSON.stringify([bookModel.provider, bookModel.model]);
}
function useModel(model) {
  bookModel = model || {};
  provider = bookModel.model ? bookModel.label + ' · ' + bookModel.name : '';
}
function receiveModel(model) {
  const old = modelKey();
  useModel(model);
  if (old !== modelKey()) {
    state.generation++;
    review = null;
    persist();
  }
  if (!ask.hidden && $('modelSearch')) compose();
}
function receiveModels(groups) {
  loadingModels = false;
  catalogs = groups;
  if (!ask.hidden && $('modelSearch')) $('modelSearch').oninput();
}
function chooseModel(refresh = false) {
  if (busy || state.disabled || readOnly) return;
  if ((!catalogs || refresh) && !loadingModels) {
    catalogs = null;
    loadingModels = true;
    send('models');
  }
  const bar = node('div', '', 'bar'),
    search = node('input'),
    results = node('div');
  bar.append(
    node('h2', 'Choose a model'),
    button('Refresh', () => chooseModel(true)),
    button('Close', () => (provider ? compose() : closePanels()), 'close')
  );
  search.id = 'modelSearch';
  search.type = 'search';
  search.placeholder = 'Search models or providers';
  search.setAttribute('aria-label', search.placeholder);
  results.className = 'models';
  search.oninput = () => {
    results.replaceChildren();
    if (!catalogs) {
      results.append(node('p', 'Checking installed agents…'));
      return;
    }
    const query = search.value.trim().toLowerCase();
    for (const group of catalogs) {
      const rows = group.models.filter((m) =>
        [group.label, m.name, m.id].join(' ').toLowerCase().includes(query)
      );
      if (!rows.length && (query || !group.login)) continue;
      results.append(node('h3', group.label));
      if (!rows.length) results.append(node('small', group.login));
      for (const row of rows) {
        const b = button(row.name, () => send('selectModel', { provider: group.provider, model: row.id }));
        b.title = row.id;
        if (row.name !== row.id) b.append(node('small', row.id));
        b.setAttribute('aria-pressed', group.provider === bookModel.provider && row.id === bookModel.model);
        results.append(b);
      }
    }
    if (!results.childElementCount)
      results.append(
        node(
          'p',
          query
            ? 'No matching models.'
            : 'Install and sign in to an agent supported by Scratch, then refresh.'
        )
      );
  };
  ask.replaceChildren(
    bar,
    node(
      'p',
      'Books remembers your choice. Sending shares your question, excerpts and included exchanges with the provider.'
    ),
    search,
    results
  );
  search.oninput();
  ask.scrollTop = 0;
  search.focus();
}
function setupQuestions(model, disabled) {
  state.disabled = !!disabled;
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
  const launch = tool('Ask about this book', () => askHere(), 'ask'),
    fromSelection = button('Ask', () => askHere());
  $('selection').append(fromSelection);
  const enabled = () => {
    launch.hidden = fromSelection.hidden = !!state.disabled;
    $('disableAsk').textContent = state.disabled ? 'Enable Ask' : 'Disable Ask';
  };
  setDisabled = (value) => {
    stopQuestion();
    review = null;
    exceptionThread = null;
    state.generation++;
    if (value) loadingModels = false;
    state.disabled = value;
    enabled();
    persist();
    if (value && !ask.hidden) closePanels();
  };
  $('disableAsk').hidden = false;
  $('disableAsk').onclick = () => send('disable', !state.disabled);
  enabled();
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
  ask.replaceChildren();
  const top = node('div', '', 'bar'),
    input = node('input'),
    list = node('div');
  let saved = false;
  top.append(node('h2', 'Questions'), button('Close', closePanels, 'close'));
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
      const match = questions.find((q) => q.toLowerCase().includes(input.value.toLowerCase()));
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
  ask.append(
    top,
    input,
    filter,
    button('Ask from here', () => askHere(true)),
    list
  );
  input.focus();
  draw();
}
function askHere(fresh = false) {
  if (readOnly || state.disabled) return;
  const s = selection(),
    a = s?.a || active;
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
  if (!question || length8(question) > 8192) throw Error('Enter a question of up to 8 KiB.');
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
  if (!ask.hidden) {
    if ($('modelChoice')) $('modelChoice').disabled = false;
    const action = $('submitQuestion');
    if (action) {
      action.disabled = false;
      action.textContent = 'Send';
      action.onclick = sendQuestion;
    }
  }
  if (!ask.hidden && thread?.id === turn.thread && !review && ask.querySelector('textarea')) {
    const old = $(turn.id);
    if (old) {
      const next = showTurn(turn);
      old.replaceWith(next);
    }
  }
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
  d.append(
    node(
      'summary',
      state.whole ? 'Whole book · spoilers possible' : hasGaps() ? 'Pages visited' : 'Read so far'
    )
  );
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
  if (!thread || state.disabled || readOnly || !provider) return;
  if (busy) {
    $('askError').textContent = 'Another question is still running.';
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
    send('ask', { id: turn.id, wire, model: bookModel, state: snapshot() });
    compose();
  } catch (err) {
    $('askError').textContent = err.message;
  }
}
function reviewQuestion(mode) {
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
  }
}
function compose(focus = true, reviewing = false) {
  if (!reviewing) review = null;
  cancelCoverage();
  for (const n of document.querySelectorAll('.panel')) n.hidden = true;
  ask.hidden = false;
  quiet(false);
  const bar = node('div', '', 'bar');
  bar.append(
    node('h2', review ? 'Review excerpts' : 'Ask'),
    button('Expand', () => ask.classList.toggle('full')),
    button('Close', closePanels, 'close')
  );
  if (!provider) return chooseModel();
  ask.replaceChildren(bar);
  const recipient = button(provider, () => chooseModel());
  recipient.append(icon('down'));
  recipient.id = 'modelChoice';
  recipient.disabled = !!busy;
  recipient.title = 'Change model · ' + bookModel.model;
  recipient.setAttribute('aria-label', 'Change model, ' + provider);
  if (review) ask.append(node('small', provider + ' receives the question and context below.'));
  if (review) {
    const f = review;
    ask.append(node('p', f.question));
    for (const x of f.excerpts)
      ask.append(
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
    for (const h of f.history)
      ask.append(
        node('p', h.question + '\n' + h.answer),
        button('Remove exchange', () => {
          thread.omitHistory = true;
          f.history = [];
          persist();
          compose(false, true);
        })
      );
    if (thread.removed?.length || thread.omitHistory)
      ask.append(
        button('Restore removed context', () => {
          thread.removed = [];
          thread.omitHistory = false;
          reviewQuestion(f.mode);
        })
      );
    ask.append(button('Cancel', () => compose()));
  } else {
    const nav = node('div', '', 'bar');
    const save = button(thread.saved ? 'Saved' : 'Save question', () => {
      thread.saved = !thread.saved;
      persist();
      save.textContent = thread.saved ? 'Saved' : 'Save question';
    });
    nav.append(
      button('Questions', threads),
      save,
      button('Ask from here', () => askHere(true))
    );
    ask.append(nav, scopeMenu());
    ask.append(button('Show passage', () => visit(thread.a, thread.b)));
    if (thread.b) ask.append(node('blockquote', selectedSlices(thread).map(extract).join(' ').slice(0, 240)));
    for (const turn of thread.turns) showTurn(turn);
    const input = node('textarea');
    input.value = thread.draft;
    input.placeholder = thread.turns.length ? 'Ask a follow-up…' : 'Ask about this passage…';
    input.setAttribute('aria-label', input.placeholder);
    input.maxLength = 8192;
    input.oninput = () => {
      thread.draft = input.value;
      saveDraft();
    };
    input.onkeydown = (e) => {
      if (e.key === 'Enter' && !e.shiftKey && !e.isComposing) {
        e.preventDefault();
        sendQuestion();
      }
    };
    ask.append(
      recipient,
      node('small', 'Receives your question, excerpts and included exchanges.'),
      input,
      button('Review excerpts', () => reviewQuestion(state.whole ? 'whole' : 'visited'))
    );
    if (thread.b) ask.append(button('Selection only', () => reviewQuestion('selection')));
    if (focus) input.focus();
  }
  const err = node('div', '', 'error');
  err.id = 'askError';
  err.role = 'status';
  const action =
    busy && thread.id === busy.thread
      ? button('Stop', () => {
          stopQuestion();
          compose(false, !!review);
        })
      : button(
          busy ? 'Waiting…' : thread.reviewed && !review ? 'Review before sending' : 'Send',
          sendQuestion
        );
  action.disabled = !!busy && thread.id !== busy.thread;
  action.id = 'submitQuestion';
  action.className = 'primary';
  ask.append(action, err);
  ask.scrollTop = review ? 0 : ask.scrollHeight;
  if (review) bar.querySelector('button').focus({ preventScroll: true });
}
function showTurn(turn) {
  const section = node('section');
  section.id = turn.id;
  ask.append(section);
  section.append(node('small', new Date(turn.date).toLocaleString()), node('br'));
  section.append(node('strong', turn.question));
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
          $('askError').textContent = 'Save or clear your current draft first.';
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
