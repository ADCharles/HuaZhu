import 'dart:convert';

import 'provider_models.dart';
import 'provider_errors.dart';

Stream<String> aiSseData(Stream<List<int>> bytes) async* {
  final data = <String>[];
  await for (var line
      in bytes.transform(utf8.decoder).transform(const LineSplitter())) {
    line = line.replaceFirst(RegExp(r'^\uFEFF'), '');
    if (line.isEmpty) {
      if (data.isNotEmpty) {
        yield data.join('\n');
        data.clear();
      }
    } else if (line.startsWith('data:')) {
      var value = line.substring(5);
      if (value.startsWith(' ')) value = value.substring(1);
      data.add(value);
    }
  }
  if (data.isNotEmpty) yield data.join('\n');
}

String aiCompatibleReasoningText(Map message) {
  final content = message['reasoning_content'];
  if (content is String && content.isNotEmpty) return content;
  final reasoning = message['reasoning'];
  return reasoning is String ? reasoning : '';
}

class AiSseAccumulator {
  AiSseAccumulator(this.protocol);
  final AiProviderProtocol protocol;
  final _calls = <int, Map<String, Object?>>{};
  final _blocks = <int, Map<String, Object?>>{};
  final _blockText = <int, StringBuffer>{};
  final _blockInput = <int, StringBuffer>{};
  final _chatAnnotations = <Object?>[];
  final _chatSources = <Object?>[];
  final _chatResults = <Object?>[];
  final _serverCalls = <Object?>[];
  final _completedWebCalls = <Map>[];
  // The final delta supersedes live events and also carries page signatures.
  Iterable<Map> get completedWebCalls =>
      _serverCalls.isEmpty ? _completedWebCalls : const [];
  final _hostedIndices = <int>{};
  int _lastStep = 0;
  final _text = StringBuffer();
  final _reasoning = StringBuffer();
  final _reasoningSummary = StringBuffer();
  String? _textSnapshot;
  String? _reasoningSnapshot;
  String get text => _textSnapshot ??= _text.toString();
  String get reasoning => _reasoningSnapshot ??=
      (_reasoning.isEmpty ? _reasoningSummary : _reasoning).toString();
  bool get hasContent =>
      _text.isNotEmpty || _reasoning.isNotEmpty ||
      _reasoningSummary.isNotEmpty || toolProgress.isNotEmpty;
  List<AiProviderToolProgress> get toolProgress => [
    for (final call in _calls.values)
      if (call['id'] is String &&
          call['name'] is String &&
          (call['name'] as String).isNotEmpty)
        AiProviderToolProgress(
          id: call['id'] as String,
          name: call['name'] as String,
        ),
    for (final item in _responseItems.values)
      if (item['type'] == 'function_call' &&
          item['call_id'] is String &&
          item['name'] is String &&
          (item['name'] as String).isNotEmpty)
        AiProviderToolProgress(
          id: item['call_id'] as String,
          name: item['name'] as String,
        ),
  ];

  void _appendText(String fragment) {
    if (fragment.isEmpty) return;
    _text.write(fragment);
    _textSnapshot = null;
  }

  void _appendReasoning(String fragment) {
    if (fragment.isEmpty) return;
    _reasoning.write(fragment);
    _reasoningSnapshot = null;
  }

  String? _finish;
  bool done = false;
  bool webSearchCompleted = false;
  bool webSearchFailed = false;
  Map<String, Object?>? _response;
  Map<String, Object?> _usage = {};
  final _responseItems = <int, Map<String, Object?>>{};
  final _responseItemIds = <String, int>{};
  final _responseParts = <int, Map<int, _ResponseTextPart>>{};
  final _responseThoughts = <int, Map<String, StringBuffer>>{};

  int _eventIndex(Map<String, Object?> event) {
    final id = event['item_id'];
    if (event['output_index'] == null) return _responseItemIds[id] ?? -1;
    final index = _index(event['output_index']);
    if (id is String && id.isNotEmpty) {
      _responseItemIds[id] = index;
      (_responseItems[index] ??= {})['id'] ??= id;
    }
    return index;
  }

