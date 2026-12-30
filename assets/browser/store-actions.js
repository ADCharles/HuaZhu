(() => {
  if (globalThis.ecjtuStoreActionsInstalled) return;
  globalThis.ecjtuStoreActionsInstalled = true;
  const edge = location.hostname === 'microsoftedge.microsoft.com';
  const selector = edge ? 'button[id^="installButton-"],button[data-role$="-installButton"]'
    : 'button,[role="button"]';
  const browserWarning = /[与與](?:您|你)的[瀏浏][覽览]器(?:版本)?不(?:相容|兼容)|(?:isn['’]t|not) compatible with your (?:version of (?:the )?)?browser/i;
  const chromeRemoveLabel = /^(?:从\s*Chrome\s*(?:中)?移除|從\s*Chrome\s*(?:中)?移除|Remove from Chrome)$/i;
  const chromeInstallLabel = /^(?:Add to (?:Chrome|desktop)|添加[至到]\s*(?:Chrome|桌面)|加到\s*Chrome|新增至\s*Chrome)$/i;
  const chromeDownloadLabel = /^(?:(?:Download|Get|Install|Switch to)\s+(?:Google\s+)?Chrome|(?:获取|取得|下載|下载|安装|安裝|改用|切换到)\s*(?:Google\s*)?Chrome)[.!。]?$/i;
  const chromeDismissLabel = /(?:不使用|不用|不改用)\s*Chrome|(?:Continue|Stay) without Chrome|(?:Don['’]t|Do not) (?:use|switch to) Chrome/i;
  const chromeInstallText = /^zh-(?:TW|HK|Hant)(?:-|$)/i.test(document.documentElement?.lang)
    ? '安裝擴充功能' : /^zh(?:-|$)/i.test(document.documentElement?.lang)
      ? '安装扩展程序' : 'Install extension';
  const hiddenWarnings = new WeakSet();
  if (edge) {
    const style = new CSSStyleSheet();
    style.replaceSync(`
      #banner:has([role="banner"] a[href*="microsoft.com/"][href*="/edge"]) {
        display: none !important;
      }
      nav a:focus:not(:focus-visible), [role="tab"]:focus:not(:focus-visible) {
        outline: none !important;
      }
      button[data-ecjtu-store-install] {
        background-color: var(--colorBrandBackground, #2169eb) !important;
        border-color: transparent !important;
        color: var(--colorNeutralForegroundOnBrand, #fff) !important;
        cursor: pointer !important;
      }
      button[data-ecjtu-store-install] * {
        cursor: inherit !important;
      }
      button[data-ecjtu-store-install]:hover {
        background-color: var(--colorBrandBackgroundHover, #185adb) !important;
      }
      button[data-ecjtu-store-install]:active {
        background-color: var(--colorBrandBackgroundPressed, #164daa) !important;
      }
    `);
    document.adoptedStyleSheets = [...document.adoptedStyleSheets, style];
  }
  const idAt = (address) => {
    const url = new URL(address, location.href);
    if (url.origin !== location.origin) return null;
    const path = edge ? /^(?:\/[a-z-]+)?\/addons\/detail\//i : /^\/detail\//;
    return path.test(url.pathname) ? url.pathname.match(/\/([a-p]{32})\/?$/)?.[1] : null;
  };

  function getListing(button) {
    if (!edge) {
      if (!idAt(location.href)) return null;
      const label = button.getAttribute('aria-label')?.trim();
      return (button.hasAttribute('data-ecjtu-store-install') &&
          label === chromeInstallText && button.textContent.trim() === chromeInstallText) ||
        chromeInstallLabel.test(label) || chromeInstallLabel.test(button.textContent.trim())
        ? location.href : null;
    }
    const id = button.id.match(/([a-p]{32})$/)?.[1];
    if (idAt(location.href) && (!id || id === idAt(location.href))) return location.href;
    const card = button.closest('fluent-card');
    if (!card || !id) return null;
    return [...card.querySelectorAll('a[href]')].find(a => idAt(a.href) === id)?.href;
  }

  function candidates(root, query) {
    const elements = new Set(root.querySelectorAll(query));
    const owner = root.closest?.(query);
    if (owner) elements.add(owner);
    return elements;
  }

  const chromeDownload = link => link instanceof HTMLAnchorElement &&
    link.protocol === 'https:' && /^(?:www\.)?google\.(?:com|cn)$/i.test(link.hostname) &&
    /^\/(?:[a-z-]+\/)?chrome(?:\/|$)/i.test(link.pathname);

  if (!edge) {
    window.addEventListener('message', event => {
      if (event.origin !== 'https://ogs.google.com' ||
          event.data !== 'huazhu:chrome-download-callout' || !event.source) return;
      for (const frame of document.querySelectorAll('iframe[name="callout"]')) {
        if (frame.contentWindow !== event.source) continue;
        const parent = frame.parentElement;
        const target = parent?.childElementCount === 1 &&
          ['fixed', 'absolute'].includes(getComputedStyle(parent).position) ? parent : frame;
        target.style.setProperty('display', 'none', 'important');
      }
    });
  }

  function hideChromePromotion(root) {
    const controls = 'a[href],button,[role="button"],[role="link"],[jsaction][tabindex]';
    for (const action of candidates(root, controls)) {
      const label = action.getAttribute('aria-label')?.trim() || '';
      const title = action.textContent.trim();
      if (!chromeDownloadLabel.test(label) && !chromeDownloadLabel.test(title) &&
          !chromeDismissLabel.test(label) && !chromeDismissLabel.test(title)) continue;
      const googleDownload = chromeDownload(action);
      let promotion = null;
      for (let panel = action.parentElement; panel; panel = panel.parentElement) {
        const copy = panel.textContent.trim().replace(/\s+/g, ' ');
        if (panel.matches('body,main,header,nav,[role="main"]') || copy.length > 450 ||
            panel.querySelector('nav, input, [role="search"], [data-ecjtu-store-install]')) break;
        if (/(?:切换到|切換至|改用|Switch to)\s*(?:Google\s*)?Chrome/i.test(copy) &&
            /扩展程序|擴充功能|extensions?|主题背景|themes?/i.test(copy) &&
            (googleDownload || chromeDownloadLabel.test(label) || chromeDownloadLabel.test(title))) {
          promotion = panel;
          break;
        }
        if (chromeDismissLabel.test(copy) &&
            (chromeDownloadLabel.test(title) || [...panel.querySelectorAll('a[href]')].some(chromeDownload) ||
             [...panel.querySelectorAll('button')].some(b => chromeDownloadLabel.test(b.textContent.trim())))) {
          promotion = panel;
          break;
        }
        if (panel.querySelectorAll(controls).length > 4) break;
        if ((googleDownload &&
            panel.matches('[role="alert"],[role="status"],[role="banner"],aside'))) {
          promotion = panel;
        }
      }
      promotion ??= googleDownload ? action : null;
      promotion?.style.setProperty('display', 'none', 'important');
    }
  }

  function labelChromeInstall(button) {
    button.toggleAttribute('data-ecjtu-store-install', true);
    if (button.getAttribute('aria-label') !== chromeInstallText)
      button.setAttribute('aria-label', chromeInstallText);
    const texts = document.createTreeWalker(button, NodeFilter.SHOW_TEXT);
    while (texts.nextNode()) {
      const leaf = texts.currentNode;
      if (chromeInstallLabel.test(leaf.data.trim())) leaf.data = chromeInstallText;
    }
  }

  function enableInstallButtons(root) {
    if (!edge && !idAt(location.href)) {
      hideChromePromotion(root);
      return;
    }
    for (const button of candidates(root, selector)) {
      if (!edge && chromeRemoveLabel.test(button.textContent.trim())) {
        button.removeAttribute('data-ecjtu-store-install');
        const text = /^Remove/i.test(button.textContent.trim()) ? 'Remove' : '移除';
        button.setAttribute('aria-label', text);
        if (chromeRemoveLabel.test(button.title)) button.title = text;
        const nodes = document.createTreeWalker(button, NodeFilter.SHOW_TEXT);
        let first = true;
        while (nodes.nextNode()) {
          const leaf = nodes.currentNode;
          if (!leaf.data.trim()) continue;
          leaf.data = first ? text : '';
          first = false;
        }
        continue;
      }
      const listing = getListing(button);
      if (!listing) continue;
      if (edge) {
        const status = listing === location.href ? button.nextElementSibling : null;
        const incompatibleBrowser = status?.matches('[aria-live]') &&
          browserWarning.test(status.textContent);
        if (incompatibleBrowser) {
          hiddenWarnings.add(status);
          status.hidden = true;
        } else if (status && hiddenWarnings.delete(status)) {
          status.hidden = false;
        }
        if (incompatibleBrowser || button.disabled || button.getAttribute('aria-disabled') === 'true') {
          button.toggleAttribute('data-ecjtu-store-install', true);
        }
      } else labelChromeInstall(button);
      if (button instanceof HTMLButtonElement && button.disabled) button.disabled = false;
      if (button.getAttribute('aria-disabled') === 'true') button.removeAttribute('aria-disabled');
    }
    if (!edge) {
      hideChromePromotion(root);
      return;
    }
    const banner = document.getElementById('banner');
    const download = banner?.querySelector('[role="banner"] a[href]');
    if (download) {
      const url = new URL(download.href);
      if (url.hostname === 'www.microsoft.com' && /^(?:\/[a-z-]+)?\/edge(?:\/|$)/i.test(url.pathname))
        banner.hidden = true;
    }
  }

  window.addEventListener('click', event => {
    if (!event.isTrusted || event.button !== 0) return;
    const button = event.target instanceof Element && event.target.closest(selector);
    const listing = button && getListing(button);
    if (!listing) return;
    event.preventDefault();
    event.stopImmediatePropagation();
    const install = new URL('https://start.ecjtu.invalid/browser/extensions.html');
    install.searchParams.set('store', listing);
    window.open(install.href, '_blank', 'noopener');
  }, true);
  let path = location.pathname;
  const dirty = new Set();
  new MutationObserver(records => {
    const scheduled = dirty.size > 0;
    if (location.pathname !== path) {
      path = location.pathname;
      dirty.add(document);
    } else {
      for (const record of records) {
        if (record.type === 'childList') {
          for (const node of record.addedNodes) {
            if (node instanceof Element) dirty.add(node);
            else if (node.nodeType === Node.TEXT_NODE) dirty.add(record.target);
          }
        } else {
          const target = record.target;
          const root = target instanceof Element ? target : target.parentElement;
          if (root) dirty.add(root);
        }
      }
    }
    if (scheduled || !dirty.size) return;
    requestAnimationFrame(() => {
      const roots = Array.from(dirty);
      for (const root of roots) {
        if (!root.isConnected) continue;
        let parent = root.parentNode;
        while (parent && !dirty.has(parent)) parent = parent.parentNode;
        if (!parent) enableInstallButtons(root);
      }
      dirty.clear();
    });
  }).observe(document, {
    childList: true, characterData: true, subtree: true, attributes: true,
    attributeFilter: ['disabled', 'aria-disabled', 'aria-label'],
  });
  enableInstallButtons(document);
})();
