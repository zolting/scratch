// The Tail continues the selected line with its actions. Geometry is read only
// after WebKit commits the selection. Previews never touch saved state.
const tail = $('selection'),
  tailLabel = $('selectionLabel'),
  tailTip = $('selectionTip'),
  tailTrace = $('selectionTrace'),
  tailShape = { height: 30, button: 32, ends: 18, gap: 4, edge: 8 };
// Caret icons as an outline and a solid accent, on a 20 unit grid.
const tailIcons = {
  highlight: [
    'M12.1 2.3L17.2 7.4 11 12.9H6.6V8.5Z',
    'M2.9 15.6H17.3Q18.1 15.6 17.85 16.35L17.35 17.85Q17.1 18.6 16.3 18.6H2.9Q2.1 18.6 2.1 17.8V16.4Q2.1 15.6 2.9 15.6Z',
  ],
  note: [
    'M4.1 6.4V14.5Q4.1 17.7 7.3 17.7H12.9Q16.1 17.7 16.1 14.5V5.5Q16.1 2.3 12.9 2.3H10.3 M7.7 11H12.4 M7.7 14H10.3',
    'M2.7 3.91Q2.7 3.26 3.35 2.91L6.55 1.75Q7.2 1.4 7.2 2.05V6.34Q7.2 6.99 6.55 7.34L3.35 8.5Q2.7 8.85 2.7 8.2Z',
  ],
  quote: [
    '',
    'M8.1 3.5Q2 5.2 2 11V15.7H8.6V9.5H5.4Q5.6 6.75 8.7 5.65Z M17.1 3.5Q11 5.2 11 11V15.7H17.6V9.5H14.4Q14.6 6.75 17.7 5.65Z',
  ],
  copy: [
    'M9 6.9H14.8Q17.5 6.9 17.5 9.6V14L14 17.5H9Q6.4 17.5 6.4 14.9V9.5Q6.4 6.9 9 6.9Z',
    'M4.1 1.55H10.6Q13.5 1.55 13.5 4.5V4.95H8.7Q3.95 4.95 3.95 9.5V13.6Q1.15 13.5 1.15 10.7V4.5Q1.15 1.55 4.1 1.55Z M13 17.55V14.8Q13 13 14.8 13H17.65Z',
  ],
  define: [
    'M16.2 13.4V2.4H6.6Q3.8 2.4 3.8 5.2V15.4Q3.8 17.6 6 17.6H16.2M3.8 15.4Q3.8 13.4 6 13.4H16.2',
    'M7.6 6.1Q7.6 5.3 8.4 5.3H12.4Q13.2 5.3 12.95 6.05L12.3 8.1Q12.05 8.85 11.25 8.85H8.4Q7.6 8.85 7.6 8.05Z',
  ],
  ask: [
    'M9 2.75H11.6Q18.35 2.75 18.35 9.25Q18.35 15.75 11.6 15.75H8.5L3.4 18.3 4.2 13.95Q1.65 12.25 1.65 9.25Q1.65 2.75 9 2.75ZM6 9.25H9.3',
    'M11.1 7.92Q11.1 7.27 11.75 6.92L13.45 6Q14.1 5.65 14.1 6.3V10.58Q14.1 11.23 13.45 11.58L11.75 12.5Q11.1 12.85 11.1 12.2Z',
  ],
};
let tailDragging = false,
  tailFrame = 0,
  tailSpot = null,
  tailPage = null,
  tailHover = null;
