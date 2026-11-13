// StickyBar for Windows: a tray-only sticky notes app.
const {
  app, BrowserWindow, Tray, Menu, ipcMain, globalShortcut, nativeTheme, screen, nativeImage,
} = require('electron');
const fs = require('fs');
const os = require('os');
const path = require('path');

const WIDTH = 380;
const HEIGHT = 560;
const MARGIN = 10;
const DEFAULT_SHORTCUT = 'Control+Alt+N';

let tray = null;
let win = null;
let quitting = false;
let lastHiddenAt = 0;
let expanded = false; // full-screen view

const dataFile = () => path.join(app.getPath('userData'), 'stickybar.json');
const asset = (name) => path.join(__dirname, 'assets', name);

// Acrylic backdrop needs Windows 11 22H2 (build 22621) or later.
function supportsAcrylic() {
  if (process.platform !== 'win32') return false;
  const build = parseInt(os.release().split('.')[2] || '0', 10);
  return build >= 22621;
}

// ---------- Storage ----------

function readData() {
  try {
    return JSON.parse(fs.readFileSync(dataFile(), 'utf8'));
  } catch {
    return null;
  }
}

function writeData(data) {
  const file = dataFile();
  fs.mkdirSync(path.dirname(file), { recursive: true });
  const tmp = `${file}.tmp`;
  fs.writeFileSync(tmp, JSON.stringify(data));
  fs.renameSync(tmp, file); // atomic replace, so a crash never leaves half a file
}

// ---------- Window ----------

function createWindow() {
  const acrylic = supportsAcrylic();
  win = new BrowserWindow({
    width: WIDTH,
    height: HEIGHT,
    show: false,
    frame: false,
    resizable: false,
    movable: false,
    minimizable: false,
    maximizable: false,
    fullscreenable: false,
    skipTaskbar: true,
    alwaysOnTop: true,
    roundedCorners: true,
    icon: asset('icon-256.png'),
    backgroundColor: acrylic ? '#00000000' : (nativeTheme.shouldUseDarkColors ? '#202020' : '#f3f3f3'),
    ...(acrylic ? { backgroundMaterial: 'acrylic' } : {}),
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      sandbox: true,
      spellcheck: true,
    },
  });

  win.loadFile(path.join(__dirname, 'renderer', 'index.html'), { query: { acrylic: acrylic ? '1' : '0' } });

  // Clicking anywhere else closes the panel, like a menu.
  win.on('blur', () => {
    if (!expanded && !win.webContents.isDevToolsOpened()) hideWindow();
  });
  win.on('leave-full-screen', () => {
    if (expanded) setExpanded(false);
  });
  win.on('close', (event) => {
    if (!quitting) {
      event.preventDefault();
      hideWindow();
    }
  });
}

function positionWindow() {
  const trayBounds = tray.getBounds();
  const point = trayBounds.width ? { x: trayBounds.x, y: trayBounds.y } : screen.getCursorScreenPoint();
  const display = screen.getDisplayNearestPoint(point);
  const work = display.workArea;
  const full = display.bounds;
  const centreX = trayBounds.x + trayBounds.width / 2 - WIDTH / 2;
  const centreY = trayBounds.y + trayBounds.height / 2 - HEIGHT / 2;

  let x;
  let y;
  if (!trayBounds.width) { // tray position unknown: bottom-right corner
    x = work.x + work.width - WIDTH - MARGIN;
    y = work.y + work.height - HEIGHT - MARGIN;
  } else if (work.y > full.y) { // taskbar on top
    x = centreX; y = work.y + MARGIN;
  } else if (work.x > full.x) { // taskbar on the left
    x = work.x + MARGIN; y = centreY;
  } else if (work.width < full.width) { // taskbar on the right
    x = work.x + work.width - WIDTH - MARGIN; y = centreY;
  } else { // taskbar at the bottom (default)
    x = centreX; y = work.y + work.height - HEIGHT - MARGIN;
  }

  x = Math.min(Math.max(x, work.x + MARGIN), work.x + work.width - WIDTH - MARGIN);
  y = Math.min(Math.max(y, work.y + MARGIN), work.y + work.height - HEIGHT - MARGIN);
  win.setBounds({ x: Math.round(x), y: Math.round(y), width: WIDTH, height: HEIGHT });
}

function showWindow() {
  if (!win) return;
  positionWindow();
  win.show();
  win.focus();
  win.webContents.send('window:shown');
}

