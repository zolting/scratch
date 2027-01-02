// A word gets a small card beside its line. Its answer is the first exchange of a
// thread of its own, so Ask more continues from it.
const wordCard = $('word');
let word = null,
  wordSide = null,
  // A word looked up before any model was chosen, and the model picked for it here.
  wordWaiting = null,
  wordModel = null;
const lookedUp = (t) => (t.word && t.turns[0]?.question === '?' ? t.turns[0] : null);
const wordText = (t) => selectedSlices(t).map(spaced).join(' ').replace(/\s+/g, ' ').trim();
// Anything longer is a passage, which needs a discussion.
function definable(s) {
  const text = s?.text.trim();
  return !!text && s.a.i === s.b.i && text.length <= 80 && !/\n/.test(text);
}
function define(keyed = tail.contains(document.activeElement)) {
  const s = selection();
  if (readOnly || state.disabled || !definable(s) || !passageLines(s)) return;
  let t = state.threads.find(
    (x) => same(x.a, s.a) && same(x.b, s.b) && ['verified', 'sending'].includes(lookedUp(x)?.status)
  );
  if (!t) {
    t = { id: newID(), a: s.a, b: s.b, draft: '', turns: [], word: true };
    state.threads.push(t);
  }
  getSelection().removeAllRanges();
  showWord(t);
  if (!t.turns.length) lookUp();
  if (keyed) wordCard.focus({ preventScroll: true });
}
function showWord(t) {
  closeWord(false);
  word = t;
  wordSide = null;
  wordCard.hidden = false;
  drawHighlight('defining', [interval(t.a, t.b)]);
  drawWord();
}
function closeWord(back = true) {
  if (!word) return;
  const t = word,
    focused = wordCard.contains(document.activeElement);
  word = null;
  wordCard.hidden = true;
  delete wordCard.dataset.shown;
  $('wordStatus').textContent = '';
  CSS.highlights?.delete('defining');
  forgetWord(t);
  if (focused && back) view.focus({ preventScroll: true });
}
// A lookup that got no answer, and nothing else the reader wrote or kept.
const spent = (t) =>
  t.word &&
  !t.draft &&
  !t.saved &&
  busy?.thread !== t.id &&
  (!t.turns.length || (t.turns.length === 1 && lookedUp(t) && !['verified', 'sending'].includes(t.turns[0].status)));