  void _thought(Map<String, Object?> event, String key, String delta) {
    final index = _eventIndex(event);
    if (index < 0 || delta.isEmpty) return;
    (_responseItems[index] ??= {})['type'] ??= 'reasoning';
    ((_responseThoughts[index] ??= {})[key] ??= StringBuffer()).write(delta);
  }

  _ResponseTextPart _part(Map<String, Object?> event) {
    final item = _eventIndex(event);
    if (item >= 0) {
      final message = _responseItems[item] ??= {};
      message['type'] ??= 'message';
      message['role'] ??= 'assistant';
    }
    final index = _index(event['content_index'] ?? 0);
    return (_responseParts[item] ??= {})[index] ??= _ResponseTextPart();
  }

  void add(String event) {
    if (done) return;
    if (event == '[DONE]') {
      if (protocol == AiProviderProtocol.chatCompletions) done = true;
      return;
    }
    final value = jsonDecode(event);
    if (value is! Map<String, Object?>) throw const FormatException();
    if (value['error'] != null || value['type'] == 'error') {
      throw aiProviderFailure(event);
    }
    if (protocol != AiProviderProtocol.anthropicMessages &&
        value['usage'] is Map) {
      _usage = _mergeUsage(_usage, value['usage'] as Map);
    }
    switch (protocol) {
      case AiProviderProtocol.chatCompletions:
        if (value['citations'] case final List urls) {
          _chatSources.addAll(urls);
        }
        if (value['web_search'] case final List sources) {
          _chatSources.addAll(sources);
          if (value['choices'] == null) return;
        }
        final choices = value['choices'];
        if (choices is! List) throw const FormatException();
        if (choices.isEmpty) return;
        final choice = choices.first as Map;
        if (choice['finish_reason'] != null) {
          _finish = choice['finish_reason'] as String;
        }
        final delta = choice['delta'] as Map? ?? const {};
        _appendText(
          delta['content'] as String? ?? delta['refusal'] as String? ?? '',
        );
        _appendReasoning(aiCompatibleReasoningText(delta));
        switch (choice['server_tool_event']) {
          case {'type': 'step_reasoning_done'}:
            _lastStep = _reasoning.length;
          case {'type': 'call_completed', 'call': final Map call}
              when call['type'] == 'deepseek_web_search' || call['type'] == 'deepseek_read_url':
            _completedWebCalls.add(call);
            if (call['status'] == 'completed' && call['error'] == null) {
              webSearchCompleted = true;
            } else if (call['status'] == 'failed' || call['error'] != null) {
              webSearchFailed = true;
            }
        }
        if (delta['search_results'] case final List results) {
          _chatResults.addAll(results);
        }
        if (delta['annotations'] case final List annotations) {
          _chatAnnotations.addAll(annotations);
        }
        if (delta['server_tool_calls'] case final List calls) {
          _serverCalls.addAll(calls);
        }
        for (final call in delta['tool_calls'] as List? ?? const []) {
          if (call['type'] != null && call['type'] != 'function') {
            if (call['index'] case final int index) _hostedIndices.add(index);
            continue;
          }
          final index = _index(call['index']);
          if (_hostedIndices.contains(index)) continue;
          final accumulated = _calls.putIfAbsent(
            index,
            () => {'id': '', 'name': '', 'arguments': ''},
          );
          if (call['id'] != null) accumulated['id'] = call['id'];
          final function = call['function'] as Map? ?? const {};
          accumulated['name'] =
              '${accumulated['name']}${function['name'] ?? ''}';
          accumulated['arguments'] =
              '${accumulated['arguments']}${function['arguments'] ?? ''}';
        }
      case AiProviderProtocol.responses:
        switch (value['type']) {
          case 'response.web_search_call.completed':
            webSearchCompleted = true;
          case 'response.web_search_call.failed':
            webSearchFailed = true;
          case 'response.output_text.delta':
            final delta = value['delta'] as String? ?? '';
            _appendText(delta);
            _part(value).text.write(delta);
          case 'response.output_text.done':
            if (value['text'] case final String text) {
              _part(value).completed = text;
            }
          case 'response.output_text.annotation.added':
            if (value['annotation'] case final Map annotation) {
              _part(value).annotations.add(annotation);
            }
          case 'response.content_part.done':
            if (value['part'] case {'type': 'output_text', 'text': final String text}) {
              final part = _part(value)..completed = text;
              final annotations = (value['part'] as Map)['annotations'];
              if (annotations is List && annotations.isNotEmpty) {
                part.annotations
                  ..clear()
                  ..addAll(annotations.whereType<Map>());
              }
            }
          case 'response.refusal.delta':
            _appendText(value['delta'] as String? ?? '');
          case 'response.reasoning_summary_text.delta':
            if (value['delta'] case final String text) {
              _thought(value, 'summary', text);
              if (_reasoning.isEmpty) {
                _reasoningSummary.write(text);
                _reasoningSnapshot = null;
              }
            }
          case 'response.reasoning_text.delta':
            final text = value['delta'] as String? ?? '';
            _thought(value, 'content', text);
            _appendReasoning(text);
          case 'response.output_item.added':
            final index = _index(value['output_index']);
            final item = value['item'];
            if (item is! Map) throw const FormatException();
            final normalized = Map<String, Object?>.from(item);
            if (normalized['id'] case final String id when id.isNotEmpty) {
              _responseItemIds[id] = index;
            }
            _responseItems[index] = _mergeOutputItem(
              _responseItems[index],
              normalized,
            );
          case 'response.function_call_arguments.delta':
            final index = _responseIndex(value);
            final item = _responseItems.putIfAbsent(index, () => {});
            item['arguments'] =
                '${item['arguments'] ?? ''}${value['delta'] ?? ''}';
          case 'response.function_call_arguments.done':
            final index = _responseIndex(value);
            final item = _responseItems.putIfAbsent(index, () => {});
            final arguments = value['arguments'];
            if (arguments is String || arguments is Map) {
              item['arguments'] = arguments;
            }
          case 'response.output_item.done':
            final index = _responseIndex(value);
            final item = value['item'];
            if (item is! Map) throw const FormatException();
            final normalized = Map<String, Object?>.from(item);
            if (normalized['id'] case final String id when id.isNotEmpty) {
              _responseItemIds[id] = index;
            }
            _responseItems[index] = _mergeOutputItem(
              _responseItems[index],
              normalized,
            );
            if (normalized['type'] == 'web_search_call') {
              if (normalized['status'] == 'failed' ||
                  normalized['error'] != null) {
                webSearchFailed = true;
              } else if (normalized['status'] == 'completed') {
                webSearchCompleted = true;
              }
            }
          case 'response.completed':
          case 'response.failed':
          case 'response.incomplete':
            final response = value['response'];
            if (response is Map<String, Object?>) {
              _response = value['type'] == 'response.completed'
                  ? _completedResponse(response)
                  : response;
            }
            // A provider can mark a response incomplete after emitting a
            // usable message or a complete function call. Let the normal
            // reply parser decide whether anything executable remains.
            done = true;
        }
      case AiProviderProtocol.anthropicMessages:
        switch (value['type']) {
          case 'message_start':
            _usage = Map<String, Object?>.from(
              (value['message'] as Map?)?['usage'] as Map? ?? const {},
            );
          case 'content_block_start':
            final block = value['content_block'] as Map;
            final index = _index(value['index'] ?? _blocks.length);
            _blocks[index] = Map<String, Object?>.from(block);
            switch (block['type']) {
              case 'text':
                final fragment = block['text'] as String? ?? '';
                _appendText(fragment);
                _blockText[index] = StringBuffer(fragment);
              case 'thinking':
                _appendReasoning(block['thinking'] as String? ?? '');
              case 'tool_use':
                _calls[index] = _blocks[index]!;
            }
          case 'content_block_delta':
            final delta = value['delta'] as Map;
            final index = _index(value['index'] ?? 0);
            final block = _blocks[index];
            switch (delta['type']) {
              case 'text_delta':
                final fragment = delta['text'] as String? ?? '';
                _appendText(fragment);
                _blocks.putIfAbsent(index, () => {'type': 'text'});
                (_blockText[index] ??= StringBuffer()).write(fragment);
              case 'citations_delta':
                if (block?['type'] == 'text' && delta['citation'] is Map) {
                  final citations = block!['citations'] ??= <Object?>[];
                  if (citations is List) citations.add(delta['citation']);
                }
              case 'thinking_delta':
              case 'signature_delta':
                if (block == null) throw const FormatException();
                final key = delta['type'] == 'thinking_delta'
                    ? 'thinking'
                    : 'signature';
                final fragment = delta[key] as String? ?? '';
                block[key] = '${block[key] ?? ''}$fragment';
                if (key == 'thinking') _appendReasoning(fragment);
              case 'input_json_delta':
                if (block?['type'] != 'tool_use' &&
                    block?['type'] != 'server_tool_use') {
                  throw const FormatException();
                }
                (_blockInput[index] ??= StringBuffer())
                    .write(delta['partial_json'] ?? '');
            }
          case 'message_delta':
            if (value['usage'] is Map) {
              _usage = {
                ..._usage,
                ...Map<String, Object?>.from(value['usage'] as Map),
              };
            }
            _finish = (value['delta'] as Map?)?['stop_reason'] as String?;
          case 'message_stop':
            done = true;
        }
    }
  }

