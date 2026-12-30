import 'dart:async';
import 'dart:convert';

import 'package:huazhu/features/ai/ai_bridge.dart';
import 'package:huazhu/features/ai/provider_models.dart';
import 'package:huazhu/features/ai/provider_storage.dart';
import 'package:http/http.dart' as http;

const testKey = 'local-test-provider';

String providerSystemText(Map body, AiProviderProtocol protocol) =>
    switch (protocol) {
      AiProviderProtocol.chatCompletions =>
        body['messages'][0]['content'] as String,
      AiProviderProtocol.responses => body['instructions'] as String,
      AiProviderProtocol.anthropicMessages =>
        body['system'] is String
            ? body['system'] as String
            : (body['system'] as List).map((block) => block['text']).join('\n'),
    };

String providerLatestContext(Map body, AiProviderProtocol protocol) {
  if (protocol == AiProviderProtocol.chatCompletions) {
    return (body['messages'] as List)
                .skip(1)
                .where((message) => message['role'] == 'system')
                .lastOrNull?['content']
            as String? ??
        '';
  }
  if (protocol == AiProviderProtocol.responses) {
    final message = (body['input'] as List)
        .where((message) => message['role'] == 'developer')
        .lastOrNull;
    final content = message?['content'];
    return content is String
        ? content
        : (content as List? ?? []).map((block) => block['text']).join('\n');
  }
  return (body['messages'] as List)
              .expand((message) => message['content'] as List)
              .where((block) => block['type'] == 'text')
              .lastOrNull?['text']
          as String? ??
      '';
}

http.Response jsonResponse(Object body, {int statusCode = 200}) =>
    http.Response.bytes(
      utf8.encode(jsonEncode(body)),
      statusCode,
      headers: {'content-type': 'application/json'},
    );

AiProviderConfig configFor(
  AiProviderProtocol protocol, {
  bool streaming = false,
}) => AiProviderConfig(
  protocol: protocol,
  baseUrl: 'https://custom.invalid/v1',
  model: 'custom-model',
  apiKey: testKey,
  streaming: streaming,
);

class MemoryProviderStore implements AiProviderStore {
  MemoryProviderStore(this.config);
  AiProviderConfig config;
  @override
  Future<AiProviderConfig> load() async => config;
  @override
  Future<AiProviderConfig> save(
    AiProviderConfig value, {
    String? apiKey,
  }) async => config = value.withKey(apiKey ?? config.apiKey);
}

Map<String, Object?> replyFor(
  AiProviderProtocol protocol, {
  String text = '',
  String? tool,
  String id = 'call-1',
  Map<String, Object?> args = const {},
}) => switch (protocol) {
  AiProviderProtocol.chatCompletions => {
    'choices': [
      {
        'finish_reason': tool == null ? 'stop' : 'tool_calls',
        'message': {
          'content': text,
          if (tool != null)
            'tool_calls': [
              {
                'id': id,
                'type': 'function',
                'function': {'name': tool, 'arguments': jsonEncode(args)},
              },
            ],
        },
      },
    ],
  },
  AiProviderProtocol.responses => {
    'status': 'completed',
    'output': [
      if (tool != null)
        {
          'type': 'reasoning',
          'id': 'reason-1',
          'encrypted_content': 'encrypted-fixture',
          'summary': [],
        },
      if (text.isNotEmpty)
        {
          'type': 'message',
          'id': 'message-1',
          'role': 'assistant',
          'status': 'completed',
          'content': [
            {'type': 'output_text', 'text': text, 'annotations': []},
          ],
        },
      if (tool != null)
        {
          'type': 'function_call',
          'id': 'function-1',
          'call_id': id,
          'name': tool,
          'arguments': jsonEncode(args),
          'status': 'completed',
        },
    ],
  },
  AiProviderProtocol.anthropicMessages => {
    'type': 'message',
    'stop_reason': tool == null ? 'end_turn' : 'tool_use',
    'content': [
      if (text.isNotEmpty) {'type': 'text', 'text': text},
      if (tool != null)
        {'type': 'tool_use', 'id': id, 'name': tool, 'input': args},
    ],
  },
};

String sseEvent(Object data, {String? event}) =>
    '${event == null ? '' : 'event: $event\r\n'}data: ${data is String ? data : jsonEncode(data)}\r\n\r\n';

