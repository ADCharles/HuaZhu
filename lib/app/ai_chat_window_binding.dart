import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../features/ai/chat_controller.dart';
import '../features/ai/provider_models.dart';
import '../features/ai/ai_chat_settings_port.dart';
import '../features/ai/chat_settings_local_adapter.dart';
import '../features/ai/chat_clipboard.dart';
import '../platform/ai_chat_window_host.dart';
import 'remote_features.dart';

class AiChatWindowBinding {
  AiChatWindowBinding({
    required this.controller,
    required this.draft,
    this.onOpenSettings,
    required this.isDark,
    required this.fontFamily,
    this.colorStyle,
    this.onOpenSettingsSection,
  }) {controller.bindDraft(draft);}

  final AiChatController controller;
  final TextEditingController draft;
  final FutureOr<void> Function(AiChatCommandTarget target)? onOpenSettings;
  final FutureOr<void> Function(AiChatWindowSettingsSection section)?
  onOpenSettingsSection;
  final bool Function() isDark;
  final String Function() fontFamily;
  final String Function()? colorStyle;
  final _serializedEntries = Expando<Map<String, Object?>>();
  late final _settings = AiChatLocalSettingsAdapter(controller);

  void cancelWindowOperations() => _settings.cancelPending();

  Listenable get changes => Listenable.merge([controller, draft]);

  Map<String, Object?> readState() {
    final configuration = controller.configuration;
    final request = controller.privacyRequest;
    final sessionId = controller.activeSessionId;
    return {
      'conversationId': sessionId,
      'title': controller.activeConversationTitle,
      'entries': [
        for (final entry in controller.entries)
          _serializedEntries[entry] ??= entry.toJson(),
      ],
      'sessions': [
        for (final session in controller.sessions)
          {
            'id': session.id,
            'title': session.title,
            'mode': session.mode.name,
            'updatedAt': session.updatedAt.toUtc().toIso8601String(),
          },
      ],
      'workspaceSessions': [
        for (final session in controller.sessions.where(
          (s) => s.mode == AiChatMode.agent,
        ))
          {
            'id': session.id,
            'title': session.title,
            'workspace': controller.sessionWorkspace(session),
          },
      ],
      'runningConversations': controller.runningConversations.toList(),
      'busy': controller.busy,
      'loading': controller.loading,
      'saving': controller.saving,
      'model': configuration.model,
      'models': controller.configuredModels,
      'serviceId': configuration.serviceId,
      'services': [
        for (final s in controller.services) {'id': s.id, 'name': s.name},
      ],
      'reasoningEffort': configuration.reasoningEffort.name,
      'supportedReasoningEfforts': [
        for (final effort in configuration.supportedReasoningEfforts)
          effort.name,
      ],
      'permissionMode': controller.permissionMode.name,
      'chatMode': controller.mode.name,
      'supportsAgentMode': controller.supportsAgentMode,
      'workspace': controller.workspace,
      'workspaces': controller.workspaces,
      'globalFiles': controller.globalFiles,
      'contextTokens': controller.estimatedContextTokens,
      'usageSummary': controller.usageSummary.toJson(),
      'contextLimit': configuration.contextTokenLimit,
      'memoryError': controller.memoryError,
      'configurationError': controller.configurationError,
      'stagedAttachments': [
        for (final attachment in controller.stagedAttachments)
          attachment.toJson(),
      ],
      'importingAttachments': controller.importingAttachments,
      'attachmentError': controller.attachmentError,
      'privacyRequest': request == null
          ? null
          : {'id': request.id, 'group': request.group, 'label': request.label},
      'actionRequest': controller.actionRequest?.toJson(),
      'draft': draft.text,
      'dark': isDark(),
      'font': fontFamily(),
      'colorStyle': colorStyle?.call() ?? 'blue',
    };
  }