  Map<String, Object?> _completedResponse(Map<String, Object?> response) {
    final output = response['output'];
    final streamed = {..._responseItems};
    for (final entry in _responseThoughts.entries) {
      final item = streamed[entry.key];
      if (item?['type'] != 'reasoning') continue;
      for (final thought in entry.value.entries) {
        final key = thought.key;
        if (_hasItems(item![key])) continue;
        item[key] = [
          {
            'type': key == 'summary' ? 'summary_text' : 'reasoning_text',
            'text': thought.value.toString(),
          },
        ];
      }
    }
    for (final entry in _responseParts.entries) {
      if (entry.key < 0) continue;
      final item = streamed[entry.key]!;
      if (item['type'] == 'message') {
        streamed[entry.key] = _withTextParts(item, entry.value);
      }
    }
    final indices = streamed.keys.toList()..sort();
    final items = <Map<String, Object?>>[];
    if (output is List && output.isNotEmpty) {
      // output_index addresses the event stream, not the final array. A gateway
      // can prepend reasoning or omit intermediate search items in that array.
      final byCall = <String, int>{
        for (final index in indices)
          if (streamed[index]?['call_id'] case final String id when id.isNotEmpty)
            id: index,
      };
      final matched = <int, int>{};
      for (var index = 0; index < output.length; index++) {
        final item = output[index];
        if (item is! Map<String, Object?>) throw const FormatException();
        var original = _responseItemIds[item['id']] ??
            byCall[item['call_id']] ?? index;
        if (item['type'] == 'message' && streamed[original]?['type'] != 'message') {
          // Some relays send only indexed text deltas, with the ID supplied
          // in the terminal event after an additional reasoning item.
          original = indices.where((i) {
            final candidate = streamed[i]!;
            return !matched.containsKey(i) && candidate['type'] == 'message' &&
                candidate['id'] == null &&
                _sameText(candidate['content'], item['content']);
          }).firstOrNull ?? original;
        }
        final previous = streamed[original];
        if (previous != null &&
            !matched.containsKey(original) &&
            _sameItem(previous, item)) {
          matched[original] = index;
          items.add(_mergeOutputItem(previous, item));
        } else {
          items.add(item);
        }
      }
      // Restore omitted text, opaque reasoning and successful searches at
      // their next known anchor. Never resurrect an omitted client function.
      var pending = <Map<String, Object?>>[];
      final before = <int, List<Map<String, Object?>>>{};
      for (final index in indices) {
        final anchor = matched[index];
        if (anchor != null) {
          if (pending.isNotEmpty) before[anchor] = pending;
          pending = [];
          continue;
        }
        final item = streamed[index]!;
        final keep = switch (item['type']) {
          'web_search_call' => item['status'] == 'completed',
          'reasoning' => item['encrypted_content'] != null ||
              _hasItems(item['summary']) || _hasItems(item['content']),
          'message' => _hasItems(item['content']),
          _ => false,
        };
        if (keep) pending.add(item);
      }
      if (matched.isEmpty && pending.isNotEmpty) {
        before[0] = pending;
      } else if (pending.isNotEmpty) {
        before[items.length] = pending;
      }
      for (final i in before.keys.toList()..sort((a, b) => b.compareTo(a))) {
        items.insertAll(i, before[i]!);
      }
    } else {
      for (final index in indices) {
        items.add(streamed[index]!);
      }
    }
    final unindexed = _responseParts[-1];
    if (unindexed != null) {
      if (items.isEmpty) items.add({'type': 'message', 'role': 'assistant'});
      final index = items.indexWhere((item) => item['type'] == 'message');
      if (index >= 0) items[index] = _withTextParts(items[index], unindexed);
    }
    return {...response, if (items.isNotEmpty) 'output': items};
  }

