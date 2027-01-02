// A prepared book: an agent read all of it once and wrote a short summary of each part. Ask
// sends the ones the reader has finished, so an answer can follow the book from its start.
let preparing = null,
  mapError = '',
  bookParts = null;
const mapLimit = 48 * 1024,
  summaryLimit = 1200,
  labelLimit = 120;
// Parts follow the chapters. Short ones go together and long ones are split between
// paragraphs, so that a book has about ninety at most.
function mapParts() {
  if (bookParts) return bookParts;
  const size = Math.max(9000, Math.ceil(doc.total / 90)),
    most = size * 1.25,
    cuts = [...new Set([...chapters.map((c) => c.start), ...bookHeadings().map((h) => h.at)])].sort((x, y) => x - y);
  bookParts = [];
  let from = 0;
  const cut = (at) => {
    if (at > from) bookParts.push([from, at]);
    from = at;
  };
  for (const [k, at] of cuts.entries()) {
    const end = cuts[k + 1] ?? doc.total;
    // A title page or a few lines go with what follows.
    if (at - from >= size / 2 || (end - from > most && at - from > size / 6)) cut(at);
    const pieces = Math.ceil((end - from) / most),
      start = from;
    for (let n = 1; n < pieces; n++) {
      const near = Math.round(start + ((end - start) * n) / pieces),
        c = chapters.findLast((x) => x.start <= near),
        breaks = breaksOf(c),
        next = c.start + breaks[firstTrue(breaks.length, (j) => c.start + breaks[j] >= near)],
        // Some books hardly have any. A space will do.
        space = c.text.slice(near - c.start, near - c.start + 200).search(/\s/);
      cut(next < Math.min(end, near + size / 4) ? next : c.start + whole(c.text, near - c.start + Math.max(0, space)));
    }
  }
  cut(doc.total);
  // A cover or a page of pictures has nothing to read.
  bookParts = bookParts.filter((p) => partText(p).trim());
  return bookParts;
}
// Contents pages stay out. They name what comes later, beside a first chapter that doesn't.
function partText([from, to]) {
  const kept = [];
  for (const [i, c] of chapters.entries()) {
    const a = Math.max(from, c.start) - c.start,
      b = Math.min(to, c.start + c.text.length) - c.start;
    if (a >= b) continue;
    let last = null,
      x = a;
    for (const y of [...breaksOf(c).filter((n) => n > a && n < b), b]) {
      if (mostlyLinks([i, x, y])) last = null;
      else if (last) last[2] = y;
      else kept.push((last = [i, x, y]));
      x = y;
    }
  }
  return kept.map(spaced).join('\n\n');
}
// A part can begin in the middle of a scene. The lines before it say who is there.
const partBefore = ([from]) => partText([Math.max(0, from - 2000), from]).replace(/^[\udc00-\udfff]/, '').trim() || 'This is the beginning.';
// Where a part is, as excerpts say it. A heading further on never names it.
function partPlace([from, to], limit = to) {
  const i = chapters.findLastIndex((c) => c.start <= from),
    [, name, at] = whereIs([i, from - chapters[i].start], limit).match(/^([^]*?)( ?\(\d+%\))$/);
  return (length8(name) > labelLimit ? name.slice(0, fitting(name, labelLimit)) + '…' : name) + at;
}
// Too short to need it, or too long for one sitting.
const canPrepare = () => !readOnly && !state.disabled && doc.total < 5e6 && mapParts().length > 3;
// Another version may have split the book elsewhere. Those parts are read again.
function summaries() {
  if (!state.map) return [];
  const left = new Map(mapParts());
  return state.map.parts.filter(([from, to]) => left.get(from) === to && left.delete(from));
}
function unread() {
  const done = new Set(summaries().map((x) => x[0]));
  return mapParts().filter((p) => !done.has(p[0]));
}
const partsReady = () => mapParts().length - unread().length + ' of ' + mapParts().length + ' parts';
// What was written about everything before this place. When that is too long, each
// summary gives up its last sentences.
function summariesUpTo(limit) {
  const rows = summaries()
    .filter(([, to, text]) => to <= limit && text.trim())
    .sort((x, y) => x[0] - y[0])
    .map((x) => ({ where: partPlace(x, limit), text: x[2] }));
  for (let most = summaryLimit; most >= 100 && rows.reduce((n, x) => n + length8(x.where) + length8(x.text), 0) > mapLimit; most -= 100)
    for (const x of rows) {
      const cut = x.text.slice(0, fitting(x.text, most)),
        stop = Math.max(...['. ', '! ', '? ', '。'].map((end) => cut.lastIndexOf(end)));
      if (cut.length < x.text.length) x.text = stop > cut.length / 2 ? cut.slice(0, stop + 1) : cut + '…';
    }
  return rows;
}
// Where the summaries stop, so that what was read since can go in full.
const mapEnd = (limit) => summaries().reduce((n, [, to]) => (to <= limit ? Math.max(n, to) : n), 0);
function prepareBook() {
  if (preparing || !canPrepare()) return;
  if (!provider) return;
  const left = unread(),
    done = summaries();
  if (!left.length) return;
  state.map = {
    provider: done.length ? state.map.provider : '',
    date: Date.now(),
    parts: done,
  };
  mapError = '';
  // The name of this run tells its summaries from those of one just stopped.
  preparing = { id: newID(), by: provider, left: new Map(left.map((p, k) => ['p' + k, p])) };
  send('prepare', {
    id: preparing.id,
    model: bookModel,
    book: $('title').textContent.slice(0, 200),
    parts: left.map((p, k) => JSON.stringify({ id: 'p' + k, where: partPlace(p), before: partBefore(p), text: partText(p) })),
    state: snapshot(),
  });
  drawMap();
}
function receiveSummary({ id, part, text }) {
  const p = preparing?.id === id && preparing.left.get(part);
  if (!p) return;
  preparing.left.delete(part);
  // Everyone who wrote some of them is named.
  const { by } = preparing,
    names = state.map.provider.split(', ').filter(Boolean);
  if (!names.includes(by)) state.map.provider = [...names, by].join(', ');
  state.map.parts.push([...p, text]);
  persist();
  drawMap();
}
function finishPreparing({ id, error }) {
  if (preparing?.id !== id) return;
  preparing = null;
  mapError = error;
  drawMap();
}
function stopPreparing() {
  if (!preparing) return;
  preparing = null;
  send('stopPreparing');
  drawMap();
}
function dropMap() {
  stopPreparing();
  const old = state.map;
  delete state.map;
  mapError = 'deleted';
  persist();
  drawMap();
  removals.push(() => {
    if (preparing || state.map) return;
    state.map = old;
    mapError = '';
    persist();
    drawMap();
  });
}
// One line in the index, and in a discussion's menu, leads here.
const mapName = () => (preparing ? 'Preparing this book' : unread().length ? 'Prepare this book' : 'Book summaries');
const mapNote = () =>
  preparing
    ? partsReady()
    : !unread().length
      ? 'Answers can follow the book from its start'
      : summaries().length
        ? 'Stopped at ' + partsReady()
        : 'Let answers follow it from the start';
