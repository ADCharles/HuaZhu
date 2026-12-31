part of 'chat_settings_dialog.dart';

class _WebSearchDraft {
  WebSearchSettings? value;
  WebSearchSettings? _saved;
  String? error;
  WebSearchEngine? invalid;
  bool advanced = false;
  WebSearchEngine? expanded;
  final times = <WebSearchEngine, TextEditingController>{};
  final counts = <WebSearchEngine, TextEditingController>{};
  final endpoint = TextEditingController();
  final _edits = <WebSearchEngine, TextEditingController>{};
  final removed = <WebSearchEngine, int>{};
  final anchors = {
    for (final source in WebSearchEngine.values) source: GlobalKey(),
  };
  final status = GlobalKey();

  TextEditingController inputFor(WebSearchEngine engine) =>
      _edits.putIfAbsent(engine, TextEditingController.new);

  void reset(WebSearchSettings saved) {
    value = _saved = saved;
    endpoint.text = saved.endpoint;
    advanced = false;
    expanded = null;
    for (final entry in times.entries) {
      entry.value.text = '${saved.timeoutFor(entry.key)}';
    }
    for (final entry in counts.entries) {
      entry.value.text = '${saved.limitFor(entry.key)}';
    }
    clearError();
    removed.clear();
    for (final input in _edits.values) {
      input.clear();
    }
  }

  void discard() {
    if (_saved case final saved?) reset(saved);
  }

  void clearError() {
    invalid = null;
    error = null;
  }

  void expand(WebSearchEngine? source) {
    expanded = source;
    advanced = false;
  }

  void enable(WebSearchEngine source, bool enabled) {
    final sources = [...value!.sources]..remove(source);
    if (enabled) {
      removed.remove(source);
      sources.add(source);
      final missingKey =
          source.needsKey &&
          value!.keyFor(source).isEmpty &&
          (_edits[source]?.text.trim().isEmpty ?? true);
      final missingAddress =
          source.needsEndpoint &&
          !value!.copyWith(endpoint: endpoint.text.trim()).readyFor(source);
      expand(missingKey || missingAddress ? source : null);
    } else if (expanded == source) {
      expand(null);
    }
    value = value!.copyWith(sources: sources);
  }