  bool _hasItems(Object? value) => value is List && value.isNotEmpty;

  bool _sameText(Object? left, Object? right) {
    if (left is! List || right is! List || left.isEmpty) return false;
    String text(List blocks) =>
        blocks.whereType<Map>().map((block) => block['text'] ?? '').join();
    final first = text(left);
    return first.isNotEmpty && first == text(right);
  }

  bool _sameItem(Map previous, Map current) {
    for (final key in const ['id', 'call_id', 'type']) {
      final a = previous[key], b = current[key];
      if (a != null && a != '' && b != null && b != '' && a != b) return false;
    }
    return true;
  }

  Map<String, Object?> _withTextParts(
    Map<String, Object?> item,
    Map<int, _ResponseTextPart> parts,
  ) {
    final content = List<Object?>.of(item['content'] as List? ?? const []);
    for (final partIndex in parts.keys.toList()..sort()) {
      final part = parts[partIndex]!;
      if (partIndex > content.length) continue;
      if (partIndex == content.length) {
        if (part.completed == null &&
            part.text.isEmpty &&
            part.annotations.isEmpty) {
          continue;
        }
        content.add({'type': 'output_text'});
      }
      final block = content[partIndex];
      if (block is! Map || block['type'] != 'output_text') continue;
      final annotations = block['annotations'];
      content[partIndex] = {
        ...Map<String, Object?>.from(block),
        if (block['text'] == null || block['text'] == '')
          'text': part.completed ?? part.text.toString(),
        if (part.annotations.isNotEmpty &&
            (annotations is! List || annotations.isEmpty))
          'annotations': part.annotations,
      };
    }
    return {...item, 'content': content};
  }

