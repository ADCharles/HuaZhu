part of 'chat_settings_dialog.dart';

class _WebSearchDraft {
  WebSearchSettings? value;
  WebSearchSettings? _saved;
  AiChatCancellation? test;
  String? report;
  String? error;
  WebSearchEngine? invalid;
  WebSearchEngine? current;
  bool ordering = false;
  bool get hasDetail => current != null || ordering;
  String get pageTitle => ordering ? '搜索顺序' : current?.label ?? '联网搜索';
  List<WebSearchEngine> get external => value!.sources
      .where((engine) => engine != WebSearchEngine.native)
      .toList();

  final times = <WebSearchEngine, TextEditingController>{};
  final counts = <WebSearchEngine, TextEditingController>{};
  final endpoint = TextEditingController();
  final _edits = <WebSearchEngine, TextEditingController>{};
  final removed = <WebSearchEngine, int>{};
  final _disabledPositions = <WebSearchEngine, int>{};

  TextEditingController inputFor(WebSearchEngine engine) =>
      _edits.putIfAbsent(engine, TextEditingController.new);

  void reset(WebSearchSettings saved) {
    value = _saved = saved;
    endpoint.text = saved.endpoint;
    open(null);
    for (final entry in times.entries) {
      entry.value.text = '${saved.timeoutFor(entry.key)}';
    }
    for (final entry in counts.entries) {
      entry.value.text = '${saved.limitFor(entry.key)}';
    }
    clearFeedback();
    removed.clear();
    _disabledPositions.clear();
    for (final input in _edits.values) {
      input.clear();
    }
  }

  void discard() {
    if (_saved case final saved?) reset(saved);
  }

  void stopTest() {
    test?.cancel();
    test = null;
    report = null;
  }

  void clearFeedback() {
    stopTest();
    invalid = null;
    error = null;
  }

  void open(WebSearchEngine? source, {bool order = false}) {
    current = source;
    ordering = order;
  }

  void enable(WebSearchEngine source, bool enabled) {
    final sources = [...value!.sources];
    final index = sources.indexOf(source);
    if (enabled == (index >= 0)) return;
    if (enabled) {
      final previous =
          removed.remove(source) ?? _disabledPositions.remove(source);
      sources.insert(
        previous == null || previous < 0
            ? sources.length
            : math.min(previous, sources.length),
        source,
      );
    } else {
      _disabledPositions[source] = index;
      sources.removeAt(index);
    }
    value = value!.copyWith(sources: sources);
  }

  void move(int from, int to) {
    final list = external;
    list.insert(to, list.removeAt(from));
    var position = 0;
    value = value!.copyWith(
      sources: [
        for (final item in value!.sources)
          if (item == WebSearchEngine.native) item else list[position++],
      ],
    );
  }

  void toggleRemoval(WebSearchEngine source) {
    final sources = [...value!.sources];
    final previous = removed.remove(source);
    if (previous == null) {
      removed[source] = sources.indexOf(source);
      sources.remove(source);
      _edits[source]?.clear();
    } else if (previous >= 0) {
      sources.insert(math.min(previous, sources.length), source);
    }
    value = value!.copyWith(sources: sources);
  }

  WebSearchSettings? _invalid(WebSearchEngine source, String message) {
    invalid = source;
    error = message;
    return null;
  }

  WebSearchSettings? buildSettings({WebSearchEngine? only}) {
    final current = only == null
        ? value!
        : value!.copyWith(
            sources: [only],
            automatic: false,
            keys: {if (only.needsKey) only: value!.keyFor(only)},
          );
    final keys = Map.of(current.keys);
    for (final entry in _edits.entries) {
      final text = entry.value.text.trim();
      if (text.isNotEmpty && (only == null || only == entry.key)) {
        keys[entry.key] = text;
      }
    }
    keys.removeWhere((source, _) => removed.containsKey(source));
    var next = current.copyWith(
      keys: Map.unmodifiable(keys),
      endpoint: only == null || only.needsEndpoint ? endpoint.text.trim() : '',
    );
    for (final source in {...current.sources, if (only == null) ...times.keys}) {
      final active = current.sources.contains(source);
      if (active && !next.readyFor(source)) {
        return _invalid(
          source,
          source.needsEndpoint
              ? '请填写有效的 SearXNG 服务地址'
              : '请填写 ${source.label} 的 API 密钥',
        );
      }
      if (!times.containsKey(source)) continue;
      final seconds = int.tryParse(times[source]!.text.trim(), radix: 10);
      if (seconds == null ||
          seconds < 1 ||
          seconds > WebSearchSettings.maxTimeoutSeconds) {
        if (active) {
          return _invalid(source, '请填写有效的超时秒数');
        }
        continue;
      }
      int? count;
      if (source != WebSearchEngine.native) {
        count = int.tryParse(counts[source]!.text.trim(), radix: 10);
        if (count == null || count < 1 || count > source.maxResults) {
          if (active) {
            return _invalid(source, '结果条数请填 1 至 ${source.maxResults}');
          }
          continue;
        }
      }
      final newTime = seconds == next.timeoutFor(source) ? null : seconds;
      final newCount = count == next.limitFor(source) ? null : count;
      if (newTime != null || newCount != null) {
        next = next.withLimits(source, count: newCount, seconds: newTime);
      }
    }
    if (only == null && !next.readyFor(WebSearchEngine.searxng)) {
      next = next.copyWith(endpoint: current.endpoint);
    }
    return next;
  }

