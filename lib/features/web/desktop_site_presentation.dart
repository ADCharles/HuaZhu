class DesktopSitePresentation {
  const DesktopSitePresentation._();

  static const smartWork = r'''
(() => {
  if (location.hostname !== 'campus.invalid' ||
      !location.pathname.startsWith('/sample/ccbf122279')) return;
  const configure = config => {
    if (!config || typeof config !== 'object') return config;
    const style = config.globalStyle || (config.globalStyle = {});
    // Uni's default 960px breakpoint doubles rem sizes in a narrow desktop pane.
    // Keep its desktop rpx base while letting block widths use the real viewport.
    style.rpxCalcMaxDeviceWidth = 375;
    style.rpxCalcBaseDeviceWidth = 375;
    return config;
  };
  const descriptor = Object.getOwnPropertyDescriptor(window, '__uniConfig');
  if (!descriptor || descriptor.configurable) {
    let config = configure(window.__uniConfig);
    Object.defineProperty(window, '__uniConfig', {
      configurable: true,
      enumerable: true,
      get: () => config,
      set: value => { config = configure(value); }
    });
  } else {
    configure(window.__uniConfig);
  }
})();
''';
}