  Map<String, Object?> _mergeUsage(Map previous, Map next) => {
    for (final entry in previous.entries) entry.key.toString(): entry.value,
    for (final entry in next.entries)
      if (entry.value != null)
        entry.key.toString(): entry.value is Map && previous[entry.key] is Map
            ? _mergeUsage(previous[entry.key] as Map, entry.value as Map)
            : entry.value,
  };

  Map<String, Object?> _mergeOutputItem(
    Map<String, Object?>? previous,
    Map<String, Object?> current,
  ) {
    if (previous != null && !_sameItem(previous, current)) return current;
    final merged = <String, Object?>{...?previous, ...current};
    for (final key in const [
      'id',
      'call_id',
      'name',
      'type',
      'encrypted_content',
    ]) {
      if ((merged[key] == null || merged[key] == '') &&
          previous?[key] != null) {
        merged[key] = previous![key];
      }
    }
    final previousContent = previous?['content'];
    final content = current['content'];
    if (merged['type'] == 'reasoning') {
      for (final key in const ['content', 'summary']) {
        if (!_hasItems(current[key]) && _hasItems(previous?[key])) {
          merged[key] = previous![key];
        }
      }
    }
    if (merged['type'] == 'message' && previousContent is List) {
      if (content == null || content is List && content.isEmpty) {
        merged['content'] = previousContent;
      } else if (content is List) {
        for (var i = 0; i < content.length && i < previousContent.length; i++) {
          final before = previousContent[i];
          final after = content[i];
          if (before is! Map ||
              after is! Map ||
              before['type'] != 'output_text' ||
              after['type'] != 'output_text') {
            continue;
          }
          if ((after['text'] == null || after['text'] == '') &&
              before['text'] is String) {
            after['text'] = before['text'];
          }
          if (_hasItems(before['annotations']) &&
              !_hasItems(after['annotations'])) {
            after['annotations'] = before['annotations'];
          }
        }
      }
    }
    final previousArguments = previous?['arguments'];
    final currentArguments = current['arguments'];
    if ((currentArguments == null || currentArguments == '') &&
        previousArguments != null) {
      merged['arguments'] = previousArguments;
    }
    return merged;
  }

