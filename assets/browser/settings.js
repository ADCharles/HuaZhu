'use strict';
const bridge = window.chrome?.webview;
const fields = [...document.querySelectorAll('select[name], input[name], textarea[name]')];
const pickers = [...document.querySelectorAll('button[data-choice]')];
const sections = [...document.querySelectorAll('#settings section')];
const status = document.querySelector('#status');
const cookieDialog = document.querySelector('#cookie-confirm');
const clearCookies = document.querySelector('#clear-cookies');
const search = document.querySelector('#search');
const nav = document.querySelector('.section-nav');
const proxyMode = document.querySelector('[name="proxyMode"]');
const proxyAddress = document.querySelector('#proxy-address');
const proxyServer = document.querySelector('#proxy-server');
let proxyAvailable = false;
const route = location.pathname.replace(/^\/+|\/+$/g, '');
const routeSection = {
  privacy: 'privacy',
  'content/siteDetails': 'privacy',
  content: 'privacy',
}[route];
const query = new URLSearchParams(location.search);
const scheme = matchMedia('(prefers-color-scheme: dark)');
const applyTheme = () => { document.documentElement.dataset.theme = scheme.matches ? 'dark' : 'light'; };
applyTheme();
scheme.addEventListener('change', applyTheme);
const bypass = document.querySelector('#proxy-bypass');
function renderProxy() {
  const chain = proxyMode.value === 'chain';
  proxyAddress.hidden = !chain && proxyMode.value !== 'fixed_servers';
  document.querySelector('#proxy-label-server').textContent = chain ?
      'HTTPS 节点（按连接顺序，每行一个）' : '服务器（HTTP、HTTPS、SOCKS4 或 SOCKS5，每行一个，依次回退）';
  proxyServer.placeholder = chain ? 'https://first.example.com:443\nhttps://second.example.com:443' : 'http://127.0.0.1:7890';
}

function enableFields(enabled) {
  for (const field of [...fields, ...pickers]) field.disabled = !enabled;
  clearCookies.disabled = !enabled;
  proxyAddress.querySelector('button').disabled = !enabled;
}