  Future<Object?> invoke(AiChatWindowIntent intent) async {
    if (!RemoteFeatures.chat) throw PlatformException(code: 'chat_unavailable');
    if (intent.conversationId != controller.activeSessionId) {
      throw PlatformException(code: 'conversation_stale');
    }
    final args = intent.arguments;
    final allowed = switch (intent.operation) {
      AiChatWindowOperation.send ||
      AiChatWindowOperation.enqueue ||
      AiChatWindowOperation.steer ||
      AiChatWindowOperation.draft => const {'text'},
      AiChatWindowOperation.selectConversation ||
      AiChatWindowOperation.deleteConversation => const {'id'},
      AiChatWindowOperation.renameConversation => const {'id', 'title'},
      AiChatWindowOperation.confirmPrivacy => const {'id', 'allow'},
      AiChatWindowOperation.confirmAction => const {'id', 'allow','model','full'},
      AiChatWindowOperation.openSettings => const {'section'},
      AiChatWindowOperation.changeModel => const {'model', 'serviceId'},
      AiChatWindowOperation.changeReasoning => const {'reasoningEffort'},
      AiChatWindowOperation.setPermissionMode => const {'mode'},
      AiChatWindowOperation.setChatMode => const {'mode'},
      AiChatWindowOperation.setWorkspace => const {'path', 'global'},
      AiChatWindowOperation.moveConversation => const {'id', 'path'},
      AiChatWindowOperation.editUserMessage => const {'entryId', 'text'},
      AiChatWindowOperation.regenerate => const {'entryId'},
      AiChatWindowOperation.selectMessageVersion => const {
        'entryId',
        'versionIndex',
      },
      AiChatWindowOperation.settings => const {'command', 'arguments'},
      AiChatWindowOperation.pickAttachments => const {'imagesOnly'},
      AiChatWindowOperation.removeAttachment => const {'id'},
      AiChatWindowOperation.readAttachment => const {'id'},
      AiChatWindowOperation.downloadDocument => const {'kind', 'id'},
      AiChatWindowOperation.insertImage => const {'bytes'},
      _ => const <String>{},
    };
    if (args.keys.any((key) => !allowed.contains(key))) _invalid();
    switch (intent.operation) {
      case AiChatWindowOperation.downloadDocument:
        if (args['kind'] is! String || args['id'] is! String) _invalid();
        return controller.bridge.downloadDocument?.call(
          args['kind'] as String,
          args['id'] as String,
        );
      case AiChatWindowOperation.pasteImage:
        if (controller.loading || controller.importingAttachments) return false;
        return pasteAiClipboardImage(
          stage: controller.stageAttachments,
          isCurrent: controller.captureAttachmentTarget(),
        );
      case AiChatWindowOperation.insertImage:
        final bytes = args['bytes'];
        if (bytes is! Uint8List || bytes.length > 16 * 1024 * 1024) _invalid();
        if (controller.loading || controller.importingAttachments) return false;
        return insertAiClipboardImage(
          bytes,
          stage: controller.stageAttachments,
        );
      case AiChatWindowOperation.readAttachment:
        final id = _id(args);
        final visibleIds = {
          ...controller.stagedAttachments.map((a) => a.id),
          for (final entry in controller.entries)
            ...controller.attachmentsForEntry(entry).map((a) => a.id),
        };
        if (!visibleIds.contains(id)) _invalid();
        final session = controller.activeSessionId;
        final bytes = await controller.readAttachmentBytes(id);
        if (controller.activeSessionId != session) {
          throw PlatformException(code: 'conversation_stale');
        }
        return bytes;
      case AiChatWindowOperation.pickAttachments:
        if (args['imagesOnly'] is! bool) _invalid();
        await controller.pickAttachments(
          imagesOnly: args['imagesOnly'] as bool,
        );
        return true;
      case AiChatWindowOperation.removeAttachment:
        controller.removeStagedAttachment(_id(args));
        return true;
      case AiChatWindowOperation.settings:
        return _settings.handle(AiChatSettingsRequest.fromMap(args));
      case AiChatWindowOperation.enqueue:
      case AiChatWindowOperation.steer:
        final text = _text(args);
        final accepted = intent.operation == AiChatWindowOperation.enqueue
            ? await controller.queue(text)
            : await controller.steer(text);
        if (accepted && draft.text == text) draft.clear();
        return accepted;
      case AiChatWindowOperation.send:
        final text = _text(args);
        final command = await controller.executeCommand(
          text,
          onOpenSettings: onOpenSettings,
        );
        if (command != null) {
          if (command.clearInput && draft.text == text) draft.clear();
          if (command.openSettings case final target?) {
            return {
              'settingsSection': target == AiChatCommandTarget.agent
                  ? 'instructions'
                  : target == AiChatCommandTarget.permissions
                  ? 'permissions'
                  : 'model',
            };
          }
          return true;
        }
        final privacyPending = controller.privacyRequest != null;
        final result = controller.send(text);
        if (controller.busy && !privacyPending && draft.text == text)
          draft.clear();
        final accepted = await result;
        if (accepted && privacyPending && draft.text == text) draft.clear();
        return accepted;
      case AiChatWindowOperation.stop:
        controller.cancel();
      case AiChatWindowOperation.draft:
        final text = _text(args);
        draft.value = TextEditingValue(
          text: text,
          selection: TextSelection.collapsed(offset: text.length),
        );
      case AiChatWindowOperation.newConversation:
        await controller.newConversation();
      case AiChatWindowOperation.selectConversation:
        await controller.switchConversation(_id(args));
      case AiChatWindowOperation.renameConversation:
        final title = args['title'];
        if (title is! String || title.trim().isEmpty || title.length > 80) {
          _invalid();
        }
        await controller.renameConversation(_id(args), title);
      case AiChatWindowOperation.deleteConversation:
        await controller.deleteConversation(_id(args));
      case AiChatWindowOperation.moveConversation:
        final path = args['path'];
        if (path is! String || path.isEmpty || path.length > 1024) _invalid();
        await controller.moveConversation(_id(args), path);
      case AiChatWindowOperation.compact:
        await controller.compressConversation();
      case AiChatWindowOperation.confirmPrivacy:
        if (args['id'] is! int || args['allow'] is! bool) _invalid();
        if (controller.privacyRequest?.id != args['id']) {
          throw PlatformException(code: 'privacy_request_stale');
        }
        controller.confirmPrivacy(
          args['allow'] as bool,
          requestId: args['id'] as int,
        );
      case AiChatWindowOperation.confirmAction:
        if (args['id'] is! int ||
            args['allow'] is! bool ||
            controller.actionRequest?.id != args['id']) {
          throw PlatformException(code: 'approval_stale');
        }
        if ((args['model']!=null && !controller.actionRequest!.models.contains(args['model'])) ||
            (args['full']!=null && args['full'] is! bool)) {
          throw PlatformException(code:'approval_stale');
        }
        controller.confirmAction(
          args['allow'] as bool,
          model:args['model'] as String?,
          full:args['full']==true,
          requestId: args['id'] as int,
        );
      case AiChatWindowOperation.openSettings:
        final section = args.isEmpty
            ? AiChatWindowSettingsSection.model
            : AiChatWindowSettingsSection.values
                  .where((section) => section.name == args['section'])
                  .firstOrNull;
        if (section == null) _invalid();
        if (onOpenSettingsSection case final callback?) {
          await callback(section);
        } else {
          await onOpenSettings?.call(
            section == AiChatWindowSettingsSection.permissions
                ? AiChatCommandTarget.permissions
                : AiChatCommandTarget.model,
          );
        }
        return {'settingsSection': section.name};
      case AiChatWindowOperation.openAgent:
        await onOpenSettings?.call(AiChatCommandTarget.agent);
        return {'settingsSection': 'instructions'};
      case AiChatWindowOperation.changeModel:
        final model = args['model'];
        final serviceId = args['serviceId'];
        if (serviceId != null &&
            (serviceId is! String ||
                !controller.services.any((s) => s.id == serviceId)))
          _invalid();
        final target = serviceId == null
            ? null
            : controller.services.where((s) => s.id == serviceId).first;
        final choices = target == null
            ? controller.configuredModels
            : {
                ...await controller.loadConfiguredModels(target.configuration),
                if (target.configuration.model.isNotEmpty)
                  target.configuration.model,
              };
        if (model is! String ||
            model.isEmpty ||
            model.length > 512 ||
            !choices.contains(model))
          _invalid();
        if (serviceId is String) {
          await controller.selectServiceModel(serviceId, model);
        } else {
          await controller.changeModel(model);
        }
      case AiChatWindowOperation.changeReasoning:
        final effort = AiReasoningEffort.values
            .where((effort) => effort.name == args['reasoningEffort'])
            .firstOrNull;
        if (effort == null ||
            !controller.configuration.supportedReasoningEfforts.contains(
              effort,
            ))
          _invalid();
        await controller.saveConfiguration(
          controller.configuration.copyWith(reasoningEffort: effort),
        );
      case AiChatWindowOperation.setPermissionMode:
        final mode = ChatPermissionMode.values
            .where((mode) => mode.name == args['mode'])
            .firstOrNull;
        if (mode == null) _invalid();
        await controller.setPermissionMode(mode);
        return true;
      case AiChatWindowOperation.editUserMessage:
        return controller.submitMessageEdit(_entryId(args), _text(args));
      case AiChatWindowOperation.setChatMode:
        final mode = AiChatMode.values
            .where((value) => value.name == args['mode'])
            .firstOrNull;
        if (mode == null) _invalid();
        await controller.setMode(mode);
        return true;
      case AiChatWindowOperation.setWorkspace:
        if (args['path'] is! String || args['global'] is! bool) _invalid();
        await controller.setWorkspace(
          args['path'] as String,
          global: args['global'] as bool,
        );
        return true;
      case AiChatWindowOperation.regenerate:
        return controller.submitRegeneration(_entryId(args));
      case AiChatWindowOperation.selectMessageVersion:
        final index = args['versionIndex'];
        if (index is! int || index < 0 || index > 10000) _invalid();
        final id = _entryId(args);
        if (!controller.canEditMessage(id) &&
            !controller.canRegenerateMessage(id))
          return false;
        final entry = controller.entries
            .where((e) => e.entryId == id)
            .firstOrNull;
        if (entry == null || index >= entry.variantCount) return false;
        await controller.selectMessageVersion(id, index);
        return true;
      case AiChatWindowOperation.dock:
        _invalid();
    }
    return null;
  }

  static String _text(Map<String, Object?> args) {
    final text = args['text'];
    if (text is! String || text.length > 131072) _invalid();
    return text;
  }

  static String _id(Map<String, Object?> args) {
    final id = args['id'];
    if (id is! String || id.isEmpty || id.length > 128) _invalid();
    return id;
  }

  static String _entryId(Map<String, Object?> args) {
    final id = args['entryId'];
    if (id is! String || id.isEmpty || id.length > 512) _invalid();
    return id;
  }

  static Never _invalid() =>
      throw PlatformException(code: 'invalid_window_intent');
}
