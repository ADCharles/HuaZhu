import '../widgets/mobile_chrome_button.dart';
import '../widgets/ecjtu_text_field.dart';
import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart' show CupertinoButton, CupertinoSwitch;
import '../widgets/ecjtu_mobile_shell.dart' show EcjtuMobileNavigationBar;
import '../widgets/ecjtu_navigation.dart' show EcjtuSlidingSegments;
import '../widgets/ecjtu_switch.dart';
import '../widgets/ecjtu_ios_icon_button.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';

import '../features/ai/ai_integration_page.dart';
import '../features/ai/ai_models.dart';
import '../features/ai/ai_network_quota.dart';
import '../features/ai/chat_page.dart';
import '../features/ai/chat_settings_dialog.dart';
import '../features/authentication/authentication_page.dart';
import '../features/settings/account_manager_page.dart';
import '../features/settings/ai_quota_settings_dialog.dart';
import '../features/settings/developer_mode_page.dart';
import '../features/settings/settings_page.dart';
import '../features/web/authenticated_web_page.dart';
import '../widgets/ecjtu_select_box.dart';
import '../widgets/ai_controls_scope.dart';
import '../widgets/ecjtu_image_cache.dart';
import '../features/ai/attachment_models.dart';
import '../features/ai/attachment_reader.dart';
import '../features/ai/provider_models.dart';

/// Excludes a component and all its descendants from local AI discovery.
class AiProtectedControls extends InheritedWidget {
  const AiProtectedControls({super.key, required super.child});

  @override
  bool updateShouldNotify(AiProtectedControls oldWidget) => false;
}

/// Discovers public Flutter callbacks below the application workspace root.
class AiLocalControls {
  AiLocalControls({required this.rootContext, this.scope, this.beforeInvoke});

  final BuildContext? Function() rootContext;
  final AiNetworkScope? scope;
  final FutureOr<void> Function()? beforeInvoke;

  static const maxTextLength = 4096;
  static const actionId = 'ui.invoke';

  AiSemanticAction action({
    String id = actionId,
    String title = '操作页面控件',
    String description = '读取 controls 后按返回的 controlId、revision 操作当前控件',
    AiActionKind kind = AiActionKind.button,
    bool Function()? isAvailable,
    FutureOr<void> Function(Map<String, Object?>)? invoke,
  }) => AiSemanticAction(
    id: id,
    title: title,
    description: description,
    kind: kind,
    isAvailable: isAvailable ?? () => rootContext()?.mounted ?? false,
    arguments: [
      AiActionArgument(
        name: 'controlId',
        title: '控件',
        required: true,
        maxLength: 128,
      ),
      AiActionArgument(
        name: 'revision',
        title: '页面版本',
        type: AiArgumentType.integer,
        required: true,
        minimum: 0,
      ),
      AiActionArgument(name: 'value', title: '内容', maxLength: maxTextLength),
    ],
    invoke: invoke ?? this.invoke,
  );
  static const invocationSchema = <String, Object?>{
    'type': 'object',
    'properties': {
      'controlId': {'type': 'string'},
      'revision': {'type': 'integer', 'minimum': 0},
      'value': {'type': 'string', 'maxLength': maxTextLength},
    },
    'required': ['controlId', 'revision'],
    'additionalProperties': false,
  };

  Expando<Map<String, String>> _ids = Expando();
  String _nonce = _newNonce();
  int _serial = 0;
  int _revision = 0;
  Element? _root;
  List<_Control> _controls = [];
  final List<_AiLocalDialogSurfaceState> _dialogs = [];
  final _pendingCallbacks = <(Element, String), Future<void>>{};
  final _uiInvocations = <_AiControlInvocation>{};
  static final _callbackZoneKey = Object();
  Element? _activeSurface;

  List<Map<String, Object?>> get _navigation => [
    for (final c in _controls)
      if (c.type == 'navigation_tab')
        {'label': c.label, 'selected': c.constraints['selected'],
          'controlId': c.id, 'revision': _revision},
  ];

  Widget workspace({required Widget child}) =>
      AiControlsScope(wrapDialog: wrapDialog, child: child);

  Widget wrapDialog(BuildContext origin, Widget child) {
    _discover();
    return _AiLocalDialogSurface(
      adapter: this,
      origin: origin,
      epoch: _nonce,
      admitted: _workspaceOrigin(origin),
      child: child,
    );
  }

  bool _workspaceOrigin(BuildContext context) {
    final root = rootContext();
    if (context is! Element || !context.mounted || root == null) return false;
    var belongs = identical(context, root);
    var protected = _blocked(context.widget) || _hidden(context.widget);
    context.visitAncestorElements((parent) {
      protected |= _blocked(parent.widget) || _hidden(parent.widget);
      belongs |=
          identical(parent, root) ||
          _dialogs.any(
            (dialog) =>
                dialog.mounted &&
                dialog.epoch == _nonce &&
                dialog.admitted &&
                identical(parent, dialog.context),
          );
      return true;
    });
    return belongs && !protected;
  }