function mapRow() {
  const row = listRow(mapName(), '', () => {
    mapTop = askBody.scrollTop;
    showMap('index');
  });
  row.id = 'mapRow';
  row.firstChild.classList.add('asked');
  row.append(node('small', mapNote()));
  return row;
}
// Progress changes only what shows it. It never takes the focus, loses a click or speaks up.
function drawMap() {
  if (ask.hidden) return;
  const row = $('mapRow'),
    item = $('mapItem');
  if (item) {
    item.textContent = item.title = mapName();
    item.setAttribute('aria-label', item.title);
  }
  if (askView === 'map') fillMap();
  else if (askView === 'index' && row) {
    row.firstChild.textContent = mapName();
    row.querySelector('small').textContent = mapNote();
  }
}
// Where closing it goes back to.
let mapFrom = 'index',
  mapTop = 0,
  mapHold = null;
function showMap(from = mapFrom, place = null) {
  if (!ask.hidden && askView === 'compose') mapHold = readingHold();
  mapFrom = from;
  if (mapError === 'deleted') mapError = '';
  const back = marginTitle('', [from === 'index' ? 'All questions' : 'Back', leaveMap]);
  back.id = 'leaveMap';
  showAsk('map', back, [askControl(), closeControl(leaveAsk)], place);
  askBody.replaceChildren(node('div', '', 'prepare'));
  fillMap();
  (askBody.querySelector('[data-act=go]') || back).focus({ preventScroll: true });
}
function leaveMap() {
  if (mapFrom === 'compose' && thread) {
    compose(true, { hold: mapHold, full: onFullPage() });
    return;
  }
  showIndex();
  askBody.scrollTop = mapTop;
  ($('mapRow') || askBody).focus({ preventScroll: true });
}
function fillMap() {
  const box = askBody.firstChild,
    held = box.contains(document.activeElement) && document.activeElement.dataset.act,
    left = unread().length,
    some = summaries().length > 0,
    act = (name, what, fn) => {
      const b = button(name, fn);
      b.dataset.act = what;
      return b;
    },
    say = (text, kind = '') => box.append(node('p', text, kind)),
    actions = node('div', '', 'actions');
  if (preparing && box.dataset.run === preparing.id) {
    const bar = box.querySelector('progress');
    bar.value = bar.max - left;
    box.querySelector('.ready').textContent = partsReady();
    return;
  }
  box.dataset.run = preparing?.id || '';
  box.replaceChildren(node('h2', mapName()));
  if (preparing) {
    say(preparing.by + ' is reading the book. You can keep reading and asking: each summary is used as soon as it arrives.');
    const bar = node('progress');
    bar.max = mapParts().length;
    bar.value = bar.max - left;
    bar.setAttribute('aria-label', 'Parts read');
    box.append(bar);
    say(partsReady(), 'aside ready');
    actions.append(act('Stop', 'go', stopPreparing));
  } else if (!left) {
    say('Answers can follow the book from its start, with a short summary of each part.');
    say(state.map.provider + ' · ' + dayOf(state.map.date), 'aside');
  } else {
    if (mapError)
      say(
        mapError === 'setup'
          ? 'Sign in to this agent again, or choose another model.'
          : mapError === 'save'
            ? 'Couldn’t save, so nothing was sent.'
            : mapError === 'deleted'
              ? 'Summaries deleted. ⌘Z brings them back.'
              : 'The agent didn’t finish. It may be offline or out of quota.',
        mapError === 'deleted' ? 'aside' : 'error'
      );
    say(
      some
        ? partsReady() + ' have a summary. Answers already use them.'
        : 'An agent reads the whole book once and writes a short summary of each part. Answers can then follow it from the start, not only from the pages around you.'
    );
    if (provider)
      say(
        'This sends ' +
          (some ? 'the rest, with a little of what comes before,' : 'all of it') +
          ' to ' +
          provider +
          ' in about ' +
          counted(left, 'request') +
          (left === 1 ? ', which counts' : ', which count') +
          ' toward your usage.'
      );
  }
  if (!state.whole) say('While you avoid spoilers, answers only use the summaries of what you’ve read.', 'aside');
  if (!preparing && left) {
    if (provider) {
      const other = act(bookModel.name, 'model', () => {});
      opensModels(other, '#askBody [data-act=model]');
      other.append(icon('down'));
      other.title = modelTitle();
      other.setAttribute('aria-label', 'Change model, ' + provider);
      other.disabled = !!busy;
      actions.append(other);
    }
    const go = act(!provider ? 'Choose a model' : some ? 'Continue' : 'Prepare', 'go', provider ? prepareBook : () => {});
    go.className = 'primary';
    if (!provider) opensModels(go, '#askBody [data-act=go]');
    actions.append(go);
  }
  if (!preparing && some) actions.prepend(act('Delete summaries', 'delete', dropMap));
  box.append(actions);
  fitAsk();
  if (held) (box.querySelector(`[data-act="${held}"]`) || $('leaveMap')).focus({ preventScroll: true });
}
