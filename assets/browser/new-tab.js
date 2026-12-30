const nav = document.querySelector('nav');
const progress = document.querySelector('progress');
const defaultShortcuts = [...nav.querySelectorAll('a[data-key]')];
let pendingTile;
const theme = new URL(location.href).searchParams.get('theme');
document.documentElement.dataset.theme = theme ??
  (matchMedia('(prefers-color-scheme: dark)').matches ? 'dark' : 'light');

function openShortcut(tile, key, notify = true) {
  const bridge = window.chrome?.webview;
  if (!key || !bridge || pendingTile) return;
  pendingTile = tile ?? nav;
  tile?.setAttribute('data-opening', '');
  progress.hidden = false;
  if (notify) bridge.postMessage({browserShortcut: key});
}

nav.addEventListener('click', (event) => {
  const tile = event.target.closest('a[data-key]');
  if (!tile || event.ctrlKey || event.metaKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  openShortcut(tile, tile.dataset.key);
});

function renderShortcuts(shortcuts) {
  nav.replaceChildren(...shortcuts.map(({ key, name, icon, url, favicon }) => {
    const tile = document.createElement('a');
    tile.title = name;
    if (key) tile.dataset.key = key;
    tile.href = url ?? '#shortcut=' + encodeURIComponent(key);
    const badge = document.createElement('span');
    badge.className = 'icon';
    badge.style.setProperty('--icon', 'url(../icons/smart_work_' + icon + '.svg)');
    if (url) badge.classList.add('site-icon');
    if (favicon) {
      const image = new Image();
      image.alt = '';
      image.addEventListener('load', () => badge.append(image), {once: true});
      image.src = 'data:image/png;base64,' + favicon;
    }
    const label = document.createElement('span');
    label.className = 'label';
    label.textContent = name;
    tile.append(badge, label);
    return tile;
  }));
}

const shortcutsReady = Boolean(nav.dataset.shortcuts);
if (!shortcutsReady && Array.isArray(window.ecjtuCampusShortcuts)) {
  renderShortcuts(window.ecjtuCampusShortcuts);
}
const bridge = window.chrome?.webview;
const showCampusImmediately = shortcutsReady ||
  (bridge?.nativeBrowser && !window.ecjtuShowWebHistory);
if (showCampusImmediately) nav.hidden = false;
const reveal = showCampusImmediately ? null : setTimeout(() => { nav.hidden = false; }, 400);
bridge?.addEventListener('message', ({data}) => {
  if (!Object.prototype.hasOwnProperty.call(data ?? {}, 'topSites')) return;
  clearTimeout(reveal);
  if (Array.isArray(data.topSites) && !pendingTile && !location.hash) {
    nav.setAttribute('aria-label', '常访问的网站');
    const entries = [{key: 'builtIn:academic', name: '教务系统', icon: 'graduation'}];
    const seen = new Set(['campus.invalid']);
    const names = new Set(['教务系统']);
    for (const item of data.topSites) {
      let url;
      try { url = new URL(item.url); } catch { continue; }
      const path = url.pathname.toLowerCase();
      const authorizationPage = /(?:login|oauth|authorize|passport)/i.test(path);
      const name = item.title || url.hostname;
      if (!['https:', 'http:'].includes(url.protocol) || url.username || url.password ||
          authorizationPage || seen.has(url.hostname) || names.has(name) || [...url.searchParams.keys()].some(
            (key) => /token|ticket|secret|session|verify|signature|^code$|password/i.test(key))) continue;
      seen.add(url.hostname);
      names.add(name);
      entries.push({url: url.href, name, icon: 'globe', favicon: item.icon});
      if (entries.length >= 8) break;
    }
    for (const shortcut of window.ecjtuCampusShortcuts ?? []) {
      if (entries.length >= 8) break;
      if (shortcut.key === 'builtIn:academic' || names.has(shortcut.name)) continue;
      names.add(shortcut.name);
      entries.push(shortcut);
    }
    renderShortcuts(entries);
    const keys = new Set(entries.map(({key}) => key));
    for (const tile of defaultShortcuts) {
      if (nav.childElementCount >= 8) break;
      const name = tile.querySelector('.label').textContent;
      if (keys.has(tile.dataset.key) || names.has(name)) continue;
      nav.append(tile);
    }
  }
  nav.hidden = false;
});
if (!showCampusImmediately) bridge?.postMessage({browserLibrary: 'topSites'});
window.ecjtuFinishBrowserShortcut = () => {
  pendingTile?.removeAttribute('data-opening');
  pendingTile = null;
  progress.hidden = true;
};
window.addEventListener('pageshow', (event) => {
  if (event.persisted) window.ecjtuFinishBrowserShortcut();
  const key = new URLSearchParams(location.hash.slice(1)).get('shortcut');
  if (!key) return;
  const tile = [...nav.querySelectorAll('a[data-key]')].find(
    (entry) => entry.dataset.key === key);
  openShortcut(tile, key, false);
});
window.ecjtuConsumeShortcutLink = () =>
  history.replaceState(history.state, '', location.pathname + location.search);