// Switches between the compact tray panel and a full-screen window.
function setExpanded(on) {
  if (!win || expanded === on) return expanded;
  expanded = on;
  if (on) {
    win.setAlwaysOnTop(false);
    win.setSkipTaskbar(false);
    win.setResizable(true);
    win.setFullScreen(true);
  } else {
    win.setFullScreen(false);
    win.setResizable(false);
    win.setSkipTaskbar(true);
    win.setAlwaysOnTop(true);
    positionWindow();
    setTimeout(positionWindow, 150); // re-apply after the full-screen exit animation
  }
  win.webContents.send('window:mode', { expanded });
  win.focus();
  return expanded;
}

function hideWindow() {
  if (!win || !win.isVisible()) return;
  if (expanded) setExpanded(false);
  win.webContents.send('window:hide');
  win.hide();
  lastHiddenAt = Date.now();
}

function toggleWindow() {
  if (expanded && !win.isFocused()) {
    win.focus();
  } else if (win.isVisible()) {
    hideWindow();
  } else if (Date.now() - lastHiddenAt > 250) {
    // The blur that hid the window on this same tray click shouldn't reopen it.
    showWindow();
  }
}

function sendAction(action) {
  showWindow();
  win.webContents.send('tray:action', action);
}

function quit() {
  quitting = true;
  if (win) win.webContents.send('app:flush');
  setTimeout(() => app.quit(), 150); // give the renderer a moment to save
}

// ---------- Tray ----------

function createTray() {
  tray = new Tray(nativeImage.createFromPath(asset('tray.png')));
  tray.setToolTip('StickyBar');
  tray.on('click', toggleWindow);
  tray.on('right-click', () => {
    tray.popUpContextMenu(Menu.buildFromTemplate([
      { label: 'New Note', click: () => sendAction('new-note') },
      { label: 'New Checklist', click: () => sendAction('new-checklist') },
      { type: 'separator' },
      { label: 'Settings…', click: () => sendAction('settings') },
      { type: 'separator' },
      { label: 'Quit StickyBar', click: quit },
    ]));
  });
}

// ---------- Global shortcut ----------

let currentShortcut = null;

function registerShortcut(accelerator) {
  if (currentShortcut) globalShortcut.unregister(currentShortcut);
  currentShortcut = null;
  if (!accelerator) return true;
  try {
    const ok = globalShortcut.register(accelerator, toggleWindow);
    if (ok) currentShortcut = accelerator;
    return ok;
  } catch {
    return false;
  }
}

// ---------- IPC ----------

function registerIpc() {
  ipcMain.handle('store:load', () => readData());
  ipcMain.handle('store:save', (_e, data) => { writeData(data); return true; });
  ipcMain.on('window:hide', hideWindow);
  ipcMain.on('app:quit', quit);
  ipcMain.handle('window:fullscreen', (_e, on) => setExpanded(!!on));

  ipcMain.handle('login:get', () => app.getLoginItemSettings().openAtLogin);
  ipcMain.handle('login:set', (_e, enabled) => {
    app.setLoginItemSettings({ openAtLogin: !!enabled });
    return app.getLoginItemSettings().openAtLogin;
  });

  ipcMain.handle('shortcut:set', (_e, accelerator) => registerShortcut(accelerator));

  ipcMain.handle('system:info', () => ({
    acrylic: supportsAcrylic(),
    highContrast: nativeTheme.shouldUseHighContrastColors,
    version: app.getVersion(),
  }));

  // Native context menu for a note; resolves with the chosen action (or null).
  ipcMain.handle('menu:note', (_e, note) => new Promise((resolve) => {
    let chosen = null;
    const pick = (action) => () => { chosen = action; };
    const colours = ['yellow', 'orange', 'pink', 'purple', 'blue', 'green', 'gray'];
    const template = [];
    if (!note.archived) template.push({ label: note.pinned ? 'Unpin' : 'Pin to Top', click: pick('pin') });
    template.push({ label: 'Duplicate', click: pick('duplicate') });
    template.push({
      label: 'Colour',
      submenu: colours.map((c) => ({
        label: c === 'gray' ? 'Grey' : c[0].toUpperCase() + c.slice(1),
        type: 'radio',
        checked: note.color === c,
        click: pick(`color:${c}`),
      })),
    });
    template.push({ label: note.kind === 'text' ? 'Convert to Checklist' : 'Convert to Text', click: pick('convert') });
    if (note.kind === 'checklist' && note.hasDone) template.push({ label: 'Clear Completed Items', click: pick('clear') });
    template.push({ type: 'separator' });
    template.push({ label: note.archived ? 'Unarchive' : 'Archive', click: pick('archive') });
    template.push({ label: 'Delete', click: pick('delete') });
    Menu.buildFromTemplate(template).popup({
      window: win,
      callback: () => setTimeout(() => resolve(chosen), 0),
    });
  }));
}

