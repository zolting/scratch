// A word gets a small card beside its line. Its answer is the first exchange of a
// thread of its own, so Ask more continues from it.
const wordCard = $('word');
let word = null,
  wordSide = null,
  // A word looked up before any model was chosen.
  wordWaiting = null;
const lookedUp = (t) => (t.word && t.turns[0]?.question === '?' ? t.turns[0] : null);
const wordText = (t) => selectedSlices(t).map(spaced).join(' ').replace(/\s+/g, ' ').trim();
// Anything longer is a passage, which needs a discussion.
function definable(s) {
  return !!s && s.a.i === s.b.i && s.text.trim().length <= 80 && !/\n/.test(s.text.trim());
}
function define() {
  const s = selection();
  if (readOnly || state.disabled || !definable(s)) return;
  let t = state.threads.find(
    (x) => same(x.a, s.a) && same(x.b, s.b) && ['verified', 'sending'].includes(lookedUp(x)?.status)
  );
  if (!t) {
    t = { id: newID(), a: s.a, b: s.b, draft: '', turns: [], word: true };
    state.threads.push(t);
  }
  const keyed = tail.contains(document.activeElement);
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
  CSS.highlights?.delete('defining');
  forgetWord(t);
  if (focused && back) view.focus({ preventScroll: true });
}
// A word that got no answer leaves nothing behind.
function forgetWord(t) {
  if (!t?.word || t === word || t.draft || t.saved || busy?.thread === t.id || t.turns.some((u) => u.status === 'verified')) return;
  if (thread === t) return;
  state.threads = state.threads.filter((x) => x !== t);
  persist();
}
function lookUp() {
  const t = word;
  // One word gives way to the next. A question being answered does not.
  if (busy && busy.question === '?' && state.threads.find((x) => x.id === busy.thread)?.word) {
    const old = state.threads.find((x) => x.id === busy.thread);
    stopQuestion();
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
    head = node('div', '', 'head'),
    foot = node('div', '', 'foot');
  let box = wordCard.querySelector('.answer');
  if (!box || wordCard.dataset.thread !== t.id) box = node('div', '', 'answer');
  wordCard.dataset.thread = t.id;
  head.append(node('b', wordText(t)), button('Close', () => closeWord(), 'close'));
  const note =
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
              ? 'Still answering your last question.'
              : '');
  if (answered) foot.append(button('Ask more', askMore));
  else if (waits)
    foot.append(
      button('Stop', () => {
        stopQuestion();
        drawWord();
      })
    );
  else if (!provider)
    foot.append(
      button('Choose a model', () => {
        wordWaiting = t;
        thread = t;
        chooseModel();
      })
    );
  else foot.append(button('Try again', lookUp));
  // Moving the button under the keyboard would lose the reader's place.
  const held = wordCard.contains(document.activeElement) && document.activeElement !== wordCard;
  drawAnswer(box, turn?.answer || '');
  const said = node('p', note, 'error');
  said.hidden = !note;
  wordCard.replaceChildren(head, box, said, foot);
  if (held) foot.firstChild.focus({ preventScroll: true });
  if (answered || (!waits && note)) $('wordStatus').textContent = answered ? turn.answer : note;
  placeWord();
}
function askMore() {
  thread = word;
  closeWord(false);
  compose();
}
// The models were opened from a word. Go back to it instead of opening a discussion.
function resumeWord() {
  const t = wordWaiting;
  wordWaiting = null;
  if (!t || thread !== t || t.turns.length || !passageLines(t)) return false;
  thread = null;
  closePanels();
  showWord(t);
  if (provider) lookUp();
  return true;
}
// Beside the line when the margin has room, otherwise under it or above it. The side
// is chosen once, so the card never jumps while its answer arrives.
function placeWord() {
  if (!word) return;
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
    panel = openPanel(),
    edge = panel && panel.id !== 'nav' ? panel.getBoundingClientRect().left : innerWidth,
    page = (v.left + v.right + book.clientWidth) / 2 + slid,
    free = edge - page,
    [top, bottom] = [60, innerHeight - 54],
    under = bottom - last.bottom - 8,
    over = first.top - top - 8;
  const side = free >= 300 ? 'beside' : wordSide && wordSide !== 'beside' ? wordSide : under >= 220 || under >= over ? 'under' : 'over',
    width = Math.min(side === 'beside' ? 286 : 340, innerWidth - 24),
    { style } = wordCard;
  wordSide = side;
  style.width = width + 'px';
  style.maxHeight = Math.max(120, side === 'beside' ? bottom - top : side === 'under' ? under : over) + 'px';
  style.left =
    (side === 'beside' ? page + Math.min(28, (free - width) / 2) : Math.max(12, Math.min(innerWidth - width - 12, last.left - 16))) + 'px';
  style.bottom = side === 'over' ? innerHeight - first.top + 8 + 'px' : 'auto';
  style.top =
    side === 'over'
      ? 'auto'
      : side === 'under'
        ? last.bottom + 8 + 'px'
        : Math.max(top, Math.min(bottom - wordCard.offsetHeight, first.top - 18)) + 'px';
}
function installWords() {
  tailButton('define', 'Define', define, 'Meta+Shift+J');
  view.addEventListener('mousedown', () => closeWord());
  view.addEventListener('scroll', placeWord, { passive: true });
  window.addEventListener('resize', placeWord);
  document.addEventListener(
    'keydown',
    (e) => {
      if (e.isComposing || $('zoom').open) return;
      if (e.metaKey && e.shiftKey && e.key.toLowerCase() === 'j') {
        e.preventDefault();
        e.stopImmediatePropagation();
        define();
      } else if (e.key === 'Escape' && $('spoilers').matches(':popover-open')) {
        e.preventDefault();
        e.stopImmediatePropagation();
        $('spoilers').hidePopover();
        $('askScope')?.focus();
      } else if (e.key === 'Escape' && word && !ask.contains(e.target)) {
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
  const b = button('', openSpoilers);
  b.id = 'askScope';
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
function openSpoilers() {
  $('spoilers').showPopover();
  drawSpoilers();
}
function placeSpoilers() {
  const box = $('spoilers'),
    at = $('askScope').getBoundingClientRect();
  box.style.left = Math.max(12, Math.min(ask.getBoundingClientRect().right - box.offsetWidth - 8, at.left)) + 'px';
  const above = at.top - box.offsetHeight - 6;
  box.style.top = (above >= 12 ? above : Math.min(innerHeight - box.offsetHeight - 12, at.bottom + 6)) + 'px';
  box.querySelector('input').focus();
}
function drawSpoilers() {
  const row = node('label'),
    input = node('input'),
    box = $('spoilers'),
    limit = thread ? limitOf(thread) : reached(),
    share = Math.max(1, Math.round((limit / doc.total) * 100));
  input.type = 'checkbox';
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
  box.replaceChildren(
    row,
    node(
      'p',
      state.whole
        ? 'Answers can use the whole book.'
        : 'Answers use the first ' + share + '% of the book, as far as you’ve read. The model may still know the rest.'
    )
  );
  if (!state.whole && furthest() > pageEnd())
    box.append(
      button('Start a reread from this page', () => {
        startReread();
        drawSpoilers();
      })
    );
  placeSpoilers();
}
