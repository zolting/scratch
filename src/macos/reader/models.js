// The model's name opens a small menu: the one in use, recent ones and favorites, a line
// each. All models takes their place in the same menu, with a field to search them.
const modelMenu = $('models');
let bookModel = {},
  quickModels = [],
  catalogs = null,
  loadingModels = false,
  // The button the menu opened from, found again when it is drawn again, and the word
  // that is waiting for a model.
  modelsAt = '',
  modelsFor = null,
  allModels = false,
  // What was picked here, until the app confirms it.
  picked = null,
  // What another window chose while the menu was open.
  later = null;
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
  // One starred in Agents stays a favorite.
  const { favorite } = quickModels.find((m) => isModel(m, bookModel)) || {};
  quickModels = [{ ...bookModel, favorite }, ...quickModels.filter((m) => !isModel(m, bookModel))];
}
function receiveModel(model) {
  const old = modelKey(),
    mine = picked && isModel(picked, model) ? picked : null;
  // Another window chose one while this menu is open. Its button would become Send or
  // Prepare under a click meant to close it, so nothing changes until it has closed.
  if (!mine && modelsOpen()) {
    later = model;
    return;
  }
  picked = later = null;
  // Nor may the next key send: the keyboard leaves a button that changes what it does.
  const held = !mine && document.activeElement?.closest('#submitQuestion, [data-act=go], #word .foot button'),
    rest = held && (wordCard.contains(held) ? wordCard : askView === 'compose' ? question : askBody);
  useModel(model);
  rememberModel();
  if (old !== modelKey()) {
    state.generation++;
    mapError = '';
    persist();
  }
  if (askView === 'compose') drawComposer();
  else if (askView === 'map') drawMap();
  // Only a model picked here looks the word up. Another window's choice must never send
  // this book's text.
  if (word && !word.turns.length) mine?.word === word ? lookUp() : drawWord();
  if (rest) handKeyboard(rest);
  // A Return still held down opens the menu again at worst. It never prepares a book.
  if (mine) closeModels(mine.word ? wordCard : askView === 'compose' ? question : askBody.querySelector('[data-act=model]'));
}
// Agents answer one at a time. Each joins the end of the list, so nothing
// already on screen moves or loses focus.
let showCatalog = () => {};
function receiveModels({ group, done }) {
  if (done) loadingModels = false;
  catalogs ??= [];
  if (group) catalogs.push(group);
  if (modelsOpen() && allModels) showCatalog(group);
}
function findModels() {
  if (loadingModels) return;
  catalogs = null;
  loadingModels = true;
  send('models');
}
const modelsOpen = () => modelMenu.matches(':popover-open'),
  modelsButton = () => document.querySelector(modelsAt || '#modelChoice'),
  // Each once: the one in use, the last few, then the favorites starred in Agents.
  once = (list) => list.filter((m, k) => m.model && list.findIndex((x) => isModel(x, m)) === k),
  ownModels = () =>
    once([...once([bookModel, ...quickModels.filter((m) => !m.favorite)]).slice(0, 4), ...quickModels.filter((m) => m.favorite)]),
  // The whole of it, for a tooltip. The name alone may belong to two of them.
  modelTitle = () => provider + (bookModel.name === bookModel.model ? '' : '\n' + bookModel.model);