  static String _newNonce() {
    final random = Random.secure();
    return List.generate(
      12,
      (_) => random.nextInt(256),
    ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Call on identity/page changes, even if Flutter reuses the same elements.
  void reset() {
    _ids = Expando();
    _nonce = _newNonce();
    _serial = 0;
    _root = null;
    _controls = [];
    _activeSurface = null;
    ++_revision;
  }

  Map<String, Object?> listControls() {
    _discover();
    return {
      'available': _root != null,
      'revision': _revision,
      'actionId': actionId,
      if (_navigation.isNotEmpty) 'navigation': _navigation,
      'controls': [
        for (final control in _controls) control.describe(_revision),
      ],
    };
  }

  Map<String, Object?> readPage({int limit = 100}) {
    _discover();
    final root = _activeSurface;
    final navigation = _navigation;
    final texts = <String>[for (final item in navigation) item['label'] as String];
    final viewport = root == null ? null : _bounds(root.findRenderObject());
    if (root != null && viewport != null) {
      void visit(Element element) {
        if (texts.length >= limit ||
            !element.mounted ||
            _blocked(element.widget) ||
            _hidden(element.widget))
          return;
        final widget = element.widget;
        if (widget is EcjtuMobileNavigationBar) return;
        if (widget is TextField || widget is EditableText) return;
        if (widget is Text || widget is RichText) {
          if (!_visible(element, viewport)) return;
          final raw = widget is Text
              ? widget.data ?? widget.textSpan?.toPlainText() ?? ''
              : (widget as RichText).text.toPlainText();
          final value = _safeLabel(raw);
          if (value.isNotEmpty && !texts.contains(value)) texts.add(value);
          return;
        }
        element.visitChildren(visit);
      }

      visit(root);
    }
    return {
      'available': root != null,
      'revision': _revision,
      'texts': texts,
      if (navigation.isNotEmpty) 'navigation': navigation,
      'images': _pageImages().keys.indexed
          .map(
            (item) => {
              'id': item.$2,
              'imageNumber': item.$1 + 1,
              'tool': 'get_app_images',
            },
          )
          .toList(),
    };
  }

  Map<String, Element> _pageImages() {
    final root = _activeSurface;
    final viewport = root == null ? null : _bounds(root.findRenderObject());
    final images = <String, Element>{};
    if (root == null || viewport == null) return images;
    void visit(Element element) {
      if (images.length >= AiAttachmentReader.maxAttachments ||
          !element.mounted ||
          _blocked(element.widget) ||
          _hidden(element.widget))
        return;
      final widget = element.widget;
      if ((widget is EcjtuCachedImage ||
              widget is Image && widget.image is MemoryImage) &&
          _visible(element, viewport)) {
        final id = (_ids[element] ??= {}).putIfAbsent(
          'image',
          () => 'im_${_nonce}_${(++_serial).toRadixString(16)}',
        );
        images[id] = element;
        return;
      }
      element.visitChildren(visit);
    }

    visit(root);
    return images;
  }

  Future<List<AiChatAttachment>> readImages(Map<String, Object?> args) async {
    _discover();
    final visible = _pageImages();
    final requested =
        (args['imageIds'] as List?)?.cast<String>() ?? visible.keys.toList();
    if (requested.any((id) => !visible.containsKey(id))) {
      throw const AiToolException('image_not_visible', '图片所在页面已变更，请重新读取页面');
    }
    final token = AiChatCancellation();
    final reader = AiAttachmentReader(desktop: false);
    final ready = <AiChatAttachment>[];
    var totalBytes = 0;
    try {
      for (final id in requested.toSet()) {
        final element = visible[id]!;
        final widget = element.widget;
        final bytes = widget is EcjtuCachedImage
            ? await EcjtuImageCache.read(widget.url)
            : ((widget as Image).image as MemoryImage).bytes;
        _discover();
        if (!element.mounted ||
            !identical(element.widget, widget) ||
            !identical(_pageImages()[id], element)) {
          throw const AiToolException('image_not_visible', '图片所在页面已变更，请重新读取页面');
        }
        totalBytes += bytes.length;
        if (totalBytes > AiAttachmentReader.maxTotalBytes) {
          throw const AiToolException('image_size', '图片总大小超过 32 MB，请分批读取');
        }
        final extension = bytes.length >= 12 && bytes[0] == 137
            ? 'png'
            : bytes.length >= 3 && bytes[0] == 255
            ? 'jpg'
            : bytes.length >= 6 && bytes[0] == 71
            ? 'gif'
            : 'webp';
        final image = await reader.read(
          AiAttachmentInput(name: '应用图片.${extension}', bytes: bytes),
          token,
        );
        if (image.summary.kind != AiAttachmentKind.image) {
          throw const AiToolException('image_format', '图片格式暂时无法读取');
        }
        ready.add(
          AiChatAttachment(
            summary: AiAttachmentSummary.fromJson({
              ...image.summary.toJson(),
              'id': id,
              'imageNumber': visible.keys.toList().indexOf(id) + 1,
            }),
            encodedData: image.encodedData,
          ),
        );
      }
      return ready;
    } finally {
      token.cancel();
    }
  }

  /// Fresh descriptor for the parent's approval title and argument schema.
  Map<String, Object?> describe(String controlId, int revision) =>
      _resolve(controlId, revision).describe(_revision);

  Future<void> invoke(Map<String, Object?> args) async {
    if (args.keys.any(
          (key) => !const {'controlId', 'revision', 'value'}.contains(key),
        ) ||
        args['controlId'] is! String ||
        args['revision'] is! int ||
        (args['revision'] as int) < 0 ||
        (args.containsKey('value') &&
            (args['value'] is! String ||
                (args['value'] as String).length > maxTextLength))) {
      _invalid();
    }
    final id = args['controlId'] as String;
    final revision = args['revision'] as int;
    final value = args['value'] as String?;
    final approved = _resolve(id, revision);
    approved.validate(value);

    Future<void> dispatch() async {
      await beforeInvoke?.call();
      final fresh = _resolve(id, revision);
      if (!identical(approved.element, fresh.element)) _stale();
      fresh.validate(value);
      if (_pendingCallbacks.containsKey((fresh.element, fresh.operation))) {
        throw const AiToolException('action_busy', '此控件的上一项操作仍在进行');
      }
      final invocation = _AiControlInvocation(this, fresh);
      try {
        await runZoned(
          () => fresh.apply(value),
          zoneValues: {_callbackZoneKey: invocation},
        );
      } finally {
        invocation.dispose();
      }
    }

    final network = scope;
    if (network == null) {
      await dispatch();
    } else {
      final ticket = network.capture();
      if (AiNetworkScope.currentTicket != null && ticket == null) {
        throw const AiToolException('network_scope_mismatch', '网络操作归属暂不可用');
      }
      // Reenter the bridge's ticket; allocating one here would split its budget.
      await network.reenter(ticket, dispatch);
    }
  }

  _Control _resolve(String id, int revision) {
    _discover();
    if (revision != _revision) _stale();
    for (final control in _controls) {
      if (control.id == id) {
        if (!control.element.mounted || !control.enabled) {
          throw const AiToolException('control_unavailable', '此控件当前不可用');
        }
        return control;
      }
    }
    _stale();
  }

  void _discover() {
    final context = rootContext();
    Element? root = context is Element && context.mounted ? context : null;
    if (root != null) {
      var protected = _blocked(root.widget) || _hidden(root.widget);
      root.visitAncestorElements((ancestor) {
        if (_blocked(ancestor.widget) || _hidden(ancestor.widget)) {
          protected = true;
          return false;
        }
        return true;
      });
      if (protected) root = null;
    }
    final viewport = root == null ? null : _bounds(root.findRenderObject());
    if (viewport == null || viewport.isEmpty) root = null;
    if (root != null && !_visible(root, viewport!)) root = null;
    if (!identical(root, _root)) {
      reset();
      _root = root;
    }
    Element? surface = root;
    Rect? surfaceViewport = viewport;
    if (root != null) {
      for (final dialog in _dialogs) {
        if (!dialog.mounted) continue;
        final element = dialog.context as Element;
        final bounds = _bounds(element.findRenderObject());
        if (bounds == null || !_visible(element, bounds)) continue;
        surface =
            dialog.epoch == _nonce &&
                dialog.admitted &&
                _workspaceOrigin(dialog.origin) &&
                !_containsProtected(element, dialog: true)
            ? element
            : null;
        surfaceViewport = bounds;
      }
    }
    _activeSurface = surface;
    final found = <_Control>[];
    if (surface != null) {
      void visit(Element element) {
        if (!element.mounted ||
            _blocked(element.widget) ||
            _hidden(element.widget)) {
          return;
        }
        final widget = element.widget;
        if (_supported(widget)) {
          // Own the subtree, including disabled controls' internal gestures.
          if (!_visible(element, surfaceViewport!)) return;
          if (widget is Scrollable || _typedControl(widget) || !_containsProtected(element)) {
            final texts = _childrenTexts(element);
            final label = _label(element, texts);
            final nodes = _buildControls(element, label, texts);
            final ids = _ids[element] ??= {};
            for (final control in nodes) {
              control.id = ids.putIfAbsent(
                control.type == 'navigation_tab' || control.type == 'segment'
                    ? '${control.type}:${control.label}' : control.operation,
                () => 'lc_${_nonce}_${(++_serial).toRadixString(16)}',
              );
              found.add(control);
            }
          }
          if (widget is GestureDetector || widget is Scrollable) {
            element.visitChildren(visit);
          }
          return;
        }
        element.visitChildren(visit);
      }

      visit(surface);
    }
    if (!_sameInventory(found, _controls)) ++_revision;
    _controls = found;
  }

  static bool _sameInventory(List<_Control> a, List<_Control> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; ++i) {
      if (!identical(a[i].element, b[i].element) ||
          !identical(a[i].widget, b[i].widget) ||
          a[i].signature != b[i].signature ||
          !_sameBindings(a[i].bindings, b[i].bindings)) {
        return false;
      }
    }
    return true;
  }

  static bool _sameBindings(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; ++i) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  // Read the public Flutter binding once, independently of its native or
  // painted implementation. Never traverse the underlying platform view.
  static bool _typedControl(Widget widget) =>
      widget is EcjtuMobileNavigationBar ||
      widget is EcjtuSlidingSegments ||
      widget is EcjtuSwitch ||
      widget is EcjtuIosIconButton;

  static bool _supported(Widget widget) =>
      _typedControl(widget) ||
      widget is CupertinoButton ||
      widget is CupertinoSwitch ||
      widget is ChoiceChip || widget is FilterChip ||
      widget is ButtonStyleButton ||
      widget is IconButton ||
      widget is MobileChromeButton ||
      widget is InkResponse ||
      (widget is GestureDetector && widget.onTap != null) ||
      widget is Checkbox ||
      widget is Switch ||
      widget is Slider ||
      widget is EcjtuSelectBox ||
      widget is Scrollable ||
      widget is TextField;

  static bool _credentialField(TextField widget) =>
      widget.obscureText ||
      widget.keyboardType == TextInputType.visiblePassword ||
      (widget.autofillHints?.any(
            const {
              AutofillHints.username,
              AutofillHints.password,
              AutofillHints.newUsername,
              AutofillHints.newPassword,
              AutofillHints.oneTimeCode,
              AutofillHints.creditCardNumber,
              AutofillHints.creditCardSecurityCode,
            }.contains,
          ) ??
          false);

  static const _protectedSurfaceNames = {
    'SettingsPage',
    'AccountManagerPage',
    'AuthenticationPage',
    'DeveloperModePage',
    'AiChatPage',
    'AiIntegrationPage',
    'AiChatSettingsDialog',
    'AiQuotaSettingsDialog',
    'AiChatConversationsDialog',
    '_AiActionDialog',
    'AuthenticatedWebPage',
    'BrowserChrome',
    'BrowserActionMenu',
    'InAppWebView',
    'WebViewWidget',
    'Webview',
    'PhysicsComponentPage',
    'MobileApplicationMessageView',
    'EcjtuImageGallery',
    'EcjtuWindowCaptionButton',
    '_UpdateDialog',
    '_GitHubAuthorizationDialog',
    '_DiaryPasswordDialog',
    'JwxtRecoveryDialog',
    'MobileCaptchaDialog',
  };

  static bool _blocked(Widget widget) =>
      widget is AiProtectedControls ||
      (widget is SettingsPage && !widget.allowAiControls) ||
      widget is AccountManagerPage ||
      widget is AuthenticationPage ||
      widget is DeveloperModePage ||
      widget is AiChatPage ||
      widget is AiIntegrationPage ||
      widget is AiChatSettingsDialog ||
      widget is AiQuotaSettingsDialog ||
      widget is AuthenticatedWebPage ||
      widget is AndroidView ||
      widget is UiKitView ||
      widget is AppKitView ||
      widget is HtmlElementView ||
      widget is PlatformViewLink ||
      widget is PlatformViewSurface ||
      (widget is TextField && _credentialField(widget)) ||
      (widget is EditableText && widget.obscureText) ||
      _protectedSurfaceNames.contains(
            widget.runtimeType.toString().split('<')[0],
          ) &&
          !(widget is SettingsPage && widget.allowAiControls);

  static bool _hidden(Widget widget) =>
      (widget is Offstage && widget.offstage) ||
      (widget is SliverOffstage && widget.offstage) ||
      (widget is Visibility && !widget.visible) ||
      (widget is Opacity && widget.opacity == 0) ||
      (widget is IgnorePointer && widget.ignoring) ||
      (widget is AbsorbPointer && widget.absorbing);

  static bool _containsProtected(Element owner, {bool dialog = false}) {
    var blocked = false;
    void visit(Element child) {
      if (blocked) return;
      // The opted-in settings sheet isolates sensitive sections during traversal.
      final widget = child.widget;
      if (dialog && widget is SettingsPage && widget.allowAiControls) return;
      if (_blocked(child.widget)) {
        blocked = true;
        return;
      }
      child.visitChildren(visit);
    }

    owner.visitChildren(visit);
    return blocked;
  }

  static Rect? _bounds(RenderObject? render) {
    if (render is! RenderBox || !render.attached || !render.hasSize) {
      return null;
    }
    final rect = MatrixUtils.transformRect(
      render.getTransformTo(null),
      Offset.zero & render.size,
    );
    return rect.isFinite ? rect : null;
  }

  static bool _visible(Element element, Rect viewport) {
    final overlays = <RenderObject>{};
    element.visitAncestorElements((ancestor) {
      if (ancestor.widget is Overlay) {
        final render = ancestor.findRenderObject();
        if (render != null) overlays.add(render);
      }
      return true;
    });
    final render = element.findRenderObject();
    final bounds = _bounds(render);
    if (bounds == null) return false;
    var visible = bounds.intersect(viewport);
    RenderObject? child = render;
    while (child != null) {
      if ((child is RenderOffstage && child.offstage) ||
          (child is RenderSliverOffstage && child.offstage) ||
          (child is RenderOpacity && child.opacity == 0) ||
          (child is RenderAnimatedOpacity && child.opacity.value == 0) ||
          (child is RenderSliverOpacity && child.opacity == 0) ||
          (child is RenderSliverAnimatedOpacity && child.opacity.value == 0) ||
          (child is RenderIgnorePointer && child.ignoring) ||
          (child is RenderAbsorbPointer && child.absorbing)) {
        return false;
      }
      final parent = child.parent;
      if (parent == null) break;
      if (overlays.contains(parent)) {
        // Overlay keeps maintained opaque-route descendants mounted but offstage.
        var onstage = false;
        parent.visitChildrenForSemantics((candidate) {
          if (identical(candidate, child)) onstage = true;
        });
        if (!onstage) return false;
      }
      if (parent is RenderIndexedStack) {
        RenderBox? selected = parent.firstChild;
        for (var i = 0; i < (parent.index ?? -1) && selected != null; ++i) {
          selected = parent.childAfter(selected);
        }
        if (parent.index == null || !identical(selected, child)) return false;
      }
      final clip = parent.describeApproximatePaintClip(child);
      if (clip != null) {
        visible = visible.intersect(
          MatrixUtils.transformRect(parent.getTransformTo(null), clip),
        );
      }
      if (parent is RenderView) {
        visible = visible.intersect(Offset.zero & parent.size);
      }
      if (!visible.isFinite || visible.isEmpty) return false;
      child = parent;
    }
    return !visible.isEmpty;
  }

  static String _safeLabel(String value) {
    final text = value.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (RegExp(
      r'^\S+\.(?:svg|png|jpe?g|gif|webp|ico)$',
      caseSensitive: false,
    ).hasMatch(text))
      return '';
    // Never turn a displayed URL or filesystem path into a tool argument/label.
    if (RegExp(
      r'(?:[a-z][a-z0-9+.-]*://|[a-z]:[\\/]|\\\\|(?:^|\s)/[\w.])',
      caseSensitive: false,
    ).hasMatch(text)) {
      return '';
    }
    return text.length <= 160 ? text : text.substring(0, 160);
  }

  static List<String> _childrenTexts(Element owner) {
    final texts = <String>[];
    final widget = owner.widget;
    final Widget? content = switch (widget) {
      ButtonStyleButton() => widget.child,
      IconButton() => widget.icon,
      MobileChromeButton() => widget.icon,
      InkResponse() => widget.child,
      CupertinoButton() => widget.child,
      ChoiceChip() => widget.label,
      FilterChip() => widget.label,
      EcjtuMobileNavigationBar() || EcjtuSlidingSegments() ||
      EcjtuSwitch() || EcjtuIosIconButton() || CupertinoSwitch() => null,
      GestureDetector() => widget.child,
      TextField(contextMenuBuilder: buildEcjtuPlatformTextContextMenu) ||
      Checkbox() ||
      Switch() ||
      Slider() ||
      Scrollable() ||
      EcjtuSelectBox() => null,
      _ => widget,
    };
    if (content == null) return texts;
    Element? source;
    var searchBudget = 256;
    void findContent(Element element) {
      if (source != null || --searchBudget < 0 || _blocked(element.widget)) {
        return;
      }
      if (identical(element.widget, content)) {
        source = element;
        return;
      }
      element.visitChildren(findContent);
    }

    findContent(owner);
    if (source == null) return texts;
    return _localTexts(source!, owner: owner);
  }

  static List<String> _localTexts(
    Element source, {
    Element? owner,
    int maxDepth = 18,
    int budget = 192,
  }) {
    final texts = <String>[];
    void visit(Element element, int depth) {
      if (--budget < 0 || depth > maxDepth || texts.length >= 8) return;
      final widget = element.widget;
      if (_blocked(widget) || _hidden(widget)) return;
      final raw = switch (widget) {
        Text() => widget.data ?? widget.textSpan?.toPlainText() ?? '',
        Icon() => widget.semanticLabel ?? '',
        RichText() => widget.text.toPlainText(),
        Semantics() => widget.properties.label ?? '',
        Tooltip() => widget.message ?? widget.richMessage?.toPlainText() ?? '',
        _ => '',
      };
      if (raw.isNotEmpty) {
        final bounds = _bounds(element.findRenderObject());
        if (bounds == null || !_visible(element, bounds)) return;
        final label = _safeLabel(raw);
        if (label.isNotEmpty && !texts.contains(label)) texts.add(label);
        if (label.isNotEmpty || widget is Text || widget is RichText) return;
      }
      if (widget is TextField ||
          widget is EditableText ||
          widget is Scrollable ||
          widget is ScrollView ||
          widget is Navigator ||
          widget is Overlay ||
          (!identical(element, owner) && _supported(widget))) {
        return;
      }
      element.visitChildren((child) => visit(child, depth + 1));
    }

    visit(source, 0);
    return texts;
  }

  static String _label(Element element, List<String> texts) {
    final widget = element.widget;
    String? own;
    if (widget is IconButton) own = widget.tooltip;
    if (widget is EcjtuIosIconButton) own = widget.label;
    if (widget is EcjtuSelectBox) own = _selectLabel(widget, widget.value);
    if (widget is TextField) {
      own = widget.decoration?.labelText ?? widget.decoration?.hintText;
    }
    if (own != null && _safeLabel(own).isNotEmpty) return _safeLabel(own);
    String? nearby;
    var depth = 0;
    Element branch = element;
    element.visitAncestorElements((parent) {
      if (++depth > 16 ||
          _blocked(parent.widget) ||
          _supported(parent.widget)) {
        return false;
      }
      final widget = parent.widget;
      final semantic = switch (widget) {
        Tooltip() => widget.message ?? widget.richMessage?.toPlainText() ?? '',
        Semantics() => widget.properties.label ?? '',
        _ => '',
      };
      if (_safeLabel(semantic).isNotEmpty) {
        nearby = semantic;
        return false;
      }
      if (widget is Flex) {
        if (texts.isNotEmpty) return false;
        final siblings = <Element>[];
        parent.visitChildren(siblings.add);
        final index = siblings.indexOf(branch);
        final candidates = [
          for (var offset = 1; offset <= 3; ++offset)
            if (index - offset >= 0) siblings[index - offset],
          if (index + 1 < siblings.length) siblings[index + 1],
        ];
        for (final sibling in candidates) {
          final labels = _localTexts(sibling, maxDepth: 8, budget: 64);
          if (labels.isNotEmpty) {
            nearby = labels.join(' · ');
            break;
          }
        }
        return false;
      }
      if (widget is ScrollView ||
          widget is Navigator ||
          widget is Overlay ||
          widget is Scaffold ||
          widget is Stack)
        return false;
      branch = parent;
      return nearby == null;
    });
    final safe = _safeLabel(nearby ?? '');
    if (safe.isNotEmpty) return safe;
    if (texts.isNotEmpty) return texts.join(' · ');
    if (safe.isEmpty && widget is Scrollable) {
      return axisDirectionToAxis(widget.axisDirection) == Axis.vertical
          ? '页面纵向滚动'
          : '页面横向滚动';
    }
    return safe.isNotEmpty ? safe : '未命名控件';
  }

  static List<_Control> _buildControls(
    Element element,
    String label,
    List<String> texts,
  ) {
    final widget = element.widget;
    _Control node(
      String type,
      bool enabled,
      void Function(String?) validate,
      Future<void> Function(String?) apply, {
      String operation = 'value',
      Map<String, Object?> constraints = const {},
      List<Object?> bindings = const [],
    }) => _Control(
      element: element,
      type: type,
      label: label,
      texts: texts,
      enabled: enabled,
      operation: operation,
      constraints: constraints,
      bindings: bindings,
      validate: validate,
      apply: apply,
    );

    if (widget is Scrollable &&
        element is StatefulElement &&
        element.state is ScrollableState) {
      final position = (element.state as ScrollableState).position;
      if (!position.hasContentDimensions ||
          !position.hasViewportDimension ||
          !position.pixels.isFinite ||
          !position.minScrollExtent.isFinite ||
          !position.maxScrollExtent.isFinite ||
          !position.viewportDimension.isFinite) {
        return [];
      }
      return [
        node(
          'scrollable',
          position.maxScrollExtent > position.minScrollExtent &&
              position.viewportDimension > 0 &&
              position.physics.shouldAcceptUserOffset(position),
          (value) {
            if (!const [
              'forward',
              'backward',
              'start',
              'end',
            ].contains(value)) {
              _invalid();
            }
          },
          (value) async {
            final distance = position.viewportDimension * .8;
            final target = switch (value) {
              'start' => position.minScrollExtent,
              'end' => position.maxScrollExtent,
              'forward' => position.pixels + distance,
              _ => position.pixels - distance,
            };
            position.jumpTo(
              target
                  .clamp(position.minScrollExtent, position.maxScrollExtent)
                  .toDouble(),
            );
            await WidgetsBinding.instance.endOfFrame;
          },
          operation: 'scroll',
          bindings: [position],
          constraints: {
            'choices': const ['forward', 'backward', 'start', 'end'],
            'axis': axisDirectionToAxis(widget.axisDirection).name,
            'axisDirection': widget.axisDirection.name,
            'position': position.pixels,
            'minimum': position.minScrollExtent,
            'maximum': position.maxScrollExtent,
            'viewportExtent': position.viewportDimension,
            'canScrollForward': position.pixels < position.maxScrollExtent,
            'canScrollBackward': position.pixels > position.minScrollExtent,
          },
        ),
      ];
    }

    if (widget is TextField) {
      EditableText? editable;
      void find(Element child) {
        if (_blocked(child.widget)) return;
        if (child.widget is EditableText) {
          editable = child.widget as EditableText;
          return;
        }
        child.visitChildren(find);
      }

      element.visitChildren(find);
      final field = editable;
      final enabled =
          (widget.enabled ?? widget.decoration?.enabled ?? true) &&
          !widget.readOnly &&
          (field != null && !field.readOnly ||
              widget is EcjtuTextField && widget.controller != null);
      void validate(String? value) {
        if (value == null || value.length > maxTextLength) _invalid();
      }

      Future<void> write(String? value, {bool submit = false}) async {
        final controller = field?.controller ?? widget.controller!;
        final oldValue = controller.value;
        var next = TextEditingValue(
          text: value!,
          selection: TextSelection.collapsed(offset: value.length),
        );
        for (final formatter
            in field?.inputFormatters ??
                widget.inputFormatters ??
                <TextInputFormatter>[]) {
          next = formatter.formatEditUpdate(oldValue, next);
        }
        if (next.text.length > maxTextLength) _invalid();
        controller.value = next;
        if (oldValue.text != next.text && widget.onChanged != null) {
          await _call(widget.onChanged!, [next.text]);
        }
        if (submit) await _call(widget.onSubmitted!, [next.text]);
      }

      return [
        node(
          'text',
          enabled,
          validate,
          write,
          constraints: {
            'maxLength': maxTextLength,
            if (widget.maxLength != null && widget.maxLength! > 0)
              'fieldMaxLength': widget.maxLength,
          },
        ),
        if (widget.onSubmitted != null)
          node(
            'text',
            enabled,
            validate,
            (value) => write(value, submit: true),
            operation: 'submit',
            constraints: {'maxLength': maxTextLength},
          ),
      ];
    }
    if (widget is EcjtuMobileNavigationBar || widget is EcjtuSlidingSegments) {
      final (items, selected, change) = widget is EcjtuSlidingSegments
          ? (widget.items, widget.selectedIndex, widget.onChanged)
          : ((widget as EcjtuMobileNavigationBar).destinations.map((d) => d.label).toList(),
              widget.selectedIndex, widget.onSelected);
      if (items.toSet().length != items.length) return const [];
      return [
        for (final (i, item) in items.indexed)
          if (item.isNotEmpty && item == _safeLabel(item))
          _Control(
            element: element,
            type: widget is EcjtuMobileNavigationBar ? 'navigation_tab' : 'segment',
            label: item,
            texts: [item],
            enabled: true,
            operation: 'click',
            constraints: {'selected': i == selected,
              if (widget is EcjtuMobileNavigationBar) 'group': '底部导航'},
            bindings: [change],
            validate: (value) { if (value != null) _invalid(); },
            apply: (_) => _call(change, [i]),
          ),
      ];
    }
    if (widget is EcjtuIosIconButton && widget.menu.isNotEmpty && widget.onSelected != null) {
      final (choices, selected, change) = (widget.menu, widget.selectedIndex, widget.onSelected!);
      final valid = choices.isNotEmpty && choices.toSet().length == choices.length &&
          choices.every((v) => v.isNotEmpty && v == _safeLabel(v));
      if (!valid) return const [];
      return [
        node('select', true, (value) {
          if (!choices.contains(value)) _invalid();
        }, (value) => _call(change, [choices.indexOf(value!)]),
          constraints: {
            'choices': choices,
            if (selected >= 0 && selected < choices.length)
              'value': choices[selected],
          },
          bindings: [change]),
      ];
    }
    if (widget is EcjtuSelectBox) {
      final choices = <String>[];
      var valid = widget.items.isNotEmpty;
      for (final item in widget.items) {
        final raw = _selectLabel(widget, item);
        final safe = _safeLabel(raw);
        if (safe.isEmpty || raw.length > 160 || choices.contains(raw)) {
          valid = false;
        }
        choices.add(safe.isEmpty ? '' : raw);
      }
      return [
        node(
          'select',
          widget.enabled && valid,
          (value) {
            if (!valid || !choices.contains(value)) _invalid();
          },
          (value) => _call((widget as dynamic).onChanged as Function, [
            widget.items[choices.indexOf(value!)],
          ]),
          constraints: {'choices': choices},
          bindings: [...widget.items],
        ),
      ];
    }
    if (widget is Checkbox || widget is Switch || widget is EcjtuSwitch ||
        widget is CupertinoSwitch || widget is FilterChip || widget is ChoiceChip) {
      final (Function? callback, bool? current) = switch (widget) {
        Checkbox() => (widget.onChanged, widget.value),
        Switch() => (widget.onChanged, widget.value),
        EcjtuSwitch() => (widget.onChanged, widget.value),
        CupertinoSwitch() => (widget.onChanged, widget.value),
        FilterChip() => (widget.onSelected, widget.selected),
        ChoiceChip() => (widget.onSelected, widget.selected),
        _ => throw StateError('Unsupported boolean control'),
      };
      return [
        node(
          widget is Checkbox ? 'checkbox' : (widget is ChoiceChip || widget is FilterChip) ? 'chip' : 'switch',
          callback != null,
          (value) {
            if (value != 'true' && value != 'false') _invalid();
          },
          (value) => _call(callback!, [value == 'true']),
          constraints: {
            'choices': const ['true', 'false'],
            'value': current,
          },
        ),
      ];
    }
    if (widget is Slider) {
      return [
        node(
          'slider',
          widget.onChanged != null && widget.min < widget.max,
          (value) {
            if (value == null ||
                !RegExp(
                  r'^-?(?:\d+(?:\.\d+)?|\.\d+)(?:[eE][+-]?\d+)?$',
                ).hasMatch(value)) {
              _invalid();
            }
            final number = double.tryParse(value);
            if (number == null ||
                !number.isFinite ||
                number < widget.min ||
                number > widget.max) {
              _invalid();
            }
            if (widget.divisions != null) {
              final step =
                  (number - widget.min) /
                  (widget.max - widget.min) *
                  widget.divisions!;
              if ((step - step.round()).abs() > 1e-8) _invalid();
            }
          },
          (value) async {
            final number = double.parse(value!);
            if (widget.onChangeStart != null) {
              await _call(widget.onChangeStart!, [number]);
            }
            await _call(widget.onChanged!, [number]);
            if (widget.onChangeEnd != null) {
              await _call(widget.onChangeEnd!, [number]);
            }
          },
          constraints: {
            'minimum': widget.min,
            'maximum': widget.max,
            if (widget.divisions != null) 'divisions': widget.divisions,
          },
        ),
      ];
    }
    Function? callback;
    String type;
    if (widget is ButtonStyleButton) {
      callback = widget.onPressed;
      type = 'button';
    } else if (widget is IconButton) {
      callback = widget.onPressed;
      type = 'icon_button';
    } else if (widget is MobileChromeButton) {
      callback = widget.onTap;
      type = 'icon_button';
    } else if (widget is CupertinoButton) {
      callback = widget.onPressed;
      type = 'button';
    } else if (widget is EcjtuIosIconButton) {
      callback = widget.onPressed;
      type = 'icon_button';
    } else if (widget is InkResponse) {
      callback = widget.onTap;
      type = 'inkwell';
    } else {
      callback = (widget as GestureDetector).onTap;
      type = 'tap';
    }
    return [
      node(
        type,
        callback != null,
        (value) {
          if (value != null) _invalid();
        },
        (_) => _call(callback!, []),
        operation: 'click',
      ),
    ];
  }
}

class _AiLocalDialogSurface extends StatefulWidget {
  const _AiLocalDialogSurface({
    required this.adapter,
    required this.origin,
    required this.epoch,
    required this.admitted,
    required this.child,
  });
  final AiLocalControls adapter;
  final BuildContext origin;
  final String epoch;
  final bool admitted;
  final Widget child;