  int _responseIndex(Map<String, Object?> value) {
    final outputIndex = value['output_index'];
    if (outputIndex is int) return _index(outputIndex);
    final itemId = value['item_id'];
    final index = itemId is String ? _responseItemIds[itemId] : null;
    if (index != null) return index;
    throw const FormatException();
  }

  int _index(Object? value) {
    final limit = protocol == AiProviderProtocol.chatCompletions ? 63 : 4095;
    if (value is! int || value < 0 || value > limit || _calls.length > 16) {
      throw const FormatException();
    }
    return value;
  }

  Map<String, Object?> finish() {
    if (!done &&
        !(protocol == AiProviderProtocol.chatCompletions && _finish != null)) {
      throw const AiProviderException('incomplete', '连接已中断，请根据已收内容继续');
    }
    switch (protocol) {
      case AiProviderProtocol.chatCompletions:
        return {
          'usage': _usage,
          if (_chatSources.isNotEmpty) 'web_search': _chatSources,
          'choices': [
            {
              'finish_reason': _finish,
              'message': {
                'content': text,
                if (reasoning.isNotEmpty)
                  'reasoning_content': reasoning.substring(_lastStep),
                if (_chatResults.isNotEmpty) 'search_results': _chatResults,
                if (_chatAnnotations.isNotEmpty) 'annotations': _chatAnnotations,
                if (_serverCalls.isNotEmpty) 'server_tool_calls': _serverCalls,
                'tool_calls': [
                  for (final call in _calls.values)
                    {
                      'id': call['id'],
                      'type': 'function',
                      'function': {
                        'name': call['name'],
                        'arguments': call['arguments'],
                      },
                    },
                ],
              },
            },
          ],
        };
      case AiProviderProtocol.responses:
        if (_response == null) throw const FormatException();
        return _response!;
      case AiProviderProtocol.anthropicMessages:
        return {
          'usage': _usage,
          'type': 'message',
          'stop_reason': _finish,
          'content': [
            for (final index in _blocks.keys.toList()..sort())
              {
                ..._blocks[index]!,
                if (_blockText[index] case final buffer?)
                  'text': buffer.toString(),
                if (_blockInput[index] case final buffer? when buffer.isNotEmpty)
                  'input': jsonDecode(buffer.toString()),
                if (_blocks[index]!['type'] == 'tool_use' &&
                    _blocks[index]!['input'] == null && !_blockInput.containsKey(index))
                  'input': <String, Object?>{},
              },
          ],
        };
    }
  }
}

class _ResponseTextPart {
  final text = StringBuffer();
  String? completed;
  final annotations = <Map>[];
}