// The browser opens and closes the menu from its button, and a click outside closes it too.
function opensModels(b, at, t = null) {
  b.popoverTargetElement = modelMenu;
  b.setAttribute('aria-haspopup', 'dialog');
  b.addEventListener('click', () => {
    modelsAt = at;
    modelsFor = t;
  });
}
function openModels(at) {
  if (modelsOpen()) return;
  modelsAt = at;
  modelsFor = null;
  modelMenu.showPopover();
}
function closeModels(to = null) {
  if (!modelsOpen()) return;
  modelMenu.hidePopover();
  if (to?.getClientRects().length) handKeyboard(to);
}
function pickModel(m) {
  const t = modelsFor;
  if (isModel(m, bookModel)) {
    closeModels(modelsButton());
    return;
  }
  picked = { ...m, word: t };
  send('selectModel', { provider: m.provider, model: m.model });
}
// Another model of the same agent with the same name.
const twin = (m, all) => all.some((x) => !isModel(x, m) && x.provider === m.provider && x.name === m.name);
// One line for each model. Its agent is at the end, or what tells it from another of the
// same name.
function modelRow(m, aside, unclear = false) {
  const b = button(m.name, () => pickModel(m)),
    now = isModel(m, bookModel);
  b.replaceChildren(icon('check'), node('span', m.name), node('small', aside));
  b.className = unclear ? 'model unclear' : 'model';
  b.title = m.model;
  b.setAttribute('aria-label', [m.name, m.label, aside].filter((x, k, all) => x && all.indexOf(x) === k).join(', '));
  b.setAttribute('aria-pressed', now);
  return b;
}
function drawModels(all) {
  const own = ownModels(),
    held = modelMenu.contains(document.activeElement) ? nameOf(document.activeElement) : null;
  // With nothing used or starred yet, every model is the only place to start.
  allModels = all || !own.length;
  modelMenu.classList.toggle('all', allModels);
  modelMenu.classList.remove('none');
  const results = node('div', '', 'list'),
    foot = node('div', '', 'foot');
  foot.append(
    node(
      'small',
      modelsAt.startsWith('#askBody')
        ? 'Preparing sends the whole book to this model.'
        : 'The model sees your questions and the parts of the book they’re about.'
    )
  );
  if (allModels) drawCatalogs(results, foot, own.length > 0);
  else {
    const more = button('All models', () => {
      drawModels(true);
    });
    more.className = 'model';
    more.replaceChildren(node('i'), node('span', 'All models'), icon('next'));
    results.append(...own.map((m) => modelRow(m, twin(m, own) ? m.model : m.label, twin(m, own))));
    results.firstChild.autofocus = true;
    foot.prepend(more);
    modelMenu.replaceChildren(results, foot);
  }
  const stops = stopsIn(modelMenu);
  // The row with the keyboard keeps it when another window's choice draws them again.
  (stops.find((x) => nameOf(x) === held) || stops.find((x) => x.matches('input')) || stops[0])?.focus({ preventScroll: true });
  placeModels();
}
function drawCatalogs(results, foot, back) {
  const search = node('input'),
    head = node('div', '', 'head'),
    status = node('p'),
    again = button('Refresh', () => {
      findModels();
      search.oninput();
      search.focus();
    });
  search.id = 'modelSearch';
  search.type = 'search';
  search.autofocus = true;
  search.placeholder = 'Search models';
  search.setAttribute('aria-label', search.placeholder);
  status.setAttribute('role', 'status');
  again.title = 'Ask the installed agents again';
  if (!catalogs) findModels();
  if (back) {
    const up = button('Back', ownAgain);
    up.className = 'up';
    head.append(up, again, search);
  } else head.append(search, again);
  const words = () => search.value.trim().toLowerCase(),
    fits = (m) => [m.label, m.name, m.model].join(' ').toLowerCase().includes(words());
  showCatalog = (group) => {
    const rows = (group?.models || [])
        .map((m) => ({ provider: group.provider, label: group.label, model: m.id, name: m.name }))
        .filter(fits)
        .sort((a, b) => (b.model === group.current) - (a.model === group.current)),
      login = !rows.length && !words() && group?.login;
    if (rows.length || login) results.append(node('h3', group.label));
    if (login) results.append(node('small', login, 'login'));
    for (const m of rows) {
      const unclear = twin(m, rows) || (m.name !== m.model && !(m.label + ' ' + m.name).toLowerCase().includes(words()));
      results.append(modelRow(m, unclear ? m.model : m.model === group.current ? 'Default' : '', unclear));
    }
    const none = !loadingModels && !catalogs?.some((x) => x.models?.length || x.login);
    status.textContent = loadingModels
      ? catalogs?.length
        ? 'Checking other agents…'
        : 'Checking installed agents…'
      : results.querySelector('.model, .login')
        ? ''
        : !none
          ? 'No matching models.'
          : 'No agents found. Install Codex, Claude, OpenCode or Gemini, sign in, then refresh.';
    status.hidden = !status.textContent;
    // With nothing to search, only the message and a way to look again.
    modelMenu.classList.toggle('none', none);
    const held = document.activeElement === search;
    search.hidden = none;
    search.autofocus = !none;
    again.autofocus = none;
    results.append(status);
    again.disabled = loadingModels;
    if (none && held) again.focus();
    // The one Return picks.
    results.querySelector('.model')?.classList.add('first');
  };
  search.oninput = () => {
    const held = results.contains(document.activeElement) && nameOf(document.activeElement);
    results.replaceChildren();
    results.scrollTop = 0;
    for (const group of catalogs || []) showCatalog(group);
    showCatalog();
    if (held) ([...results.querySelectorAll('.model')].find((b) => nameOf(b) === held) || search).focus();
  };
  modelMenu.replaceChildren(head, results, foot);
  search.oninput();
}
// One step back, to the row that led here.
function ownAgain() {
  drawModels(false);
  modelMenu.querySelector('.foot button')?.focus();
}
// Over its button, or under it when the button is near the top. That edge stays put while
// the text changes.
function placeOver(box, b, wanted) {
  // It clears the whole card of a word, and stays within the sides of what its button is in.
  const card = b.closest('#word'),
    sides = (card || b.closest('#composer, .companion'))?.getBoundingClientRect() || { left: 12, right: innerWidth - 12 },
    at = (card || b).getBoundingClientRect(),
    left = Math.max(at.left, sides.left),
    right = Math.min(sides.right, innerWidth - 12),
    over = at.top - 66,
    under = innerHeight - at.bottom - 18,
    above = over >= wanted || over >= under,
    width = Math.min(300, innerWidth - 24),
    // With too little room either way it stands over its button instead.
    tight = Math.max(over, under) < wanted * 0.7;
  box.style.left = Math.max(12, Math.min(right - width, left)) + 'px';
  box.classList.toggle('over', above || tight);
  box.style.top = tight || above ? 'auto' : at.bottom + 6 + 'px';
  box.style.bottom = tight ? '12px' : above ? innerHeight - at.top + 6 + 'px' : 'auto';
  box.style.setProperty('--room', (tight ? innerHeight - 78 : above ? over : under) + 'px');
}
function placeModels() {
  const b = modelsButton(),
    at = b?.getClientRects()[0],
    box = b && askBody.contains(b) && askBody.getBoundingClientRect();
  // It leaves with its button, even one scrolled out of its panel.
  if (!at || (box && (at.bottom <= box.top || at.top >= box.bottom))) closeModels();
  else placeOver(modelMenu, b, 320);
}
function installModels() {
  paths.check = 'm5 12.5 4.5 4.5L19 7.5';
  modelMenu.addEventListener('beforetoggle', (e) => {
    if (e.newState === 'open') drawModels(false);
    else picked = null;
  });
  // Once it has closed and given the keyboard back.
  modelMenu.addEventListener('toggle', () => later && receiveModel(later));
  // Going anywhere else closes it. Drawing its rows again goes nowhere.
  modelMenu.addEventListener('focusout', (e) => {
    if (e.relatedTarget && !modelMenu.contains(e.relatedTarget) && e.relatedTarget !== modelsButton()) closeModels();
  });
  window.addEventListener('resize', () => modelsOpen() && placeModels());
  askBody.addEventListener('scroll', () => modelsOpen() && placeModels(), { passive: true });
  modelMenu.addEventListener('keydown', (e) => {
    if (e.isComposing || e.keyCode === 229 || e.metaKey) return;
    // The page under it has the same keys.
    e.stopPropagation();
    const rows = [...modelMenu.querySelectorAll('.model')],
      search = modelMenu.querySelector('input'),
      step = { ArrowDown: 1, ArrowUp: -1 }[e.key],
      k = rows.indexOf(document.activeElement),
      stops = stopsIn(modelMenu).filter((x) => !x.disabled);
    // Past the last one is the first again. The rest of the window is behind it.
    if (e.key === 'Tab') stops.at((stops.indexOf(document.activeElement) + (e.shiftKey ? -1 : 1)) % stops.length)?.focus();
    else if (step) (rows[k + step] || (step < 0 && search) || document.activeElement).focus();
    else if (e.key === 'Enter' && e.target === search) {
      if (search.value.trim() && !e.repeat) rows[0]?.click();
    } else return;
    e.preventDefault();
  });
  // Escape takes one step, before anything under the menu hears it.
  document.addEventListener(
    'keydown',
    (e) => {
      if (e.key !== 'Escape' || e.isComposing || !modelsOpen()) return;
      e.preventDefault();
      e.stopImmediatePropagation();
      if (allModels && ownModels().length) ownAgain();
      else closeModels(modelsButton());
    },
    true
  );
}