enableFields(false);
bridge?.addEventListener('message', ({data}) => {
  if (data?.settings) {
    proxyAvailable = typeof data.settings.proxyMode === 'string';
    nav.querySelector('a[href="#proxy"]').hidden = !proxyAvailable;
    for (const field of fields) {
      if (field.type === 'checkbox') field.checked = data.settings[field.name] === true;
      else field.value = data.settings[field.name] ?? '';
    }
    for (const picker of pickers) {
      const field = document.querySelector(`select[name="${picker.dataset.choice}"]`);
      picker.textContent = field.selectedOptions[0]?.label ?? '';
    }
    renderProxy();
    enableFields(true);
    delete document.body.dataset.saving;
    renderSections();
    status.textContent = data.ok ? '' : '保存失败，请检查设置后重试。';
  }
  if (typeof data?.cookiesCleared === 'boolean') {
    clearCookies.disabled = false;
    status.textContent = data.cookiesCleared ? '已清除网站 Cookie。' : '清除失败，请重试。';
  }
});
for (const picker of pickers) {
  const field = document.querySelector(`select[name="${picker.dataset.choice}"]`);
  picker.addEventListener('click', async () => {
    if (picker.getAttribute('aria-expanded') === 'true') return;
    const entries = [...field.options].map((option, id) => ({
      id, label: option.label, enabled: !option.disabled, kind: 'radio',
      checked: option.selected,
    }));
    const {right, bottom, width} = picker.getBoundingClientRect();
    picker.setAttribute('aria-expanded', 'true');
    try {
      const selected = await globalThis.ecjtuMenu.open(right, bottom, entries, {
        end: true, dark: document.documentElement.dataset.theme === 'dark',
        pickerWidth: width, acrylic: true,
      });
      if (Number.isInteger(selected) && entries[selected]?.enabled &&
          selected !== field.selectedIndex) {
        field.selectedIndex = selected;
        picker.textContent = field.selectedOptions[0]?.label ?? '';
        field.dispatchEvent(new Event('change'));
      }
    } finally {
      picker.setAttribute('aria-expanded', 'false');
    }
  });
  picker.addEventListener('keydown', event => {
    if (event.key !== 'ArrowDown' && event.key !== 'ArrowUp') return;
    event.preventDefault();
    picker.click();
  });
}
function saveSettings(values) {
  document.body.dataset.saving = '';
  enableFields(false);
  bridge?.postMessage({browserLibrary: 'saveSettings', values});
}
for (const field of fields) {
  if (field === proxyServer || field === bypass) continue;
  field.addEventListener('change', () => {
    if (field === proxyMode) {
      renderProxy();
      if (!proxyAddress.hidden) {
        proxyServer.focus();
        return;
      }
    }
    saveSettings({[field.name]: field.type === 'checkbox' ? field.checked : field.value});
  });
}
proxyAddress.addEventListener('submit', event => {
  event.preventDefault();
  const chain = proxyMode.value === 'chain';
  try {
    const servers = proxyServer.value.trim().split(/[\n,]+/).map(raw => {
      const text = raw.trim();
      const url = new URL(text.includes('://') ? text : (chain ? 'https://' : 'http://') + text);
      if (!['http:', 'https:', 'socks4:', 'socks5:'].includes(url.protocol) ||
          (chain && url.protocol !== 'https:') || !url.hostname ||
          url.username || url.password || (url.pathname && url.pathname !== '/') ||
          /[\s,;=?#@\\]/.test(text) || url.port === '0') throw new Error();
      return url.protocol + '//' + url.host;
    });
    if (chain && (servers.length < 2 || new Set(servers).size !== servers.length)) throw new Error();
    const proxyServerValue = chain ? '[' + servers.join(' ') + ']' : servers.join(',');
    saveSettings({proxyMode: 'fixed_servers', proxyServer: proxyServerValue,
      proxyBypass: bypass.value.trim().replace(/\s*[,;]\s*/g, ';')});
  } catch {
    status.textContent = chain ? '请填写至少两个不同的 HTTPS 代理节点。' : '请检查代理协议、主机名和端口。';
    proxyServer.focus();
  }
});
function renderSections() {
  const category = location.hash.slice(1) || routeSection || 'all';
  const term = search.value.trim().toLocaleLowerCase();
  document.body.dataset.view = term ? 'search' : category;
  for (const link of nav.querySelectorAll('a')) {
    if (!term && link.hash === '#' + category) link.setAttribute('aria-current', 'location');
    else link.removeAttribute('aria-current');
  }
  for (const section of sections) {
    section.hidden = (section.id === 'proxy' && !proxyAvailable) || (term
      ? !section.textContent.toLocaleLowerCase().includes(term)
      : category !== 'all' && category !== section.id);
  }
  document.querySelector('#empty').hidden = sections.some((section) => !section.hidden);
}
document.querySelector('#about').addEventListener('click', event => {
  const link = event.target.closest('a[href]');
  if (!link || event.ctrlKey || event.metaKey || event.shiftKey) return;
  history.replaceState({...history.state, aboutReturn: {
    href: link.getAttribute('href'), top: link.getBoundingClientRect().top,
    query: search.value, y: window.scrollY,
  }}, '');
});
window.addEventListener('pageshow', () => {
  const saved = history.state?.aboutReturn;
  if (!saved) return;
  search.value = saved.query;
  renderSections();
  const link = [...document.querySelectorAll('#about a')].find(
      item => item.getAttribute('href') === saved.href);
  requestAnimationFrame(() => {
    link?.focus({preventScroll: true});
    window.scrollTo(0, link ? window.scrollY + link.getBoundingClientRect().top - saved.top : saved.y);
  });
});
search.addEventListener('input', renderSections);
window.addEventListener('hashchange', renderSections);
nav.addEventListener('click', (event) => {
  const link = event.target.closest('a');
  if (!link) return;
  event.preventDefault();
  search.value = '';
  history.replaceState({...history.state, aboutReturn: null}, '', link.hash);
  renderSections();
  window.scrollTo(0, 0);
});
clearCookies.addEventListener('click', () => cookieDialog.showModal());
cookieDialog.addEventListener('close', () => {
  if (cookieDialog.returnValue !== 'clear') return;
  clearCookies.disabled = true;
  bridge.postMessage({browserLibrary: 'clearCookies'});
});
renderSections();
bridge?.postMessage({browserLibrary: 'readSettings'});