  void move(WebSearchEngine source, int delta) {
    final sources = [...value!.sources];
    final index = sources.indexOf(source);
    final target = index + delta;
    if (index < 0 || target < 0 || target >= sources.length) return;
    sources.insert(target, sources.removeAt(index));
    value = value!.copyWith(sources: sources);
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

  WebSearchSettings? _invalid(
    WebSearchEngine source,
    String message, {
    bool limits = false,
  }) {
    advanced = limits;
    invalid = source;
    error = message;
    return null;
  }

  WebSearchSettings? buildSettings() {
    final current = value!;
    final keys = Map.of(current.keys);
    for (final entry in _edits.entries) {
      final text = entry.value.text.trim();
      if (text.isNotEmpty) keys[entry.key] = text;
    }
    keys.removeWhere((source, _) => removed.containsKey(source));
    var next = current.copyWith(
      keys: Map.unmodifiable(keys),
      endpoint: endpoint.text.trim(),
    );
    for (final source in {...current.sources, ...times.keys}) {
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
      if (seconds == null || seconds < 1 || seconds > 180) {
        if (active) {
          return _invalid(source, '等待时间请填 1 至 180 秒', limits: true);
        }
        continue;
      }
      int? count;
      if (source != WebSearchEngine.native) {
        count = int.tryParse(counts[source]!.text.trim(), radix: 10);
        if (count == null || count < 1 || count > source.maxResults) {
          if (active) {
            return _invalid(
              source,
              '结果条数请填 1 至 ${source.maxResults}',
              limits: true,
            );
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
    if (!next.readyFor(WebSearchEngine.searxng)) {
      next = next.copyWith(endpoint: current.endpoint);
    }
    return next;
  }

  void dispose() {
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
  void _revealSearchRow(GlobalKey key) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final target = key.currentContext;
      if (!mounted ||
          _section != AiChatSettingsSection.webSearch ||
          target == null) {
        return;
      }
      Scrollable.ensureVisible(
        target,
        alignment: .4,
        duration: MediaQuery.disableAnimationsOf(target)
            ? Duration.zero
            : const Duration(milliseconds: 180),
        curve: Curves.easeOut,
      );
    });
  }

  Widget _webSearchPage(BuildContext context, {required bool nested}) {
    final draft = _webSearch!;
    final value = draft.value;
    if (value == null) {
      if (draft.error == null) {
        return const Center(child: SheetActivityIndicator());
      }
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
    final theme = Theme.of(context);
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
    final automatic = _row(
      '自动切换搜索源',
      EcjtuSwitch(
        key: const ValueKey('ai-web-search-automatic'),
        value: value.automatic,
        onChanged: _saving
            ? null
            : (enabled) => _editWebSearch(() {
                draft.value = value.copyWith(automatic: enabled);
              }),
      ),
      detail: value.automatic ? '不可用时按顺序尝试下一个。' : '只使用排在第一位的搜索源。',
      minWidth: 48,
      showBottomBorder: false,
    );
    return _settingsScroll(
      nested: nested,
      beforeModels: const [],
      buildModel: null,
      footer: const [],
      children: [
        if (nested) const SizedBox(height: 22),
        KeyedSubtree(key: draft.status, child: group([automatic])),
        if (draft.error != null && draft.invalid == null)
          _searchDetail(context, draft.error!, error: true),
        if (nested)
          _heading(context, '搜索顺序')
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 10),
            child: Text('搜索顺序', style: theme.textTheme.titleSmall),
          ),
        group([
          for (final source in {...value.sources, ...WebSearchEngine.values})
            _webSearchRow(context, draft, source, nested: nested),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: _searchDetail(context, '本机所有账号共用，保存后下次发消息时生效。'),
        ),
      ],
    );
  }

  Widget _searchDetail(
    BuildContext context,
    String text, {
    bool error = false,
  }) => Padding(
    padding: const EdgeInsets.only(top: 6),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        fontSize: 14,
        height: 1.4,
        color: error
            ? Theme.of(context).colorScheme.error
            : EcjtuGlass.of(context).muted,
      ),
    ),
  );

  Widget _webSearchRow(
    BuildContext context,
    _WebSearchDraft draft,
    WebSearchEngine source, {
    required bool nested,
  }) {
    final value = draft.value!;
    final index = value.sources.indexOf(source);
    final enabled = index != -1;
    final deleting = draft.removed.containsKey(source);
    final expanded = draft.expanded == source;
    final name = source.name;
    final label = source.label;
    final anchor = draft.anchors[source]!;
    final colors = EcjtuGlass.of(context);
    final hasKey = value.keyFor(source).isNotEmpty;
    void change(VoidCallback edit) {
      _editWebSearch(edit);
      _revealSearchRow(anchor);
    }

    Widget move(int delta) {
      final up = delta < 0;
      final target = index + delta;
      return AiChatCompactAction(
        key: ValueKey('ai-web-search-${up ? 'up' : 'down'}-$name'),
        tooltip: '${up ? '上移' : '下移'}$label',
        glyph: Icon(up ? CupertinoIcons.arrow_up : CupertinoIcons.arrow_down),
        onPressed: _saving || target < 0 || target >= value.sources.length
            ? null
            : () => change(() => draft.move(source, delta)),
      );
    }

    final remove = AiChatCompactAction(
      key: ValueKey('ai-web-search-delete-$name'),
      tooltip: '${deleting ? '保留' : '删除'}$label 密钥',
      glyph: Icon(
        deleting ? CupertinoIcons.arrow_uturn_left : CupertinoIcons.trash,
      ),
      onPressed: _saving
          ? null
          : () => change(() => draft.toggleRemoval(source)),
    );
    return Padding(
      key: anchor,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  expanded: expanded,
                  button: true,
                  child: InkWell(
                    key: ValueKey('ai-web-search-details-$name'),
                    onTap: _saving
                        ? null
                        : () {
                            _editWebSearch(
                              () => draft.expand(expanded ? null : source),
                            );
                            if (!expanded) _revealSearchRow(anchor);
                          },
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 34),
                      child: Row(
                        children: [
                          Icon(
                            expanded
                                ? CupertinoIcons.chevron_down
                                : CupertinoIcons.chevron_right,
                            color: colors.muted,
                            size: 14,
                          ),
                          const SizedBox(width: 8),
                          if (enabled)
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: Text(
                                '${index + 1}',
                                style: TextStyle(
                                  color: colors.accent,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          Expanded(
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: nested ? 16 : 14,
                                color: colors.text,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (enabled && value.sources.length > 1) ...[move(-1), move(1)],
              const SizedBox(width: 8),
              Semantics(
                label: label,
                child: EcjtuSwitch(
                  key: ValueKey('ai-web-search-source-$name'),
                  value: enabled,
                  onChanged: _saving
                      ? null
                      : (on) {
                          _editWebSearch(() => draft.enable(source, on));
                          if (on) _revealSearchRow(anchor);
                        },
                ),
              ),
            ],
          ),
          if (expanded) ...[
            if (deleting)
              Row(
                children: [
                  Expanded(child: _searchDetail(context, '保存后删除密钥。')),
                  remove,
                ],
              )
            else if (source == WebSearchEngine.native)
              _searchDetail(context, _nativeSearchStatus(draft, nested: nested))
            else if (source == WebSearchEngine.bing)
              _searchDetail(context, '网页搜索无需密钥，部分网络可能无法访问。')
            else if (source.needsEndpoint) ...[
              const SizedBox(height: 8),
              TextFormField(
                key: const ValueKey('ai-web-search-endpoint'),
                controller: draft.endpoint,
                enabled: !_saving,
                onChanged: _onWebSearchInput,
                autocorrect: false,
                keyboardType: TextInputType.url,
                decoration: const InputDecoration(
                  labelText: '服务地址',
                  hintText: 'https://search.example.com',
                ),
                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              ),
              _searchDetail(context, '服务需开启 JSON 格式。'),
            ] else if (!deleting && source.needsKey)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        key: ValueKey('ai-web-search-key-$name'),
                        controller: draft.inputFor(source),
                        enabled: !_saving,
                        onChanged: _onWebSearchInput,
                        obscureText: true,
                        autocorrect: false,
                        enableSuggestions: false,
                        enableIMEPersonalizedLearning: false,
                        autofillHints: null,
                        decoration: InputDecoration(
                          hintText: hasKey ? '已保存 · 留空保留' : '输入 API 密钥',
                        ),
                        contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                      ),
                    ),
                    if (hasKey) remove,
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AiChatCompactAction(
                  key: ValueKey('ai-web-search-advanced-$name'),
                  tooltip: '$label 高级设置',
                  label: '高级设置',
                  outlined: true,
                  trailingIcon: draft.advanced
                      ? Icons.expand_less
                      : Icons.expand_more,
                  onPressed: _saving
                      ? null
                      : () => change(() => draft.advanced = !draft.advanced),
                ),
              ),
            ),
            if (draft.advanced) ...[
              if (source == WebSearchEngine.native)
                _nativeSearchAdapter(context, draft),
              _searchLimits(draft, source),
            ],
            if (draft.invalid == source && draft.error != null)
              _searchDetail(context, draft.error!, error: true),
          ],
        ],
      ),
    );
  }

  Widget _searchLimits(_WebSearchDraft draft, WebSearchEngine source) {
    final value = draft.value!;
    Widget field(String key, String label, TextEditingController controller) =>
        Expanded(
          child: TextFormField(
            key: ValueKey('ai-web-search-$key-${source.name}'),
            controller: controller,
            enabled: !_saving,
            keyboardType: TextInputType.number,
            onChanged: _onWebSearchInput,
            decoration: InputDecoration(
              labelText: label,
              isDense: true,
              floatingLabelBehavior: FloatingLabelBehavior.always,
            ),
            contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
          ),
        );
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        children: [
          field(
            'timeout',
            '等待秒数',
            draft.times.putIfAbsent(
              source,
              () => TextEditingController(text: '${value.timeoutFor(source)}'),
            ),
          ),
          if (source != WebSearchEngine.native) ...[
            const SizedBox(width: 12),
            field(
              'count',
              '结果条数',
              draft.counts.putIfAbsent(
                source,
                () => TextEditingController(text: '${value.limitFor(source)}'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  String _adapterName(ProviderWebSearch provider) =>
      provider == ProviderWebSearch.grok ? 'Grok（xAI）' : provider.label;

  String _nativeSearchStatus(_WebSearchDraft draft, {required bool nested}) {
    final config = _snapshot!.configuration;
    if (config.baseUrl.trim().isEmpty) {
      final section = nested && _snapshot!.supportsServices
          ? '模型服务'
          : AiChatSettingsSection.configuration.label;
      return '请先在「$section」添加服务。';
    }
    if (config.model.trim().isEmpty) return '请先在对话中选择模型。';
    final selected = draft.value!.overrideFor(config);
    final automatic = const WebSearchSettings().nativeConfigFor(config);
    final provider =
        selected ??
        (automatic == null ? null : ProviderWebSearch.match(automatic));
    if (provider == null) {
      return '未识别当前模型，可在高级设置中手动选择适配。';
    }
    final label = _adapterName(provider);
    return selected == null
        ? '${config.model} · 已识别为 $label'
        : '${config.model} · $label';
  }

  Widget _nativeSearchAdapter(BuildContext context, _WebSearchDraft draft) {
    final config = _snapshot!.configuration;
    if (config.baseUrl.trim().isEmpty || config.model.trim().isEmpty) {
      return const SizedBox.shrink();
    }
    final compatible = {
      for (final provider in WebSearchSettings.adaptersFor(config.protocol))
        provider.name: provider,
    };
    if (compatible.isEmpty) return const SizedBox.shrink();
    final selected = compatible[draft.value!.overrideFor(config)?.name];
    final protocol =
        draft.value!.nativeConfigFor(config)?.protocol ?? config.protocol;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _searchDetail(context, '搜索适配 · ${protocol.label}'),
        const SizedBox(height: 6),
        _selectField<String>(
          key: const ValueKey('ai-web-search-adapter'),
          value: selected?.name ?? '',
          items: ['', ...compatible.keys],
          labelBuilder: (name) =>
              name.isEmpty ? '自动识别' : _adapterName(compatible[name]!),
          enabled: !_saving,
          onChanged: (name) => _editWebSearch(() {
            draft.value = draft.value!.withOverride(config, compatible[name]);
          }),
        ),
      ],
    );
  }
}