  void dispose() {
    stopTest();
    value = _saved = null;
    endpoint.dispose();
    for (final input in [...times.values, ...counts.values]) {
      input.dispose();
    }
    for (final input in _edits.values) {
      input.clear();
      input.dispose();
    }
  }
}

extension _WebSearchSettingsPage on _AiChatSettingsDialogState {
  bool get _searchDetailOpen =>
      _section == AiChatSettingsSection.webSearch &&
      _webSearch?.hasDetail == true;

  Widget _webSearchPage(BuildContext context, {required bool nested}) {
    final draft = _webSearch!;
    final value = draft.value;
    if (value == null) {
      if (draft.error == null)
        return const Center(child: SheetActivityIndicator());
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(draft.error!),
            const SizedBox(height: 10),
            AiChatAction(label: '重试', onPressed: _loadWebSearch),
          ],
        ),
      );
    }
    final colors = EcjtuGlass.of(context);
    final order = draft.external;
    final current = draft.current;
    final size = nested ? 16.0 : 14.0;
    Widget group(List<Widget> rows) => nested
        ? _group(context, rows)
        : EcjtuCard(
            padding: EdgeInsets.zero,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final row in rows) ...[
                  if (row != rows.first)
                    Divider(
                      height: 1,
                      indent: 16,
                      color: colors.text.withValues(alpha: .1),
                    ),
                  row,
                ],
              ],
            ),
          );

    Widget link(
      String key,
      String title,
      String trailing,
      VoidCallback action,
    ) => Semantics(
      button: true,
      child: InkWell(
        key: ValueKey('ai-web-search-$key'),
        onTap: _saving ? null : () => _editWebSearch(action),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: nested ? 52 : 46),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      title,
                      style: TextStyle(fontSize: size, color: colors.text),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                if (trailing.isNotEmpty)
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: math.min(
                        240,
                        MediaQuery.sizeOf(context).width * .36,
                      ),
                    ),
                    child: Text(
                      trailing,
                      textAlign: TextAlign.end,
                      style: TextStyle(fontSize: size - 2, color: colors.muted),
                    ),
                  ),
                const SizedBox(width: 8),
                Icon(
                  CupertinoIcons.chevron_right,
                  size: 15,
                  color: colors.muted,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    return _settingsScroll(
      pageKey: PageStorageKey(('web-search', draft.pageTitle)),
      nested: nested,
      beforeModels: const [],
      buildModel: null,
      footer: const [],
      children: [
        if (nested) const SizedBox(height: 22),
        if (draft.ordering)
          group([_searchOrder(context, draft, size)])
        else if (current != null)
          ..._searchService(context, current, draft, group, size)
        else ...[
          group([
            _row(
              '自动切换搜索源',
              EcjtuSwitch(
                key: const ValueKey('ai-web-search-automatic'),
                value: value.automatic,
                onChanged: _saving
                    ? null
                    : (on) => _editWebSearch(() {
                        draft.value = draft.value!.copyWith(automatic: on);
                      }),
              ),
              minWidth: 63,
              showBottomBorder: false,
            ),
            link(
              'order',
              '搜索顺序',
              order.isEmpty ? '未启用搜索源' : '${order.length} 个搜索源',
              () => draft.open(null, order: true),
            ),
          ]),
          _heading(context, '外部搜索服务'),
          group([
            for (final source in WebSearchEngine.values)
              if (source != WebSearchEngine.native)
                link(
                  'details-${source.name}',
                  source.label,
                  order.contains(source) ? '已启用' : '',
                  () => draft.open(source),
                ),
          ]),
        ],
        if (current != null) ...[
          const SizedBox(height: 18),
          _serviceAction(
            'ai-web-search-test-${current.name}',
            draft.test == null ? CupertinoIcons.search : CupertinoIcons.stop_circle,
            draft.test == null ? '测试搜索' : '取消测试',
            _saving ? null : _testSearchSource,
          ),
        ],
        if (draft.report != null || draft.error != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Semantics(liveRegion: true, child: Text(
              draft.error ?? draft.report!,
              style: TextStyle(
                fontSize: size - 2,
                color: draft.error != null ? Theme.of(context).colorScheme.error : colors.muted,
              ),
            )),
          ),
      ],
    );
  }

  Widget _searchOrder(
    BuildContext context,
    _WebSearchDraft draft,
    double size,
  ) {
    final colors = EcjtuGlass.of(context);
    final order = draft.external;
    if (order.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          '尚未启用搜索服务',
          style: TextStyle(color: colors.muted, fontSize: size - 1),
        ),
      );
    }
    return ReorderableListView.builder(
      key: const ValueKey('ai-web-search-order-list'),
      padding: EdgeInsets.zero,
      primary: false,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      buildDefaultDragHandles: false,
      itemCount: order.length,
      onReorderItem: (from, to) {
        if (!_saving && from != to) _editWebSearch(() => draft.move(from, to));
      },
      proxyDecorator: (child, _, animation) => Material(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(14),
        elevation: 3,
        child: child,
      ),
      itemBuilder: (context, i) {
        final source = order[i];
        return Padding(
          key: ValueKey('ai-web-search-rank-${source.name}'),
          padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
          child: Row(
            children: [
              SizedBox(
                width: 32,
                child: Text(
                  '${i + 1}',
                  style: TextStyle(fontSize: size - 1, color: colors.muted),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 15),
                  child: Text(
                    source.label,
                    style: TextStyle(fontSize: size, color: colors.text),
                  ),
                ),
              ),
              if (order.length > 1)
                ReorderableDragStartListener(
                  key: ValueKey('ai-web-search-drag-${source.name}'),
                  index: i,
                  enabled: !_saving,
                  child: SizedBox.square(
                    dimension: 48,
                    child: Icon(
                      CupertinoIcons.line_horizontal_3,
                      color: colors.muted,
                      size: 21,
                      semanticLabel: '调整${source.label}顺序',
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  List<Widget> _searchService(
    BuildContext context,
    WebSearchEngine source,
    _WebSearchDraft draft,
    Widget Function(List<Widget>) group,
    double size,
  ) {
    final colors = EcjtuGlass.of(context);
    final value = draft.value!;
    final deleting = draft.removed.containsKey(source);
    final name = source.name;
    final hasKey = value.keyFor(source).isNotEmpty;
    final inputStyle = TextStyle(fontSize: size, color: colors.text);
    final secondary = inputStyle.copyWith(color: colors.muted);
    Widget field(
      String key,
      TextEditingController controller, {
      String? hint,
      bool secret = false,
      String? unit,
    }) => TextFormField(
      key: ValueKey('ai-web-search-$key'),
      controller: controller,
      enabled: !_saving,
      onChanged: _onWebSearchInput,
      obscureText: secret,
      autocorrect: false,
      enableSuggestions: false,
      enableIMEPersonalizedLearning: !secret,
      autofillHints: null,
      style: inputStyle,
      textAlign: TextAlign.end,
      textAlignVertical: TextAlignVertical.center,
      keyboardType: unit != null
          ? TextInputType.number
          : secret ? TextInputType.visiblePassword : TextInputType.url,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: secondary,
        suffix: unit == null ? null : Padding(
          padding: const EdgeInsetsDirectional.only(start: 5),
          child: Text(unit, style: secondary),
        ),
        border: InputBorder.none,
        enabledBorder: InputBorder.none,
        focusedBorder: InputBorder.none,
        disabledBorder: InputBorder.none,
        filled: false,
        contentPadding: EdgeInsets.zero,
        isDense: true,
      ),
      contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
    );
    Widget line(String label, Widget editor, {Widget? action}) => Padding(
      padding: EdgeInsetsDirectional.only(start: 16, end: action == null ? 16 : 6),
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: CupertinoSheetRoute.hasParentSheet(context) ? 48 : 44),
        child: Row(children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .35),
            child: Text(label, style: inputStyle),
          ),
          const SizedBox(width: 12),
          Expanded(child: editor),
          if (action != null) action,
        ]),
      ),
    );
    Widget number(
      String key,
      String title,
      String unit,
      TextEditingController input,
    ) => line(title, field('$key-$name', input, unit: unit));
    return [
      group([
        _row(
          '启用搜索',
          EcjtuSwitch(
            key: ValueKey('ai-web-search-source-$name'),
            value: value.sources.contains(source),
            onChanged: _saving
                ? null
                : (on) => _editWebSearch(() => draft.enable(source, on)),
          ),
          minWidth: 63,
          showBottomBorder: false,
        ),
        if (source.needsEndpoint)
          line('服务地址', field('endpoint', draft.endpoint, hint: '输入网址'))
        else if (source.needsKey)
          line(
            'API 密钥',
            deleting ? Text('保存后删除密钥', textAlign: TextAlign.end, style: secondary)
              : field('key-$name', draft.inputFor(source), secret: true, hint: hasKey ? '已保存' : '输入密钥'),
            action: !hasKey ? null : AiChatCompactAction(
              key: ValueKey('ai-web-search-delete-$name'),
              tooltip: '${deleting ? '保留' : '删除'}${source.label} 密钥',
              glyph: Icon(deleting ? CupertinoIcons.arrow_uturn_left : CupertinoIcons.trash),
              onPressed: _saving ? null : () => _editWebSearch(() => draft.toggleRemoval(source)),
            ),
          ),
      ]),
      _heading(context, '请求设置'),
      group([
        number(
          'count',
          '搜索结果',
          '条',
          draft.counts.putIfAbsent(
            source,
            () => TextEditingController(text: '${value.limitFor(source)}'),
          ),
        ),
        number(
          'timeout',
          '超时时间',
          '秒',
          draft.times.putIfAbsent(
            source,
            () => TextEditingController(text: '${value.timeoutFor(source)}'),
          ),
        ),
      ]),
    ];
  }

  Widget _modelSearchOptions() {
    // Old profiles share a search order. Only read it for models that still
    // inherit that order, and keep external credentials out of the editor.
    return ValueListenableBuilder(
      valueListenable: _capabilities,
      builder: (context, caps, _) => FutureBuilder<WebSearchSettings>(
        future: caps.searchMode == null
            ? _legacySearch ??= widget.webSearchStore.load().then(
                (settings) => settings.copyWith(keys: const {}),
                onError: (_) => const WebSearchSettings(),
              )
            : null,
        builder: (context, snapshot) {
          final saved = snapshot.data ?? const WebSearchSettings();
          final mode = caps.searchMode ?? saved.legacyMode;
          final enabled = mode != AiSearchMode.disabled;
          final editable =
              !_saving &&
              !_loadingModelProfile &&
              !_testingConversation &&
              (caps.searchMode != null || snapshot.hasData) &&
              caps.toolsEnabled;
          final config = _draft();
          final compatible = {
            for (final provider in WebSearchSettings.adaptersFor(
              config.protocol,
            ))
              provider.name: provider,
          };
          final id = caps.searchMode == null
              ? saved.overrideFor(config)?.name
              : caps.searchAdapter;
          final adapter = compatible[id]?.name ?? '';
          void change(AiSearchMode next, [String? wire]) {
            _capabilities.value = caps.copyWith(
              searchMode: next,
              searchAdapter: wire ?? adapter,
            );
          }

          Widget option(String label, Widget child) => Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
            child: Row(
              children: [
                Expanded(
                  flex: 2,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 14,
                      color: EcjtuGlass.of(context).muted,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(flex: 3, child: child),
              ],
            ),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _row(
                '联网搜索',
                EcjtuSwitch(
                  key: const ValueKey('ai-model-web-search'),
                  value: enabled && caps.toolsEnabled,
                  onChanged: !editable
                      ? null
                      : (on) => change(
                          on
                              ? AiSearchMode.modelFirst
                              : AiSearchMode.disabled,
                        ),
                ),
                minWidth: 63,
                showBottomBorder: !enabled,
              ),
              if (enabled && caps.toolsEnabled) ...[
                option(
                  '搜索方式',
                  _selectField<AiSearchMode>(
                    key: const ValueKey('ai-model-search-mode'),
                    value: mode,
                    items: const [
                      AiSearchMode.modelFirst,
                      AiSearchMode.externalFirst,
                      AiSearchMode.modelOnly,
                      AiSearchMode.externalOnly,
                    ],
                    labelBuilder: (item) => switch (item) {
                      AiSearchMode.disabled => '关闭',
                      AiSearchMode.modelFirst => '内置优先',
                      AiSearchMode.externalFirst => '外部优先',
                      AiSearchMode.modelOnly => '仅用内置',
                      AiSearchMode.externalOnly => '仅用外部',
                    },
                    enabled: editable,
                    onChanged: change,
                  ),
                ),
                if (mode != AiSearchMode.externalOnly && (adapter.isNotEmpty ||
                    ProviderWebSearch.isRelay(
                      Uri.tryParse(config.baseUrl)?.host ?? '',
                    ) ||
                    const WebSearchSettings().nativeConfigFor(config) == null))
                  option(
                    '搜索接口',
                    _selectField<String>(
                      key: const ValueKey('ai-model-search-adapter'),
                      value: adapter,
                      items: ['', ...compatible.keys],
                      labelBuilder: (name) => name.isEmpty
                          ? '跟随服务'
                          : compatible[name] == ProviderWebSearch.grok
                          ? 'Grok'
                          : compatible[name]!.label,
                      enabled: editable,
                      onChanged: (name) => change(mode, name),
                    ),
                  ),
                const SizedBox(height: 8),
              ],
            ],
          );
        },
      ),
    );
  }
}