  @override
  State<_AiLocalDialogSurface> createState() => _AiLocalDialogSurfaceState();
}

class _AiLocalDialogSurfaceState extends State<_AiLocalDialogSurface> {
  late final String epoch = widget.epoch;
  late final BuildContext origin = widget.origin;
  late final bool admitted = widget.admitted;

  @override
  void initState() {
    super.initState();
    widget.adapter._dialogs.add(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      for (final invocation in widget.adapter._uiInvocations.toList()) {
        invocation.dialogReady(this);
      }
    });
  }

  @override
  void dispose() {
    widget.adapter._dialogs.remove(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

String _selectLabel(EcjtuSelectBox widget, Object? item) {
  // A raw generic getter would cast (T) => String to (dynamic) => String.
  final Function builder = (widget as dynamic).labelBuilder as Function;
  return Function.apply(builder, [item]) as String;
}

class _Control {
  _Control({
    required this.element,
    required this.type,
    required this.label,
    required this.texts,
    required this.enabled,
    required this.operation,
    required this.constraints,
    required this.bindings,
    required this.validate,
    required this.apply,
  }) : widget = element.widget;

  final Element element;
  final Widget widget;
  late final String id;
  final String type;
  final String label;
  final List<String> texts;
  final bool enabled;
  final String operation;
  final Map<String, Object?> constraints;
  final List<Object?> bindings;
  final void Function(String?) validate;
  final Future<void> Function(String?) apply;

  String get signature => jsonEncode(describe(0));

  Map<String, Object?> describe(int revision) => {
    'controlId': id,
    'revision': revision,
    'type': type,
    'label': label,
    'childrenTexts': [...texts],
    'enabled': enabled,
    'visible': true,
    'operation': operation,
    ...constraints.map(
      (key, value) => MapEntry(key, value is List ? [...value] : value),
    ),
    'inputSchema': {
      'type': 'object',
      'properties': {
        'controlId': {'type': 'string', 'const': id},
        'revision': {'type': 'integer', 'const': revision},
        if (operation != 'click')
          'value': {
            'type': 'string',
            'maxLength': AiLocalControls.maxTextLength,
            if (constraints['choices'] case final List choices)
              'enum': [...choices],
          },
      },
      'required': ['controlId', 'revision', if (operation != 'click') 'value'],
      'additionalProperties': false,
    },
  };
}

Future<void> _call(Function callback, List<Object?> args) async {
  final invocation = Zone.current[AiLocalControls._callbackZoneKey];
  if (invocation is _AiControlInvocation) {
    await invocation.call(callback, args);
    return;
  }
  final result = Function.apply(callback, args);
  if (result is Future) await result;
}

class _AiControlInvocation {
  _AiControlInvocation(this.adapter, this.control)
    : epoch = adapter._nonce,
      route = ModalRoute.of(control.element),
      wasCurrentRoute = ModalRoute.of(control.element)?.isCurrent ?? false,
      previousDialogs = adapter._dialogs.toSet();

  final AiLocalControls adapter;
  final _Control control;
  final String epoch;
  final ModalRoute<dynamic>? route;
  final bool wasCurrentRoute;
  final Set<_AiLocalDialogSurfaceState> previousDialogs;
  final _ready = Completer<void>();
  bool _disposed = false;

  void dialogReady(_AiLocalDialogSurfaceState dialog) {
    if (!_disposed &&
        dialog.epoch == epoch &&
        !previousDialogs.contains(dialog)) {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  void _checkRoute(Duration _) {
    if (_disposed || _ready.isCompleted) return;
    if (wasCurrentRoute && route != null && !route!.isCurrent) {
      _ready.complete();
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback(_checkRoute);
  }

  Future<void> call(Function callback, List<Object?> args) async {
    final key = (control.element, control.operation);
    if (adapter._pendingCallbacks.containsKey(key)) {
      throw const AiToolException('action_busy', '此控件的上一项操作仍在进行');
    }
    final result = Function.apply(callback, args);
    if (result is! Future) return;
    final completion = result.then<void>((_) {});
    adapter._pendingCallbacks[key] = completion;
    unawaited(
      completion.then<void>(
        (_) {
          if (identical(adapter._pendingCallbacks[key], completion)) {
            adapter._pendingCallbacks.remove(key);
          }
        },
        onError: (Object error, StackTrace stack) {
          if (identical(adapter._pendingCallbacks[key], completion)) {
            adapter._pendingCallbacks.remove(key);
          }
          if (_ready.isCompleted) {
            FlutterError.reportError(
              FlutterErrorDetails(
                exception: error,
                stack: stack,
                library: 'AI local controls',
              ),
            );
          }
        },
      ),
    );
    adapter._uiInvocations.add(this);
    WidgetsBinding.instance.addPostFrameCallback(_checkRoute);
    // Route and dialog Futures describe their entire visible lifetime, not
    // completion of a native tap. The callback remains guarded until it settles.
    await Future.any<void>([completion, _ready.future]);
  }

  void dispose() {
    _disposed = true;
    adapter._uiInvocations.remove(this);
  }
}

Never _invalid() => throw const AiToolException('invalid_arguments', '控件参数不正确');
Never _stale() =>
    throw const AiToolException('controls_stale', '页面控件已变化，请重新读取');
