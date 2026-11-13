// StickyBar renderer: list, editor and settings views over a plain-JSON store.
'use strict';

const api = window.sticky;
const ICON = window.ICON;
const app = document.getElementById('app');
const toastEl = document.getElementById('toast');

const COLORS = ['yellow', 'orange', 'pink', 'purple', 'blue', 'green', 'gray'];
const colorName = (c) => (c === 'gray' ? 'Grey' : c[0].toUpperCase() + c.slice(1));
const SHORTCUTS = [
  ['Control+Alt+N', 'Ctrl+Alt+N'],
  ['Control+Shift+Space', 'Ctrl+Shift+Space'],
  ['Alt+Shift+N', 'Alt+Shift+N'],
  ['Control+Alt+J', 'Ctrl+Alt+J'],
  ['', 'None'],
];
const DEFAULT_SETTINGS = {
  textScale: 1,
  highContrast: false,
  panelGlass: 1,
  noteOpacity: 1,
  defaultColor: 'yellow',
  shortcut: 'Control+Alt+N',
};

const state = {
  notes: [],
  settings: { ...DEFAULT_SETTINGS },
  route: { name: 'list' },
  showArchived: false,
  search: '',
  sys: { acrylic: false, highContrast: false, version: '1.0.0' },
  expanded: false,
};

// ---------- Helpers ----------

