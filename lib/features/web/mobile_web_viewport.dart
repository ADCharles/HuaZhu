// Scroll events from nested elements do not bubble to the window.
const mobileWebViewportEvents = r'''
(() => {
  if (window !== window.top || window.__hzViewportEvents) return;
  window.__hzViewportEvents = true;
  let frame, idle;
  const notify = () => {
    if (document.hidden || frame || idle) return;
    frame = requestAnimationFrame(() => {
      frame = 0;
      if (!document.hidden && !idle) {
        window.flutter_inappwebview?.callHandler('ecjtuViewportSettled');
      }
    });
  };
  const options = {capture: true, passive: true};
  if ('onscrollend' in document && 'onscrollend' in Element.prototype) {
    document.addEventListener('scrollend', notify, options);
  } else {
    document.addEventListener('scroll', () => {
      clearTimeout(idle);
      idle = setTimeout(() => {
        idle = 0;
        notify();
      }, 120);
    }, options);
  }
  if (window.PerformanceObserver?.supportedEntryTypes?.includes('largest-contentful-paint')) {
    const paint = new PerformanceObserver(notify);
    paint.observe({type: 'largest-contentful-paint', buffered: true});
    window.addEventListener('pagehide', () => paint.disconnect(), {once: true});
  }
  window.addEventListener('resize', notify);
  window.addEventListener('pageshow', event => {
    if (event.persisted) notify();
  });
  document.addEventListener('visibilitychange', notify);
})();
''';

// Used on iOS and when Android cannot supply a trustworthy raster.
const mobileWebEdgeColors = r'''
(() => {
  if (!document.body || !innerWidth || !innerHeight || document.hidden) return null;
  const edge = y => {
    const votes = new Map();
    for (const f of [.01, .1, .5, .9, .99]) {
      for (const node of document.elementsFromPoint(innerWidth * f, y)) {
        const css = getComputedStyle(node).backgroundColor;
        if (!css.startsWith('rgb(')) continue;
        const rgb = css.match(/[0-9]+/g);
        if (!rgb || rgb.length !== 3) continue;
        const color = (rgb[0] << 16) | (rgb[1] << 8) | +rgb[2];
        votes.set(color, (votes.get(color) || 0) + 1);
        break;
      }
    }
    return [...votes].sort((a, b) => b[1] - a[1])[0]?.[0] ?? null;
  };
  return [edge(1), edge(innerHeight - 2)];
})()
''';