function tailIcon(key) {
  const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
  svg.setAttribute('viewBox', '0 0 20 20');
  svg.setAttribute('aria-hidden', 'true');
  for (const [i, d] of tailIcons[key].entries()) {
    if (!d) continue;
    const p = document.createElementNS(svg.namespaceURI, 'path');
    p.setAttribute('d', d);
    p.setAttribute('class', i ? 'solid' : 'outline');
    svg.append(p);
  }
  return svg;
}
// Labels stay out of the layout until an action is hovered or focused.
function tailButton(key, label, action, keys) {
  const b = node('button');
  b.type = 'button';
  b.dataset.action = key;
  b.setAttribute('aria-label', label);
  if (keys) b.setAttribute('aria-keyshortcuts', keys);
  b.append(tailIcon(key));
  b.onclick = action;
  tailLabel.before(b);
  return b;
}
function installSelectionMenu() {
  document.addEventListener(
    'pointerdown',
    (e) => {
      if (e.button !== 0 || tail.contains(e.target)) return;
      tailDragging = true;
      hideTail();
    },
    true
  );
  window.addEventListener(
    'pointerup',
    () => {
      if (!tailDragging) return;
      tailDragging = false;
      cancelAnimationFrame(tailFrame);
      placeTail();
    },
    true
  );
  function cancel() {
    tailDragging = false;
    cancelAnimationFrame(tailFrame);
    tailFrame = 0;
    hideTail();
  }
  window.addEventListener('pointercancel', cancel);
  window.addEventListener('blur', cancel);
  window.addEventListener('focus', moveTail);
  document.addEventListener('selectionchange', moveTail);
  view.addEventListener('scroll', moveTail, true);
  window.addEventListener('resize', moveTail);
  tail.onmousedown = (e) => e.preventDefault();
  tail.addEventListener('pointerover', (e) => {
    const b = e.target.closest('button');
    if (b === tailHover) return;
    tailHover = b;
    describeTail();
  });
  tail.addEventListener('pointerleave', () => {
    tailHover = null;
    describeTail();
  });
  tail.addEventListener('focusin', () => {
    // Focusing a button clears the book's selection in WebKit.
    if (getSelection().isCollapsed && tailPage) {
      getSelection().removeAllRanges();
      getSelection().addRange(tailPage.range.cloneRange());
    }
    describeTail();
  });
  tail.addEventListener('focusout', () => queueMicrotask(describeTail));
  tail.addEventListener('keydown', (e) => {
    const list = Array.from(tail.querySelectorAll('button:not([hidden])')),
      i = list.indexOf(e.target),
      to = { ArrowLeft: i - 1, ArrowRight: i + 1, Home: 0, End: list.length - 1 }[e.key];
    if (i < 0 || to === undefined) return;
    e.preventDefault();
    list[(to + list.length) % list.length].focus();
  });
}
function moveTail() {
  if (trialEnd && !getSelection().isCollapsed) endTrial();
  if (!tail.hidden && getSelection().isCollapsed) hideTail();
  if (!tailDragging && !tailFrame) tailFrame = requestAnimationFrame(placeTail);
}
function hideTail() {
  clearPreview();
  tailHover = tailSpot = tailPage = null;
  const focused = tail.contains(document.activeElement);
  tail.hidden = true;
  if (focused && getSelection().isCollapsed) view.focus({ preventScroll: true });
}
function overlaps(a, b) {
  return a.left < b.right && a.right > b.left && a.top < b.bottom && a.bottom > b.top;
}
// WebKit paints a selected line from the glyphs above it in the same paragraph
// down to its own. A first line starts at its own glyphs.
function paintedTop(t, r) {
  let block = t.parentElement;
  while (getComputedStyle(block).display.startsWith('inline')) block = block.parentElement;
  const lead = parseFloat(getComputedStyle(block).lineHeight) || r.height,
    part = Array.from(block.getClientRects()).find((q) => r.left >= q.left - 1 && r.left <= q.right + 1);
  return part && r.bottom - lead < part.top + r.height / 2 ? r.top : Math.min(r.top, r.bottom - lead);
}
// Text, figures and controls now on screen. Selected text uses its painted
// fill. Other text uses its glyph box, less the empty space above the letters.
function readPage(range) {
  const v = view.getBoundingClientRect(),
    part = new Range(),
    chunks = new Set(),
    page = { selected: [], blocked: [], holders: new Set() };
  // The elements whose selection color shows here: the text, and what spans the gaps.
  const top = range.commonAncestorContainer,
    stop = top.nodeType === 1 ? top : top.parentElement;
  const hold = (el) => {
    for (; el && el !== book && !page.holders.has(el); el = el.parentElement) {
      page.holders.add(el);
      if (el === stop) break;
    }
  };
  const shown = (r) =>
    r.width > 0 && r.height > 0 && r.right > v.left && r.left < v.right && r.bottom > v.top && r.top < v.bottom;
  for (let k = firstRun(); k < runs.length; k++) {
    const t = runs[k].t;
    part.selectNodeContents(t);
    const b = part.getBoundingClientRect();
    if (prefs.pages ? b.left >= v.right : b.top >= v.bottom) break;
    chunks.add(t.parentElement.closest('.chunk'));
    const region = t.parentElement.closest('pre,table')?.getBoundingClientRect();
    const inside = (r) => shown(r) && (!region || overlaps(r, region));
    for (const r of part.getClientRects())
      if (inside(r))
        page.blocked.push({
          left: r.left,
          right: r.right,
          top: r.top + r.height * 0.15,
          bottom: r.bottom - r.height * 0.05,
        });
    if (!range.intersectsNode(t)) continue;
    hold(t.parentElement);
    if (t === range.startContainer) part.setStart(t, range.startOffset);
    if (t === range.endContainer) part.setEnd(t, range.endOffset);
    for (const r of part.getClientRects()) {
      if (!inside(r)) continue;
      page.rtl = getComputedStyle(t.parentElement).direction === 'rtl';
      page.selected.push({
        left: Math.max(r.left, region?.left ?? r.left),
        right: Math.min(r.right, region?.right ?? r.right),
        top: paintedTop(t, r),
        bottom: r.bottom,
      });
    }
  }
  for (const c of chunks)
    for (const img of c?.querySelectorAll('img') || []) {
      page.blocked.push(img.getBoundingClientRect());
      if (range.intersectsNode(img)) hold(img);
    }
  for (const el of document.querySelectorAll('header button, footer button, #heading, #warning:not([hidden]), .panel.docked'))
    page.blocked.push(el.getBoundingClientRect());
  page.blocked.push(...page.selected);
  return page;
}
// Runs on one visual line, including small superscripts.
function sameLine(all, r) {
  const mid = (q) => (q.top + q.bottom) / 2;
  const line = all.filter(
    (q) => (mid(q) > r.top && mid(q) < r.bottom) || (mid(r) > q.top && mid(r) < q.bottom)
  );
  return {
    left: Math.min(...line.map((q) => q.left)),
    right: Math.max(...line.map((q) => q.right)),
    top: Math.min(...line.map((q) => q.top)),
    bottom: Math.max(...line.map((q) => q.bottom)),
  };
}
function placeTail() {
  tailFrame = 0;
  const s = getSelection();
  if (
    tailDragging ||
    !doc ||
    sketch ||
    openPanel()?.classList.contains('docked') === false ||
    !s.rangeCount ||
    s.isCollapsed ||
    !book.contains(s.anchorNode) ||
    !book.contains(s.focusNode)
  ) {
    hideTail();
    return;
  }
  const range = s.getRangeAt(0),
    page = readPage(range);
  if (!page.selected.length) {
    hideTail();
    return;
  }
  tail
    .querySelector('[data-action=highlight]')
    .setAttribute('aria-label', findMark('Highlight', selection()) ? 'Remove highlight' : 'Highlight');
  // Recovery can only copy. Nothing else here would be saved.
  const offered = {
    copy: true,
    ask: !readOnly && !state.disabled,
    define: !readOnly && !state.disabled && definable(selection()),
  };
  for (const b of tail.querySelectorAll('button')) b.hidden = !(offered[b.dataset.action] ?? !readOnly);
  const { height, button: cell, ends, gap, edge } = tailShape,
    width = ends + cell * tail.querySelectorAll('button:not([hidden])').length,
    v = view.getBoundingClientRect(),
    first = sameLine(page.selected, page.selected[0]),
    last = sameLine(page.selected, page.selected.at(-1)),
    backwards = s.focusNode === range.startContainer && s.focusOffset === range.startOffset;
  const box = (left, top) => ({ left, top, right: left + width, bottom: top + height });
  const clear = (b) =>
    b.left >= edge && b.right <= innerWidth - edge && !page.blocked.some((r) => overlaps(b, r));
  const pin = (x) => Math.max(edge, Math.min(innerWidth - width - edge, x));
  // Continue the last line. Leave a sliver of paper under a longer line above.
  const mid = (last.top + last.bottom) / 2,
    over = (all) => all.filter((r) => (r.top + r.bottom) / 2 < last.top && r.right > last.right + gap);
  let spot = box(
      last.right + gap,
      Math.max(
        mid - height / 2,
        ...over(page.selected).map((r) => r.bottom + 1),
        ...over(page.blocked).map((r) => Math.min(r.bottom, mid))
      )
    ),
    place = 'line';
  if (backwards || page.rtl || spot.top < v.top - edge || spot.bottom > v.bottom + edge || !clear(spot)) {
    // Otherwise prefer empty paper near the end being dragged, above then below.
    // Failing that, cover words already read. Never the selection or what follows.
    const above = Math.max(first.top, v.top) - gap - height,
      below = Math.min(last.bottom, v.bottom) + gap,
      wish = pin(backwards ? first.left : last.right - width + 24);
    const opening = (top) =>
      [wish, ...page.blocked.flatMap((r) => [r.right + 8, r.left - width - 8])]
        .filter((x) => Math.abs(x - wish) <= 200 && clear(box(x, top)))
        .sort((a, b) => Math.abs(a - wish) - Math.abs(b - wish))[0];
    const up = opening(above),
      down = up === undefined ? opening(below) : undefined;
    place = down === undefined ? 'above' : 'below';
    spot = down === undefined ? box(up ?? wish, above) : box(down, below);
  }
  tailPage = { ...page, first, last, range: range.cloneRange() };
  tailSpot = { ...spot, place };
  const snap = (x) => Math.round(x * devicePixelRatio) / devicePixelRatio;
  tail.style.left = snap(spot.left) + 'px';
  tail.style.top = snap(spot.top) - 1 + 'px';
  tail.dataset.place = place;
  tail.hidden = false;
  describeTail();
}
let trialed = new Set(),
  trialEnd = 0;