String streamFor(
  AiProviderProtocol protocol, {
  String text = '你好',
  String? tool,
  Map<String, Object?> args = const {},
}) {
  final encoded = jsonEncode(args);
  final split = encoded.length ~/ 2;
  switch (protocol) {
    case AiProviderProtocol.chatCompletions:
      return ': keepalive\r\n\r\n${sseEvent({
            'choices': [
              {
                'delta': {'content': text},
              },
            ],
          })}'
          '${tool == null ? '' : sseEvent({
                  'choices': [
                    {
                      'delta': {
                        'tool_calls': [
                          {
                            'index': 0,
                            'id': 'call-1',
                            'function': {'name': tool, 'arguments': encoded.substring(0, split)},
                          },
                        ],
                      },
                    },
                  ],
                })}'
          '${tool == null ? '' : sseEvent({
                  'choices': [
                    {
                      'delta': {
                        'tool_calls': [
                          {
                            'index': 0,
                            'function': {'arguments': encoded.substring(split)},
                          },
                        ],
                      },
                    },
                  ],
                })}'
          '${sseEvent({
            'choices': [
              {'delta': {}, 'finish_reason': tool == null ? 'stop' : 'tool_calls'},
            ],
          })}${sseEvent('[DONE]')}';
    case AiProviderProtocol.responses:
      return '${sseEvent({'type': 'response.output_text.delta', 'delta': text}, event: 'response.output_text.delta')}'
          '${tool == null ? '' : sseEvent({
                  'type': 'response.output_item.added',
                  'output_index': 0,
                  'item': {'type': 'function_call', 'id': 'function-1', 'call_id': 'call-1', 'name': tool, 'arguments': ''},
                })}'
          '${tool == null ? '' : sseEvent({'type': 'response.function_call_arguments.delta', 'item_id': 'function-1', 'delta': encoded.substring(0, split)})}'
          '${tool == null ? '' : sseEvent({'type': 'response.function_call_arguments.delta', 'item_id': 'function-1', 'delta': encoded.substring(split)})}'
          '${sseEvent({'type': 'response.completed', 'response': replyFor(protocol, text: text, tool: tool, args: args)})}';
    case AiProviderProtocol.anthropicMessages:
      return '${sseEvent({
            'type': 'message_start',
            'message': {'content': []},
          })}'
          '${sseEvent({
            'type': 'content_block_start',
            'index': 0,
            'content_block': {'type': 'text', 'text': ''},
          })}'
          '${sseEvent({
            'type': 'content_block_delta',
            'index': 0,
            'delta': {'type': 'text_delta', 'text': text},
          })}'
          '${tool == null ? '' : sseEvent({
                  'type': 'content_block_start',
                  'index': 1,
                  'content_block': {'type': 'tool_use', 'id': 'call-1', 'name': tool, 'input': {}},
                })}'
          '${tool == null ? '' : sseEvent({
                  'type': 'content_block_delta',
                  'index': 1,
                  'delta': {'type': 'input_json_delta', 'partial_json': encoded.substring(0, split)},
                })}'
          '${tool == null ? '' : sseEvent({
                  'type': 'content_block_delta',
                  'index': 1,
                  'delta': {'type': 'input_json_delta', 'partial_json': encoded.substring(split)},
                })}'
          '${sseEvent({
            'type': 'message_delta',
            'delta': {'stop_reason': tool == null ? 'end_turn' : 'tool_use'},
          })}${sseEvent({'type': 'message_stop'})}';
  }
}

class StreamClient extends http.BaseClient {
  StreamClient(this.bytes, {this.statusCode = 200});
  final Stream<List<int>> bytes;
  final int statusCode;
  http.BaseRequest? request;
  bool closed = false;
  bool aborted = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    this.request = request;
    if (request is http.Abortable) {
      unawaited(
        request.abortTrigger?.then((_) {
              aborted = true;
            }) ??
            Future.value(),
      );
    }
    return http.StreamedResponse(
      bytes,
      statusCode,
      headers: {'content-type': 'text/event-stream'},
    );
  }

  @override
  void close() {
    closed = true;
  }
}

class RecordingBridge extends AiBridge {
  RecordingBridge({DateTime Function()? clock})
    : super(readCurrentAccount: () => null, clock: clock);
  final calls = <String>[];
  Map<String, Object?>? result;
  @override
  Future<Map<String, Object?>> callTool(
    String name,
    Map<String, Object?> args, {
    bool Function()? isCancelled,
  }) async {
    calls.add(name);
    return result ?? super.callTool(name, args, isCancelled: isCancelled);
  }
}
