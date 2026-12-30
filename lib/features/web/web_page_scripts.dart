import 'dart:convert';

class WebPageScripts {
  WebPageScripts._();
  static String mobileApplicationRequestHeadersFor(String marker) => '';
  static String campusAccent(bool green) => _campusAccent.replaceFirst(
    'ACCENT_COLOR', green ? '#54804b' : '#0d74ce',
  );

  static const _campusAccent = r'''
(function installAccent() {
  if (!/(^|\.)campus\.invalid$/i.test(location.hostname)) return;
  const root = document.documentElement;
  if (!root) {
    const ready = new MutationObserver(() => {
      if (!document.documentElement) return;
      ready.disconnect();
      installAccent();
    });
    ready.observe(document, {childList:true});
    return;
  }
  root.style.setProperty('--hz-primary', 'ACCENT_COLOR');
  if (root.hasAttribute('data-hz-accent')) return;
  root.setAttribute('data-hz-accent', '1');
  const green = /#54804b\b|rgb\(\s*84,\s*128,\s*75\s*\)/gi;
  function recolor(style) {
    for (const key of Array.from(style)) {
      if (!/color|^background$|^border$|^fill$|^stroke$|^--/.test(key) || key === '--hz-primary') continue;
      const value = style.getPropertyValue(key);
      if (value.includes('var(--hz-primary)')) continue;
      const updated = value.replace(green, 'var(--hz-primary)');
      if (value !== updated) style.setProperty(key, updated, style.getPropertyPriority(key));
    }
  }
  function rules(list) {
    for (const rule of list) {
      if (rule.style) recolor(rule.style);
      if (rule.cssRules) rules(rule.cssRules);
    }
  }
  function inspect(node) {
    if (node.matches('style,link[rel=stylesheet]')) {
      try { if (node.sheet) rules(node.sheet.cssRules); } catch {}
    } else if (node.style && /54804b|84,\s*128,\s*75/i.test(node.getAttribute('style') || '')) {
      recolor(node.style);
    }
  }
  const targets = 'style,link[rel=stylesheet],[style]';

  document.querySelectorAll(targets).forEach(inspect);
  document.addEventListener('load', e => {
    if (e.target?.localName === 'link') inspect(e.target);
  }, true);
  new MutationObserver(changes => {
    const updates = new Set();
    const added = new Set();
    for (const change of changes) {
      if (change.type === 'attributes' || change.target.localName === 'style') {
        updates.add(change.target);
      } else {
        for (const node of change.addedNodes) {
          if (node.nodeType === 1 && node.isConnected) added.add(node);
        }
      }
    }
    for (const node of added) {
      if (added.has(node.parentElement)) continue;
      if (node.matches(targets)) updates.add(node);
      if (node.firstElementChild) node.querySelectorAll(targets).forEach(el => updates.add(el));
    }
    for (const el of updates) if (el.isConnected) inspect(el);
  }).observe(root, { childList: true, subtree: true, attributes: true, attributeFilter: ['style'] });
})();
''';

  static const mobileSelectPicker = r'''
(() => {
  if (window.__ecjtuSelectPicker) return;
  window.__ecjtuSelectPicker = true;
  let busy = false;
  document.addEventListener('mousedown', async event => {
    const select = event.target.closest && event.target.closest('select');
    if (!select || select.disabled || select.multiple || select.size > 1 ||
        !window.flutter_inappwebview?.callHandler) return;
    event.preventDefault();
    if (busy) return;
    busy = true;
    try {
      const options = Array.from(select.options).map((option, index) => ({
        index, label: option.label || option.text, disabled: option.disabled ||
          (option.parentElement.tagName === 'OPTGROUP' && option.parentElement.disabled)
      }));
      const index = await window.flutter_inappwebview.callHandler(
        'ecjtuSelectPicker', { options, selected: select.selectedIndex });
      if (Number.isInteger(index) && options[index] && !options[index].disabled &&
          select.isConnected && select.selectedIndex !== index) {
        select.selectedIndex = index;
        select.dispatchEvent(new Event('input', { bubbles: true }));
        select.dispatchEvent(new Event('change', { bubbles: true }));
      }
    } finally { busy = false; }
  }, true);
})();
''';