// ---------- Snapshot mode (development aid) ----------
// STICKYBAR_SNAPSHOT=<dir> npx electron .  → renders each view to PNGs in <dir> and quits.

const SNAPSHOT_DIR = process.env.STICKYBAR_SNAPSHOT;
if (SNAPSHOT_DIR) app.setPath('userData', path.join(SNAPSHOT_DIR, 'data'));

async function runSnapshots() {
  const wait = (ms) => new Promise((r) => setTimeout(r, ms));
  const js = (code) => win.webContents.executeJavaScript(code);
  const shot = async (name) => {
    await wait(700);
    const image = await win.webContents.capturePage();
    fs.writeFileSync(path.join(SNAPSHOT_DIR, `${name}.png`), image.toPNG());
  };
  await wait(600);
  await js(`(() => {
    const ago = (m) => Date.now() - m * 60000;
    state.notes.push(
      newNote('checklist', { title: 'Groceries', color: 'green', modifiedAt: ago(42), items: ['Oat milk', 'Basil', 'Sourdough', 'Coffee beans', 'Lemons', 'Eggs'].map((t, i) => ({ id: uid(), text: t, done: i === 0 })) }),
      newNote('text', { title: 'Onboarding idea', color: 'purple', modifiedAt: ago(300), body: 'Replace the 4-step tour with a single checklist card that teaches by doing. Measure activation at day 3.' }),
      newNote('text', { title: 'Standup', color: 'blue', modifiedAt: ago(1560), body: 'Shipped rules builder empty state.\\nBlocked on API for condition groups.' }),
      newNote('text', { title: '', color: 'pink', modifiedAt: ago(5760), body: 'Make it work, make it right, make it fast.' }),
    );
    state.notes[0].items[0].done = true; state.notes[0].items[1].done = true;
    render();
  })()`);
  showWindow();
  for (const theme of ['light', 'dark']) {
    nativeTheme.themeSource = theme;
    await js(`go({ name: 'list' })`);
    await shot(`${theme}-list`);
    await js(`go({ name: 'editor', id: state.notes.find((n) => n.title === 'Groceries').id })`);
    await shot(`${theme}-editor`);
    await js(`go({ name: 'settings' })`);
    await shot(`${theme}-settings`);
  }
  nativeTheme.themeSource = 'light';
  // Full-screen layout, sized directly (macOS won't full-screen this frameless panel).
  win.setResizable(true);
  win.setBounds({ x: 0, y: 0, width: 1280, height: 800 });
  await js(`state.expanded = true; go({ name: 'list' })`);
  await shot('light-fullscreen');
  await js(`go({ name: 'editor', id: state.notes.find((n) => n.title === 'Onboarding idea').id })`);
  await shot('light-fullscreen-editor');
  quitting = true;
  app.quit();
}

// ---------- App lifecycle ----------

if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  app.on('second-instance', showWindow);

  app.whenReady().then(() => {
    app.setAppUserModelId('com.gopinath.stickybar');
    Menu.setApplicationMenu(null); // no hidden menu shortcuts like reload

    const firstRun = readData() === null;
    if (firstRun && app.isPackaged) {
      app.setLoginItemSettings({ openAtLogin: true }); // start with Windows by default
    }

    registerIpc();
    createWindow();
    createTray();

    const saved = readData();
    const shortcut = saved?.settings?.shortcut ?? DEFAULT_SHORTCUT;
    registerShortcut(shortcut);

    nativeTheme.on('updated', () => {
      win?.webContents.send('system:theme', { highContrast: nativeTheme.shouldUseHighContrastColors });
    });

    if (SNAPSHOT_DIR) {
      win.webContents.once('did-finish-load', runSnapshots);
    } else if (firstRun || process.argv.includes('--open')) {
      win.webContents.once('did-finish-load', () => setTimeout(showWindow, 300));
    }
  });

  app.on('before-quit', () => { quitting = true; });
  app.on('will-quit', () => globalShortcut.unregisterAll());
  app.on('window-all-closed', () => { /* stay in the tray */ });
}