// It leaves nothing behind.
function forgetWord(t) {
  if (!t || t === word || t === thread || !spent(t)) return;
  state.threads = state.threads.filter((x) => x !== t);
  persist();
  if (!ask.hidden && askView === 'index') drawIndex();
}
function lookUp() {
  const t = word;
  if (!t) return;
  // One word gives way to the next. A question being answered does not.
  const turn = busy,
    old = turn && state.threads.find((x) => x.id === turn.thread);
  if (old && lookedUp(old) === turn) {
    stopQuestion();
    refreshAsk(turn);
    forgetWord(old);
  }
  if (!provider || busy) {
    drawWord();
    return;
  }
  t.turns = t.turns.filter((u) => u.status === 'verified');
  try {
    // The prompt reads a bare question mark as asking what the selection means here.
    submit(t, '?');
    if (!ask.hidden) drawComposer();
    drawWord();
  } catch (err) {
    drawWord(err.message);
  }
}
function drawWord(problem = '') {
  const t = word;
  if (!t) return;
  const turn = lookedUp(t),
    answered = turn?.status === 'verified',
    waits = turn?.status === 'sending',
    // What the button under the answer does, and its name.
    [name, act] = answered
      ? ['Ask more', askMore]
      : waits
        ? ['Stop', stopWord]
        : !provider
          ? ['Choose a model', chooseForWord]
          : [turn || problem ? 'Try again' : busy ? '' : 'Look up', lookUp],
    note =
      problem ||
      (answered
        ? turn.unknown?.length
          ? 'Not in this much of the book: ' + turn.unknown.join(', ') + '.'
          : ''
        : waits
          ? waiting(turn)
          : turn
            ? troubles(turn)
            : !provider
              ? 'Choose a model to look words up.'
              : busy
                ? 'Waiting for your last question to be answered.'
                : ''),
    shown = t.id + name;
  // The buttons stay put while the answer grows, so a click or the focus is never lost.
  if (wordCard.dataset.shown !== shown) {
    const held = wordCard.contains(document.activeElement) && document.activeElement !== wordCard,
      closing = held && document.activeElement.closest('.head'),
      head = node('div', '', 'head'),
      foot = node('div', '', 'foot');
    head.append(node('b', wordText(t)), button('Close', () => closeWord(), 'close'));
    if (name) foot.append(button(name, act));
    foot.hidden = !name;
    wordCard.replaceChildren(head, node('div', '', 'answer'), node('p', '', 'error'), foot);
    wordCard.dataset.shown = shown;
    if (held) (closing || !name ? head.lastChild : foot.firstChild).focus({ preventScroll: true });
  }
  drawAnswer(wordCard.querySelector('.answer'), turn?.answer || '');
  const said = wordCard.querySelector('.error');
  said.textContent = note;
  said.hidden = !note;
  if (answered || (!waits && note)) $('wordStatus').textContent = answered ? turn.answer : note;
  placeWord();
}
function stopWord() {
  const turn = busy;
  stopQuestion();
  if (turn) refreshAsk(turn);
  drawWord();
}
function chooseForWord() {
  wordWaiting = thread = word;
  chooseModel();
}
function askMore() {
  thread = word;
  closeWord(false);
  compose();
}
// The models were opened from a word. Go back to it instead of opening a discussion. Only
// a model picked here looks it up: another window's choice must never send this book's text.
function resumeWord() {
  const t = wordWaiting,
    picked = !!wordModel && isModel(wordModel, bookModel);
  wordWaiting = wordModel = null;
  if (!t || thread !== t || t.turns.length) return false;
  thread = null;
  closePanels();
  if (!passageLines(t)) {
    forgetWord(t);
    return true;
  }
  showWord(t);
  if (picked) lookUp();
  return true;
}
function dropWaiting() {
  const t = wordWaiting;
  wordWaiting = wordModel = null;
  if (t && thread === t && !t.turns.length) thread = null;
  forgetWord(t);
}
// Turning questions off or deleting them takes the card along.
function dropWord() {
  dropWaiting();
  closeWord(false);
}
// Beside the line when the margin has room, otherwise under it or above it. The side
// is kept while it still has room, so the card never jumps as its answer arrives.
function placeWord() {
  // A new layout places the card again once the text has settled.
  if (!word || startup) return;
  const v = view.getBoundingClientRect(),
    lines = Array.from(interval(word.a, word.b)?.getClientRects() || []).filter(
      (q) => q.width > 0 && q.right > v.left && q.left < v.right && q.bottom > v.top && q.top < v.bottom
    );
  if (!lines.length) {
    closeWord();
    return;
  }
  const first = lines[0],
    last = lines.at(-1),
    panel = openMargin() || openGlance(),
    edge = panel && panel.id !== 'nav' ? panel.getBoundingClientRect().left : innerWidth,
    page = (v.left + v.right + book.clientWidth) / 2,
    free = edge - page,
    [top, bottom] = [60, margin ? innerHeight - 12 : v.bottom - 8],
    under = bottom - last.bottom - 8,
    over = first.top - top - 8;
  const fits = { under, over }[wordSide] >= Math.min(220, wordCard.offsetHeight),
    side = margin && free >= 300 ? 'beside' : fits ? wordSide : under >= 220 || under >= over ? 'under' : 'over',
    width = Math.min(side === 'beside' ? margin.width : 340, innerWidth - 24),
    { style } = wordCard;
  wordSide = side;
  style.width = width + 'px';
  style.maxHeight = Math.max(120, side === 'beside' ? bottom - top : side === 'under' ? under : over) + 'px';
  style.left =
    (side === 'beside' ? margin.left : Math.max(12, Math.min(innerWidth - width - 12, last.left - 16))) + 'px';
  style.bottom = side === 'over' ? innerHeight - first.top + 8 + 'px' : 'auto';
  style.top =
    side === 'over'
      ? 'auto'
      : side === 'under'
        ? last.bottom + 8 + 'px'
        : Math.max(top, Math.min(bottom - wordCard.offsetHeight, first.top - 18)) + 'px';
}
function installWords() {
  tailButton('define', 'Define', () => define(), 'Meta+Shift+J');
  view.addEventListener('mousedown', () => closeWord());
  view.addEventListener('scroll', placeWord, { passive: true });
  window.addEventListener('resize', placeWord);
  $('spoilers').addEventListener('beforetoggle', (e) => {
    if (e.newState === 'open') drawSpoilers();
  });
  document.addEventListener(
    'keydown',
    (e) => {
      if (e.isComposing || $('zoom').open) return;
      if (e.metaKey && e.shiftKey && e.key.toLowerCase() === 'j') {
        e.preventDefault();
        e.stopImmediatePropagation();
        define(true);
      } else if (e.key === 'Escape' && $('spoilers').matches(':popover-open')) {
        e.preventDefault();
        e.stopImmediatePropagation();
        $('spoilers').hidePopover();
        $('askScope')?.focus();
      } else if (e.key === 'Escape' && word && ![openMargin(), openGlance()].some((panel) => panel?.contains(e.target))) {
        e.preventDefault();
        e.stopImmediatePropagation();
        closeWord();
      }
    },
    true
  );
}
// Words looked up so far, newest first, for “quiz me on my words”.
function wordList(list) {
  const all = [...new Set(list.map(({ t }) => shorten(wordText(t), 60)).filter(Boolean))];
  let bytes = 0;
  const words = all.filter((w) => (bytes += length8(w)) <= wordsLimit).slice(0, 200);
  return { words, more: all.length - words.length };
}
// What an answer may use of the book, and where a reread starts.
function spoilerChoice() {
  const b = button('', () => {});
  b.id = 'askScope';
  // The browser opens and closes it, and a click outside closes it too.
  b.popoverTargetElement = $('spoilers');
  b.setAttribute('aria-haspopup', 'dialog');
  const label = () => {
    const text = state.whole ? 'Spoilers allowed' : 'Avoid spoilers';
    b.replaceChildren(node('span', text), icon('down'));
    b.title = 'What an answer may use of the book';
    b.setAttribute('aria-label', text);
  };
  b.label = label;
  label();
  return b;
}
// Over its button, or under it when the button is near the top. That edge stays put
// while the text changes.
function placeSpoilers() {
  const box = $('spoilers'),
    at = $('askScope')?.getBoundingClientRect();
  if (!at) return;
  const width = box.offsetWidth || Math.min(300, innerWidth - 24),
    over = at.top - 66,
    under = innerHeight - at.bottom - 18,
    above = over >= 180 || over >= under;
  box.style.left = Math.max(12, Math.min(ask.getBoundingClientRect().right - width - 8, at.left)) + 'px';
  box.style.top = above ? 'auto' : at.bottom + 6 + 'px';
  box.style.bottom = above ? innerHeight - at.top + 6 + 'px' : 'auto';
  box.style.maxHeight = (above ? over : under) + 'px';
}
function drawSpoilers() {
  const row = node('label'),
    input = node('input'),
    box = $('spoilers'),
    limit = thread ? limitOf(thread) : reached(),
    share = Math.max(1, Math.min(99, Math.round((limit / doc.total) * 100)));
  input.type = 'checkbox';
  input.autofocus = true;
  input.setAttribute('switch', '');
  input.setAttribute('role', 'switch');
  input.checked = !state.whole;
  input.onchange = () => {
    state.whole = !input.checked;
    persist();
    $('askScope').label();
    drawSpoilers();
  };
  row.append(node('span', 'Avoid spoilers'), input);
  const held = box.contains(document.activeElement);
  box.replaceChildren(
    row,
    node(
      'p',
      state.whole
        ? 'Answers can use the whole book, and the web for what’s outside it.'
        : limit >= doc.total
          ? 'You’ve read to the end, so answers can use the whole book.'
          : 'Answers use the first ' + share + '% of the book, as far as you’ve read. The model may still know the rest.'
    )
  );
  if (!state.whole && furthest() > hereEnd())
    box.append(
      button('Start a reread from this page', () => {
        startReread();
        drawSpoilers();
      })
    );
  if (held) input.focus();
  placeSpoilers();
}