const $ = (sel, el = document) => el.querySelector(sel);
const esc = (s) => String(s).replace(/[&<>"']/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;', "'": '&#39;' }[c]));
const uid = () => crypto.randomUUID();
const byId = (id) => state.notes.find((n) => n.id === id);

const filled = (n) => n.items.filter((i) => i.text.trim());
const progress = (n) => { const f = filled(n); return { done: f.filter((i) => i.done).length, total: f.length }; };
const isComplete = (n) => { const p = progress(n); return n.kind === 'checklist' && p.total > 0 && p.done === p.total; };
const isBlank = (n) => !n.title.trim() && !n.body.trim() && n.items.every((i) => !i.text.trim());
const matches = (n, q) => {
  q = q.trim().toLowerCase();
  if (!q) return true;
  return n.title.toLowerCase().includes(q) || n.body.toLowerCase().includes(q)
    || n.items.some((i) => i.text.toLowerCase().includes(q));
};
const sorted = (list) => [...list].sort((a, b) => b.modifiedAt - a.modifiedAt);
const shortcutLabel = () => (SHORTCUTS.find(([a]) => a === state.settings.shortcut) || SHORTCUTS[0])[1];

const rtf = new Intl.RelativeTimeFormat('en', { numeric: 'auto' });
function edited(ts) {
  const s = (Date.now() - ts) / 1000;
  if (s < 60) return 'Edited just now';
  if (s < 3600) return `Edited ${rtf.format(-Math.floor(s / 60), 'minute')}`;
  if (s < 86400) return `Edited ${rtf.format(-Math.floor(s / 3600), 'hour')}`;
  if (s < 86400 * 7) return `Edited ${rtf.format(-Math.floor(s / 86400), 'day')}`;
  return `Edited ${new Date(ts).toLocaleDateString(undefined, { day: 'numeric', month: 'short', year: 'numeric' })}`;
}

function newNote(kind = 'text', fields = {}) {
  const now = Date.now();
  return {
    id: uid(), title: '', body: '', kind, color: state.settings.defaultColor,
    items: kind === 'checklist' ? [{ id: uid(), text: '', done: false }] : [],
    pinned: false, archived: false, createdAt: now, modifiedAt: now, ...fields,
  };
}

// ---------- Persistence (debounced; flushed when the panel hides or the app quits) ----------

let saveTimer = null;
function persist() {
  clearTimeout(saveTimer);
  saveTimer = setTimeout(flush, 250);
}
function flush() {
  clearTimeout(saveTimer);
  saveTimer = null;
  return api.save({ version: 1, notes: state.notes, settings: state.settings });
}
function touch(n) {
  n.modifiedAt = Date.now();
  persist();
}

// ---------- Appearance ----------

function applyAppearance() {
  const s = state.settings;
  const root = document.documentElement.style;
  root.setProperty('--scale', s.textScale);
  root.setProperty('--note-alpha', s.noteOpacity);
  root.setProperty('--panel-solid', state.sys.acrylic ? 1 - s.panelGlass : 1);
  document.body.classList.toggle('hc', s.highContrast || state.sys.highContrast);
  document.body.classList.toggle('expanded', state.expanded);
}

// ---------- Navigation ----------

let animClass = '';

function discardBlankEditing() {
  const r = state.route;
  if (r.name !== 'editor') return;
  const n = byId(r.id);
  if (n && isBlank(n)) {
    state.notes = state.notes.filter((x) => x !== n);
    persist();
  }
}

function go(route, { back = false } = {}) {
  discardBlankEditing();
  state.route = route;
  animClass = back ? 'from-left' : '';
  render();
}

function createNote(kind = 'text') {
  discardBlankEditing();
  const n = newNote(kind);
  state.notes.unshift(n);
  state.showArchived = false;
  state.search = '';
  persist();
  state.route = { name: 'editor', id: n.id, focusTitle: true };
  animClass = '';
  render();
}

function focusSearch() {
  if (state.route.name !== 'list') go({ name: 'list' }, { back: true });
  requestAnimationFrame(() => $('#search')?.focus());
}

function handleEscape() {
  if (state.route.name !== 'list') return go({ name: 'list' }, { back: true });
  if (state.search) {
    state.search = '';
    $('#search').value = '';
    return renderListBody();
  }
  if (state.expanded) return setExpanded(false);
  api.hide();
}

async function setExpanded(on) {
  state.expanded = await api.setFullScreen(on);
  applyAppearance();
  render();
}

// ---------- Toast ----------

let toastTimer = null;
function toast(message, undo) {
  toastEl.innerHTML = `<span>${esc(message)}</span>${undo ? '<button id="undo">Undo</button>' : ''}`;
  toastEl.classList.add('show');
  if (undo) $('#undo').onclick = () => { undo(); hideToast(); };
  clearTimeout(toastTimer);
  toastTimer = setTimeout(hideToast, 4000);
}
function hideToast() { toastEl.classList.remove('show'); }

// ---------- Note actions ----------

function refresh() {
  if (state.route.name === 'list') renderListBody();
  else render();
}

function togglePin(n) { n.pinned = !n.pinned; persist(); refresh(); }

function setColor(n, color) {
  n.color = color;
  persist();
  if (state.route.name === 'editor') {
    const view = $('.editor');
    view.className = view.className.replace(/c-\w+/, `c-${color}`);
    $('#eDots').innerHTML = dotsHTML(color);
  } else refresh();
}

function duplicate(n) {
  const copy = newNote(n.kind, {
    title: n.title.trim() ? `${n.title} copy` : '', body: n.body, color: n.color, archived: n.archived,
    items: n.items.map((i) => ({ ...i, id: uid() })),
  });
  state.notes.unshift(copy);
  persist();
  refresh();
  toast('Note duplicated');
}

function toggleArchive(n) {
  const archiving = !n.archived;
  n.archived = archiving;
  if (archiving) n.pinned = false;
  persist();
  if (state.route.name === 'editor' && state.route.id === n.id) go({ name: 'list' }, { back: true });
  else refresh();
  toast(archiving ? 'Note archived' : 'Note restored', () => { n.archived = !archiving; persist(); refresh(); });
}

function remove(n) {
  const index = state.notes.indexOf(n);
  state.notes.splice(index, 1);
  persist();
  if (state.route.name === 'editor' && state.route.id === n.id) {
    state.route = { name: 'list' };
    animClass = 'from-left';
    render();
  } else refresh();
  toast('Note deleted', () => { state.notes.splice(index, 0, n); persist(); refresh(); });
}

function convert(n) {
  if (n.kind === 'text') {
    const lines = n.body.split(/\r?\n/).map((l) => l.trim().replace(/^([-*•]|\[[ xX]?\])\s*/, '')).filter(Boolean);
    n.items = (lines.length ? lines : ['']).map((text) => ({ id: uid(), text, done: false }));
    n.body = '';
    n.kind = 'checklist';
  } else {
    n.body = n.items.map((i) => i.text).filter((t) => t.trim()).join('\n');
    n.items = [];
    n.kind = 'text';
  }
  touch(n);
  refresh();
}

function clearCompleted(n) {
  n.items = n.items.filter((i) => !i.done);
  touch(n);
  refresh();
}

function toggleItem(n, itemId) {
  const item = n.items.find((i) => i.id === itemId);
  if (!item) return;
  item.done = !item.done;
  touch(n);
}

async function openMenu(n) {
  const action = await api.noteMenu({
    archived: n.archived, pinned: n.pinned, kind: n.kind, color: n.color, hasDone: n.items.some((i) => i.done),
  });
  if (!action || !byId(n.id)) return;
  if (action === 'pin') togglePin(n);
  else if (action === 'duplicate') duplicate(n);
  else if (action.startsWith('color:')) setColor(n, action.slice(6));
  else if (action === 'convert') convert(n);
  else if (action === 'clear') clearCompleted(n);
  else if (action === 'archive') toggleArchive(n);
  else if (action === 'delete') remove(n);
}

// ---------- Rendering ----------

function render() {
  applyAppearance();
  const r = state.route;
  if (r.name === 'editor') renderEditor();
  else if (r.name === 'settings') renderSettings();
  else renderList();
}

const expandButton = () => (state.expanded
  ? `<button class="ib" id="expand" title="Exit full screen (F11)">${ICON.shrink}</button>`
  : `<button class="ib" id="expand" title="Full screen (F11)">${ICON.expand}</button>`);

function bindExpand() {
  const b = $('#expand');
  if (b) b.onclick = () => setExpanded(!state.expanded);
}

// List

function renderList() {
  app.innerHTML = `
    <section class="view list ${animClass}">
      <header class="hdr">
        <div class="logo">${ICON.note}</div>
        <h1>StickyBar</h1>
        <span class="sp"></span>
        <button class="ib" id="newList" title="New checklist (Ctrl+Shift+N)">${ICON.list}</button>
        <button class="ib" id="newNote" title="New note (Ctrl+N)">${ICON.compose}</button>
        ${expandButton()}
        <button class="ib" id="openSettings" title="Settings (Ctrl+,)">${ICON.gear}</button>
      </header>
      <label class="search">
        ${ICON.search}
        <input id="search" placeholder="Search notes" value="${esc(state.search)}" spellcheck="false" aria-label="Search notes">
        <span id="searchEnd"></span>
      </label>
      <nav class="tabs" id="tabs"></nav>
      <div class="scroll" id="scroll"></div>
      <footer class="foot" id="foot"></footer>
    </section>`;

  $('#newList').onclick = () => createNote('checklist');
  $('#newNote').onclick = () => createNote();
  $('#openSettings').onclick = () => go({ name: 'settings' });
  bindExpand();
  $('#search').oninput = (e) => { state.search = e.target.value; renderListBody(); };
  $('#tabs').onclick = (e) => {
    const tab = e.target.closest('[data-tab]');
    if (!tab) return;
    state.showArchived = tab.dataset.tab === 'archived';
    renderListBody();
  };
  bindCards($('#scroll'));
  renderListBody();
}

function renderListBody() {
  const scroll = $('#scroll');
  if (!scroll) return;
  const active = state.notes.filter((n) => !n.archived);
  const archived = state.notes.filter((n) => n.archived);
  const scoped = sorted(state.showArchived ? archived : active);
  const visible = scoped.filter((n) => matches(n, state.search));
  const pinned = state.showArchived ? [] : visible.filter((n) => n.pinned);
  const others = state.showArchived ? visible : visible.filter((n) => !n.pinned);

  $('#tabs').innerHTML = `
    <button class="tab ${state.showArchived ? '' : 'on'}" data-tab="notes">Notes <span>${active.length}</span></button>
    <button class="tab ${state.showArchived ? 'on' : ''}" data-tab="archived">Archived <span>${archived.length}</span></button>`;

  $('#searchEnd').innerHTML = state.search
    ? `<button class="clear" id="clearSearch" title="Clear search (Esc)">${ICON.x}</button>`
    : '<kbd>Ctrl F</kbd>';
  const clear = $('#clearSearch');
  if (clear) clear.onclick = (e) => { e.preventDefault(); state.search = ''; $('#search').value = ''; renderListBody(); $('#search').focus(); };

  if (!visible.length) {
    const searching = !!state.search.trim();
    const [icon, title, sub] = searching
      ? [ICON.search, 'No results', `Nothing matches “${esc(state.search.trim())}”.`]
      : state.showArchived
        ? [ICON.note, 'Archive is empty', 'Archive finished notes to keep your list tidy.']
        : [ICON.note, 'No notes yet', 'Press Ctrl+N to jot something down.'];
    scroll.innerHTML = `<div class="empty">${icon}<h2>${title}</h2><p>${sub}</p>
      ${!searching && !state.showArchived ? '<button class="primary" id="emptyNew">New Note</button>' : ''}</div>`;
    const b = $('#emptyNew');
    if (b) b.onclick = () => createNote();
  } else {
    let html = '';
    if (pinned.length) {
      html += `<div class="label">Pinned</div><div class="grid">${pinned.map((n) => cardHTML(n)).join('')}</div>`;
      if (others.length) html += '<div class="label">Notes</div>';
    }
    if (others.length) html += `<div class="grid">${others.map((n) => cardHTML(n)).join('')}</div>`;
    scroll.innerHTML = html;
  }

  const count = visible.length;
  $('#foot').innerHTML = `<span>${count} ${state.showArchived ? 'archived' : count === 1 ? 'note' : 'notes'}</span>
    <span class="sp"></span>${state.settings.shortcut ? `<span class="hint">Toggle</span><kbd>${shortcutLabel()}</kbd>` : ''}`;
}

function cardHTML(n, { preview = false } = {}) {
  const title = n.title.trim()
    ? `<h3>${esc(n.title)}</h3>`
    : `<h3 class="muted">${n.kind === 'checklist' ? 'Checklist' : 'Untitled'}</h3>`;

  let body = '';
  if (n.kind === 'text' && n.body.trim()) {
    body = `<p class="prev">${esc(n.body.trim())}</p>`;
  } else if (n.kind === 'checklist') {
    const f = filled(n);
    if (f.length) {
      body = `<div class="items">${f.slice(0, 4).map((i) => `
        <div class="ci ${i.done ? 'done' : ''}">
          <button class="check ${i.done ? 'on' : ''}" data-toggle="${i.id}" aria-label="${i.done ? 'Completed' : 'Not completed'}">${ICON.check}</button>
          <span>${esc(i.text)}</span>
        </div>`).join('')}
        ${f.length > 4 ? `<div class="more">+${f.length - 4} more</div>` : ''}</div>`;
    }
  }

  let status = '';
  if (n.kind === 'checklist') {
    const p = progress(n);
    if (isComplete(n) && !n.archived) status = `<button class="done-btn" data-act="archive" title="Every item is ticked. Archive this note.">${ICON.doneCircle}Done · Archive</button>`;
    else if (p.total) status = `<span class="count">${p.done}/${p.total}</span>`;
  }

  return `
    <article class="card c-${n.color}" data-id="${n.id}" ${preview ? '' : 'tabindex="0"'} aria-label="${esc(n.title.trim() || 'Untitled note')}">
      <div class="card-h">
        ${title}
        ${n.pinned ? `<span class="pin-mark">${ICON.pinFilled}</span>` : ''}
        ${preview ? '' : `<div class="card-actions">
          ${n.archived ? '' : `<button class="ib" data-act="pin" title="${n.pinned ? 'Unpin' : 'Pin'}">${ICON.pin}</button>`}
          <button class="ib" data-act="menu" title="More">${ICON.more}</button>
        </div>`}
      </div>
      ${body}
      <div class="card-f"><time data-ts="${n.modifiedAt}">${edited(n.modifiedAt)}</time><span class="sp"></span>${status}</div>
    </article>`;
}

function bindCards(container) {
  container.onclick = (e) => {
    const card = e.target.closest('.card');
    if (!card) return;
    const n = byId(card.dataset.id);
    if (!n) return;
    const toggle = e.target.closest('[data-toggle]');
    const act = e.target.closest('[data-act]')?.dataset.act;
    if (toggle) { toggleItem(n, toggle.dataset.toggle); renderListBody(); }
    else if (act === 'pin') togglePin(n);
    else if (act === 'menu') openMenu(n);
    else if (act === 'archive') toggleArchive(n);
    else go({ name: 'editor', id: n.id });
  };
  container.oncontextmenu = (e) => {
    const card = e.target.closest('.card');
    if (!card) return;
    e.preventDefault();
    const n = byId(card.dataset.id);
    if (n) openMenu(n);
  };
  container.onkeydown = (e) => {
    const card = e.target.closest('.card');
    if (card && e.target === card && e.key === 'Enter') go({ name: 'editor', id: card.dataset.id });
  };
}

// Editor

const dotsHTML = (selected) => COLORS.map((c) => `
  <button class="dot c-${c} ${c === selected ? 'on' : ''}" data-color="${c}" title="${colorName(c)}" aria-label="${colorName(c)}" aria-pressed="${c === selected}"><i></i></button>`).join('');

function renderEditor() {
  const n = byId(state.route.id);
  if (!n) { state.route = { name: 'list' }; return render(); }

  app.innerHTML = `
    <section class="view editor c-${n.color} ${animClass}">
      <div class="tb">
        <button class="back" id="back" title="Back (Esc)">${ICON.back}<span>${n.archived ? 'Archived' : 'Notes'}</span></button>
        <span class="sp"></span>
        ${n.archived ? '' : `<button class="ib" id="ePin" title="${n.pinned ? 'Unpin' : 'Pin to top'}">${n.pinned ? ICON.pinFilled : ICON.pin}</button>`}
        <button class="ib" id="eConvert" title="${n.kind === 'checklist' ? 'Convert to text' : 'Convert to checklist'}">${n.kind === 'checklist' ? ICON.text : ICON.list}</button>
        ${expandButton()}
        <button class="ib" id="eMenu" title="More">${ICON.more}</button>
      </div>
      <div class="ebody">
        <input id="eTitle" class="etitle" placeholder="Title" value="${esc(n.title)}" aria-label="Title">
        ${n.kind === 'text'
          ? `<textarea id="eText" class="etext" placeholder="Start typing…" aria-label="Note">${esc(n.body)}</textarea>`
          : '<div class="checklist" id="cl"></div>'}
      </div>
      <div id="banner"></div>
      <footer class="efoot"><div class="dots" id="eDots">${dotsHTML(n.color)}</div><time id="eTime"></time></footer>
    </section>`;

  $('#back').onclick = () => go({ name: 'list' }, { back: true });
  const pin = $('#ePin');
  if (pin) pin.onclick = () => togglePin(n);
  $('#eConvert').onclick = () => convert(n);
  $('#eMenu').onclick = () => openMenu(n);
  bindExpand();
  $('#eDots').onclick = (e) => { const d = e.target.closest('[data-color]'); if (d) setColor(n, d.dataset.color); };

  const title = $('#eTitle');
  title.oninput = () => { n.title = title.value; touch(n); updateEditorMeta(n); };
  title.onkeydown = (e) => {
    if (e.key !== 'Enter') return;
    e.preventDefault();
    if (n.kind === 'text') $('#eText').focus();
    else focusItem(n.items[0]?.id);
  };

  if (n.kind === 'text') {
    const text = $('#eText');
    text.oninput = () => { n.body = text.value; touch(n); updateEditorMeta(n); };
  } else {
    renderChecklist(n);
  }

  updateEditorMeta(n);
  if (state.route.focusTitle) {
    state.route.focusTitle = false;
    requestAnimationFrame(() => title.focus());
  }
}

function updateEditorMeta(n) {
  const time = $('#eTime');
  if (time) time.textContent = edited(n.modifiedAt);
  const banner = $('#banner');
  if (!banner) return;
  const show = isComplete(n) && !n.archived;
  if (show && !banner.firstChild) {
    banner.innerHTML = `<div class="banner">${ICON.doneCircle}All done<button id="bannerArchive">Archive Note</button></div>`;
    $('#bannerArchive').onclick = () => toggleArchive(n);
  } else if (!show) banner.innerHTML = '';
}

function renderChecklist(n, focusId, caretAtEnd = true) {
  const cl = $('#cl');
  cl.innerHTML = n.items.map((i) => `
    <div class="row ${i.done ? 'done' : ''}" data-item="${i.id}">
      <button class="check ${i.done ? 'on' : ''}" data-check aria-label="${i.done ? 'Completed' : 'Not completed'}">${ICON.check}</button>
      <input class="itxt" value="${esc(i.text)}" placeholder="To-do" aria-label="Checklist item">
      <button class="rm" data-rm title="Remove item">${ICON.x}</button>
    </div>`).join('') + `<button class="add" id="addItem">${ICON.plus}Add item</button>`;

  $('#addItem').onclick = () => addItem(n, null);
  cl.oninput = (e) => {
    const row = e.target.closest('[data-item]');
    const item = row && n.items.find((i) => i.id === row.dataset.item);
    if (!item) return;
    item.text = e.target.value;
    touch(n);
    updateEditorMeta(n);
  };
  cl.onclick = (e) => {
    const row = e.target.closest('[data-item]');
    if (!row) return;
    const id = row.dataset.item;
    if (e.target.closest('[data-check]')) {
      toggleItem(n, id);
      const item = n.items.find((i) => i.id === id);
      row.classList.toggle('done', item.done);
      row.querySelector('.check').classList.toggle('on', item.done);
      updateEditorMeta(n);
    } else if (e.target.closest('[data-rm]')) {
      removeItem(n, id, false);
    }
  };
  cl.onkeydown = (e) => {
    const row = e.target.closest('[data-item]');
    if (!row || !e.target.classList.contains('itxt')) return;
    const id = row.dataset.item;
    const index = n.items.findIndex((i) => i.id === id);
    if (e.key === 'Enter') {
      e.preventDefault();
      addItem(n, id);
    } else if (e.key === 'Backspace' && e.target.value === '') {
      e.preventDefault();
      removeItem(n, id, true);
    } else if (e.key === 'ArrowUp' && index > 0) {
      e.preventDefault();
      focusItem(n.items[index - 1].id);
    } else if (e.key === 'ArrowDown' && index < n.items.length - 1) {
      e.preventDefault();
      focusItem(n.items[index + 1].id);
    }
  };

  if (focusId) focusItem(focusId, caretAtEnd);
  else if (n.title.trim() && n.items.length && !n.items.at(-1).text) focusItem(n.items.at(-1).id);
}

function focusItem(id, caretAtEnd = true) {
  if (!id) return;
  requestAnimationFrame(() => {
    const input = $(`[data-item="${id}"] .itxt`);
    if (!input) return;
    input.focus();
    const pos = caretAtEnd ? input.value.length : 0;
    input.setSelectionRange(pos, pos);
    input.scrollIntoView({ block: 'nearest' });
  });
}

function addItem(n, afterId) {
  const item = { id: uid(), text: '', done: false };
  const index = afterId ? n.items.findIndex((i) => i.id === afterId) : -1;
  if (index >= 0) n.items.splice(index + 1, 0, item);
  else n.items.push(item);
  touch(n);
  renderChecklist(n, item.id);
  updateEditorMeta(n);
}

function removeItem(n, id, focusPrevious) {
  const index = n.items.findIndex((i) => i.id === id);
  if (index < 0) return;
  n.items.splice(index, 1);
  touch(n);
  const prev = focusPrevious && index > 0 ? n.items[index - 1].id : null;
  renderChecklist(n, prev);
  updateEditorMeta(n);
}

// Settings

const SAMPLE = () => ({
  id: 'preview', title: 'Groceries', body: '', kind: 'checklist', color: state.settings.defaultColor,
  items: [
    { id: 'a', text: 'Oat milk', done: true },
    { id: 'b', text: 'Fresh basil', done: false },
    { id: 'c', text: 'Sourdough loaf', done: false },
  ],
  pinned: false, archived: false, createdAt: Date.now(), modifiedAt: Date.now(),
});

async function renderSettings() {
  const s = state.settings;
  const active = state.notes.filter((n) => !n.archived).length;
  const archived = state.notes.length - active;
  const loginOn = await api.getLogin();
  const glassOff = !state.sys.acrylic;

  app.innerHTML = `
    <section class="view settings ${animClass}">
      <div class="tb">
        <button class="back" id="back" title="Back (Esc)">${ICON.back}<span>Notes</span></button>
        <span class="sp"></span>${expandButton()}<span class="tb-title">Settings</span>
      </div>
      <div class="scroll">
        <div class="sec"><h2>Text</h2><div class="group">
          <div class="item col">
            <div class="slider"><span class="lo">A</span>
              <input type="range" id="scale" min="0.85" max="1.5" step="0.05" value="${s.textScale}" aria-label="Text size">
              <span class="hi big">A</span></div>
            <div class="slider"><span class="lo" id="scaleVal">${Math.round(s.textScale * 100)}%</span><span class="sp"></span>
              <button class="small-btn" id="scaleReset" ${s.textScale === 1 ? 'disabled' : ''}>Reset</button></div>
          </div>
          <div class="item"><span>Increase contrast</span>
            <label class="switch"><input type="checkbox" id="hc" ${s.highContrast ? 'checked' : ''}><span></span></label></div>
          ${state.sys.highContrast && !s.highContrast ? '<div class="item note-text">On because Windows contrast themes are turned on.</div>' : ''}
          <div class="item col preview" id="preview">${cardHTML(SAMPLE(), { preview: true })}</div>
        </div></div>

        <div class="sec"><h2>Glass</h2><div class="group">
          <div class="item col"><span>Panel glass</span>
            <div class="slider"><span class="lo">Solid</span>
              <input type="range" id="panelGlass" min="0" max="1" step="0.01" value="${s.panelGlass}" ${glassOff ? 'disabled' : ''} aria-label="Panel glass">
              <span class="hi">Frosted</span></div></div>
          <div class="item col"><span>Note transparency</span>
            <div class="slider"><span class="lo">Opaque</span>
              <input type="range" id="noteGlass" min="0" max="0.55" step="0.01" value="${(1 - s.noteOpacity).toFixed(2)}" aria-label="Note transparency">
              <span class="hi">See-through</span></div></div>
          ${glassOff ? '<div class="item note-text">The frosted panel needs Windows 11. Note transparency still works.</div>' : ''}
          <div class="item"><span class="sp"></span><button class="small-btn" id="glassReset">Reset</button></div>
        </div></div>

        <div class="sec"><h2>General</h2><div class="group">
          <div class="item"><span>Open when Windows starts</span>
            <label class="switch"><input type="checkbox" id="login" ${loginOn ? 'checked' : ''}><span></span></label></div>
        </div></div>

        <div class="sec"><h2>Keyboard</h2><div class="group">
          <div class="item"><span>Show / hide StickyBar</span>
            <select id="shortcut">${SHORTCUTS.map(([a, l]) => `<option value="${a}" ${a === s.shortcut ? 'selected' : ''}>${l}</option>`).join('')}</select></div>
          <div class="item note-text" id="shortcutErr" hidden>Another app is using this shortcut. Pick a different one.</div>
          <div class="item"><span>New note</span><span class="val"><kbd>Ctrl N</kbd></span></div>
          <div class="item"><span>New checklist</span><span class="val"><kbd>Ctrl Shift N</kbd></span></div>
          <div class="item"><span>Search</span><span class="val"><kbd>Ctrl F</kbd></span></div>
          <div class="item"><span>Full screen</span><span class="val"><kbd>F11</kbd></span></div>
          <div class="item"><span>Back / close</span><span class="val"><kbd>Esc</kbd></span></div>
        </div></div>

        <div class="sec"><h2>Notes</h2><div class="group">
          <div class="item"><span>Default colour</span><span class="sp"></span><div class="dots" id="defColor">${dotsHTML(s.defaultColor)}</div></div>
          <div class="item"><span>Stored notes</span><span class="val">${active} active · ${archived} archived</span></div>
          <div class="item"><button class="small-btn danger" id="delArchived" ${archived ? '' : 'disabled'}>Delete archived notes…</button></div>
        </div></div>

        <div class="sec"><div class="group">
          <div class="item"><div><div>StickyBar ${esc(state.sys.version)}</div>
            <div class="note-text">Stored on this PC only. No account, no network.</div></div>
            <span class="sp"></span><button class="small-btn" id="quit">Quit</button></div>
        </div></div>
      </div>
    </section>`;

  const save = () => { persist(); applyAppearance(); };
  const preview = () => { $('#preview').innerHTML = cardHTML(SAMPLE(), { preview: true }); };

  $('#back').onclick = () => go({ name: 'list' }, { back: true });
  bindExpand();
  $('#scale').oninput = (e) => {
    s.textScale = Number(e.target.value);
    $('#scaleVal').textContent = `${Math.round(s.textScale * 100)}%`;
    $('#scaleReset').disabled = s.textScale === 1;
    save();
  };
  $('#scaleReset').onclick = () => { s.textScale = 1; $('#scale').value = 1; $('#scale').oninput({ target: $('#scale') }); };
  $('#hc').onchange = (e) => { s.highContrast = e.target.checked; save(); };
  $('#panelGlass').oninput = (e) => { s.panelGlass = Number(e.target.value); save(); };
  $('#noteGlass').oninput = (e) => { s.noteOpacity = 1 - Number(e.target.value); save(); };
  $('#glassReset').onclick = () => {
    s.panelGlass = 1; s.noteOpacity = 1;
    $('#panelGlass').value = 1; $('#noteGlass').value = 0;
    save();
  };
  $('#login').onchange = async (e) => { e.target.checked = await api.setLogin(e.target.checked); };
  $('#shortcut').onchange = async (e) => {
    const ok = await api.setShortcut(e.target.value);
    $('#shortcutErr').hidden = ok;
    s.shortcut = e.target.value;
    persist();
  };
  $('#defColor').onclick = (e) => {
    const d = e.target.closest('[data-color]');
    if (!d) return;
    s.defaultColor = d.dataset.color;
    $('#defColor').innerHTML = dotsHTML(s.defaultColor);
    preview();
    persist();
  };
  $('#delArchived').onclick = () => {
    const count = state.notes.filter((n) => n.archived).length;
    if (!window.confirm(`Delete ${count} archived ${count === 1 ? 'note' : 'notes'}? This can't be undone.`)) return;
    state.notes = state.notes.filter((n) => !n.archived);
    persist();
    render();
    toast('Archived notes deleted');
  };
  $('#quit').onclick = async () => { await flush(); api.quit(); };
}

// ---------- Keyboard ----------

document.addEventListener('keydown', (e) => {
  const mod = e.ctrlKey || e.metaKey;
  const key = e.key.toLowerCase();
  if (e.key === 'Escape') { e.preventDefault(); handleEscape(); }
  else if (e.key === 'F11') { e.preventDefault(); setExpanded(!state.expanded); }
  else if (mod && !e.altKey && key === 'n') { e.preventDefault(); createNote(e.shiftKey ? 'checklist' : 'text'); }
  else if (mod && key === 'f') { e.preventDefault(); focusSearch(); }
  else if (mod && e.key === ',') { e.preventDefault(); go({ name: 'settings' }); }
  else if (mod && key === 'w') { e.preventDefault(); api.hide(); }
});

// ---------- Events from the main process ----------

api.on('window:shown', () => {
  document.querySelectorAll('time[data-ts]').forEach((t) => { t.textContent = edited(Number(t.dataset.ts)); });
  const time = $('#eTime');
  if (time && state.route.name === 'editor') time.textContent = edited(byId(state.route.id)?.modifiedAt ?? Date.now());
});
api.on('window:hide', () => {
  if (state.route.name === 'editor') {
    const n = byId(state.route.id);
    if (n && isBlank(n)) { discardBlankEditing(); state.route = { name: 'list' }; render(); }
  }
  flush();
});
api.on('app:flush', () => flush());
api.on('system:theme', ({ highContrast }) => { state.sys.highContrast = highContrast; render(); });
api.on('window:mode', ({ expanded }) => { state.expanded = expanded; applyAppearance(); render(); });
api.on('tray:action', (action) => {
  if (action === 'new-note') createNote();
  else if (action === 'new-checklist') createNote('checklist');
  else if (action === 'settings') go({ name: 'settings' });
});

setInterval(() => {
  if (document.visibilityState !== 'visible') return;
  document.querySelectorAll('time[data-ts]').forEach((t) => { t.textContent = edited(Number(t.dataset.ts)); });
}, 60_000);

// ---------- Start ----------

(async function start() {
  state.sys = await api.info();
  const data = await api.load();
  if (data) {
    state.notes = Array.isArray(data.notes) ? data.notes : [];
    state.settings = { ...DEFAULT_SETTINGS, ...(data.settings || {}) };
  } else {
    // First run: a welcome checklist, like the Mac app.
    state.notes = [newNote('checklist', {
      title: 'Welcome to StickyBar',
      pinned: true,
      color: 'yellow',
      items: [
        'Press Ctrl+Alt+N anywhere to open or close StickyBar',
        'Ctrl+N for a new note, Ctrl+Shift+N for a checklist, Ctrl+F to search',
        'Right-click a note to pin, colour, duplicate or archive it',
        'Tick everything here, then archive this note',
      ].map((text) => ({ id: uid(), text, done: false })),
    })];
    flush();
  }
  render();
})();