// Restoring the selection color can lay out a list again. Without a selection
// there is nothing to restore yet, so a click paints its result first.
function endTrial() {
  clearTimeout(trialEnd);
  trialEnd = 0;
  for (const el of trialed) el.classList.remove('trial');
  trialed = new Set();
}
function clearPreview() {
  tailLabel.hidden = tailTip.hidden = tailTrace.hidden = true;
  if (!trialed.size) return;
  CSS.highlights?.delete('trial');
  if (!getSelection().isCollapsed) endTrial();
  else trialEnd ||= setTimeout(endTrial, 300);
}
// Name the action beside the icons. Use a separate label when the line is tight.
function describeTail() {
  clearPreview();
  if (tail.hidden || !tailSpot) return;
  const focused = document.activeElement,
    b = tailHover || (tail.contains(focused) && focused.matches(':focus-visible') ? focused : null);
  if (!b || b.hidden) return;
  const key = b.dataset.action,
    words = b.getAttribute('aria-label'),
    shortcut = key === 'quote' && targetName ? '⌘ ↩' : '',
    { edge } = tailShape;
  const fits = () => {
    const wide = { ...tailSpot, right: tailSpot.left + tail.offsetWidth };
    return (
      wide.right <= innerWidth - edge &&
      !tailPage.blocked.some((r) => overlaps(wide, r))
    );
  };
  tailLabel.replaceChildren(node('span', words), ...(shortcut ? [node('kbd', shortcut)] : []));
  tailLabel.hidden = false;
  if (!fits() && shortcut) tailLabel.lastChild.remove();
  if (!fits()) {
    tailLabel.hidden = true;
    showTip(b, words, shortcut);
  }
  previewAction(key);
}
function showTip(b, words, shortcut) {
  tailTip.replaceChildren(node('span', words), ...(shortcut ? [node('kbd', shortcut)] : []));
  tailTip.hidden = false;
  const { edge, height } = tailShape,
    w = tailTip.offsetWidth,
    h = tailTip.offsetHeight,
    { first, last, selected, blocked } = tailPage,
    spot = tailSpot,
    at = b.getBoundingClientRect(),
    x = Math.max(edge, Math.min(innerWidth - w - edge, (at.left + at.right - w) / 2)),
    beside = spot.top + (height - h) / 2;
  const options = [
    [x, Math.min(first.top, spot.top) - h - 5, selected],
    [x, Math.max(last.bottom, spot.bottom) + 5, blocked],
    [spot.left - w - 5, beside, blocked],
    [spot.right + 5, beside, blocked],
  ];
  const [left, top] = options.find(([l, t, avoid]) => {
    const r = { left: l, top: t, right: l + w, bottom: t + h };
    return (
      l >= edge &&
      r.right <= innerWidth - edge &&
      t >= edge &&
      r.bottom <= innerHeight - edge &&
      !avoid.some((q) => overlaps(r, q))
    );
  }) || [x, Math.min(innerHeight - h - edge, spot.bottom + 5)];
  tailTip.style.left = Math.round(left) + 'px';
  tailTip.style.top = Math.round(top) + 'px';
}
function placeTrace(key) {
  const { first } = tailPage,
    v = view.getBoundingClientRect();
  tailTrace.replaceChildren(tailIcon(key));
  tailTrace.hidden = false;
  tailTrace.style.left =
    Math.round(Math.max(4, v.left + slid + (view.clientWidth - book.clientWidth) / 2 - 35)) + 'px';
  tailTrace.style.top = Math.round((first.top + first.bottom) / 2 - 10) + 'px';
}
// The quote arrived. Its mark stays in the margin for a moment, off the text.
function landQuote() {
  if (!tailPage) return;
  placeTrace('quote');
  tailTrace.classList.remove('landed');
  void tailTrace.offsetWidth;
  tailTrace.classList.add('landed');
  tailTrace.onanimationend = () => tailTrace.classList.remove('landed');
}
// Show what an action would leave behind, only when it would leave something.
function previewAction(key) {
  if (key === 'highlight' && CSS.highlights && !findMark('Highlight', selection())) {
    // Only the selected elements on this page change, never the whole book.
    endTrial();
    trialed = new Set(tailPage.holders);
    for (const el of trialed) el.classList.add('trial');
    drawHighlight('trial', [tailPage.range]);
  }
  if (key === 'note' || (key === 'quote' && targetName)) placeTrace(key);
}