  static String physicsCasLogin(
    String studentId,
    String password, {
    bool ios = false,
  }) => '';


  static const physicsMobilePortalLogin = '';

  static const desktopPanePresentation = r'''
(() => {
  'use strict';
  const apply = () => {
    const root = document.documentElement;
    if (!root || document.getElementById('ecjtu-desktop-pane-style')) return;
    const style = document.createElement('style');
    style.id = 'ecjtu-desktop-pane-style';
    style.textContent = `
      html {
        overflow-x: auto !important;
        overflow-y: auto !important;
        scrollbar-gutter: stable;
        overscroll-behavior: none;
      }
      uni-page-wrapper {
        overflow-x: auto !important;
        overflow-y: auto !important;
        scrollbar-gutter: stable;
        overscroll-behavior: none;
      }
      body {
        min-height: 100% !important;
      }
    `;
    (document.head || root).appendChild(style);
  };
  apply();
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', apply, { once: true });
  }
})();
''';

  static const desktopScrollbars = r'''
(() => {
  const apply = () => {
    const root = document.documentElement;
    if (!root || document.getElementById('ecjtu-desktop-scrollbars')) return;
    const style = document.createElement('style');
    style.id = 'ecjtu-desktop-scrollbars';
    style.textContent = `
      html, body, body * {
        scrollbar-width: auto !important;
        scrollbar-color: auto !important;
      }
      html::-webkit-scrollbar, body::-webkit-scrollbar,
      body *::-webkit-scrollbar {
        display: block !important;
        width: 12px !important;
        height: 12px !important;
      }
      ::-webkit-scrollbar-thumb {
        background: rgba(100, 100, 100, .55) !important;
        border: 2px solid transparent !important;
        border-radius: 8px !important;
        background-clip: padding-box !important;
        min-height: 28px !important;
        min-width: 28px !important;
      }
      ::-webkit-scrollbar-thumb:hover {
        background-color: rgba(100, 100, 100, .8) !important;
      }
      ::-webkit-scrollbar-track, ::-webkit-scrollbar-corner {
        background: rgba(128, 128, 128, .12) !important;
      }
    `;
    (document.head || root).appendChild(style);
  };
  apply();
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', apply, { once: true });
  }
})();
''';

  static const mobileViewport = r'''
(() => {
  'use strict';
  const content = 'width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no, viewport-fit=cover';
  const apply = () => {
    let viewport = document.querySelector('meta[name="viewport"]');
    if (!viewport) {

      if (!document.head && document.readyState === 'loading') return;
      const parent = document.head || document.documentElement;
      if (!parent) return;
      viewport = document.createElement('meta');
      viewport.setAttribute('name', 'viewport');
      viewport.dataset.ecjtuCreated = 'true';
      parent.appendChild(viewport);
    }
    if (!viewport.hasAttribute('data-ecjtu-original-content')) {
      viewport.setAttribute('data-ecjtu-original-content', viewport.getAttribute('content') || '');
    }
    if (viewport.getAttribute('content') !== content) {
      viewport.setAttribute('content', content);
    }
  };
  apply();
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', apply, { once: true });
  }
})();
''';

  static const restoreViewport = r'''
(() => {
  'use strict';
  const viewport = document.querySelector('meta[name="viewport"]');
  if (!viewport) return;
  if (viewport.dataset.ecjtuCreated === 'true') {
    viewport.remove();
    return;
  }
  if (viewport.hasAttribute('data-ecjtu-original-content')) {
    viewport.setAttribute('content', viewport.getAttribute('data-ecjtu-original-content') || '');
    viewport.removeAttribute('data-ecjtu-original-content');
  }
})();
''';

  static String courseSystem2Credentials({
    required String studentId,
    required String password,
  }) => '';

  static const mobileApplicationRequestHeaders = '';

  static const mobileApplicationCompatibility = '';

  static String smartWorkIdentity(Map<String, dynamic> identity) => '';

  static String smartWorkToken(String token, String studentId) => '';


  static String campusPortalLogin({
    required String account,
    required String password,
    required String ispSuffix,
  }) => '';

  static String quickLeave(Map<String, String> payload) => '';

  static String counselorEvaluation(({String id, bool submit}) mode) => '';



  static const mutualEvaluation = '';
}
