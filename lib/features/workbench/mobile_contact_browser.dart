import 'package:huazhu/widgets/ecjtu_text_context_menu.dart';
import 'message_scroll_boundary.dart';
import '../../theme/ecjtu_glass.dart';
import '../../widgets/mobile_sheet.dart';
import '../../widgets/mobile_sheet_header.dart';
import '../../widgets/ecjtu_mobile_insets.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import '../../widgets/ecjtu_widgets.dart';
import '../../theme/ecjtu_theme.dart';
import 'mobile_messages_models.dart';
import 'mobile_directory_navigation.dart';
import 'smart_work_widgets.dart';
import 'mobile_message_controls.dart';
import 'workbench_search_page.dart';

class MobileContactAvatar extends StatelessWidget {
  const MobileContactAvatar({super.key, required this.contact, this.size = 40});
  final MobilePortalContact contact;
  final double size;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(size >= 64 ? 16 : 6),
    child: Container(
      width: size,
      height: size,
      color: Theme.of(context).colorScheme.primary.withValues(alpha: .12),
      alignment: Alignment.center,
      child:
          (contact.avatarUrl.startsWith('https://') ||
              contact.avatarUrl.startsWith('http://'))
          ? Image.network(
              contact.avatarUrl,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => _initial(context),
            )
          : _initial(context),
    ),
  );
  Widget _initial(BuildContext context) => Text(
    contact.name.isEmpty
        ? '?'
        : String.fromCharCodes(contact.name.runes.take(1)),
    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
      fontSize: size * .4,
      height: 1,
      fontWeight: FontWeight.w600,
    ),
  );
}

Future<MobilePortalContact?> showMobileContact(
  BuildContext context,
  MobilePortalContact contact,
  Future<MobilePortalContact> Function(String) load, {
  bool canChat = false,
}) {
  if (EcjtuMetrics.phoneLayout(context)) {
    return showMobileSheet<MobilePortalContact>(
      context: context,
      heightFactor: (550 / MediaQuery.sizeOf(context).height).clamp(.56, .92),
      handOffAfterDismissal: canChat,
      builder: (_) =>
          _ContactSheet(contact: contact, load: load, canChat: canChat),
    );
  }
  final future = load(contact.userId);
  return showDialog<MobilePortalContact>(
    context: context,
    useRootNavigator: !EcjtuPaneDialogScope.contains(context),
    animationStyle: AnimationStyle.noAnimation,
    builder: (context) => FutureBuilder<MobilePortalContact>(
      future: future,
      builder: (context, snapshot) {
        final person = snapshot.data ?? contact;
        final details = {
          ...person.details,
          if (person.phone.isNotEmpty && !person.details.containsKey('手机'))
            '手机': person.phone,
        };
        return EcjtuDialog(
          maxWidth: 520,
          title: const Text('个人名片'),
          content: MobileContactDetails(
            person: person,
            details: details,
            loading: snapshot.connectionState != ConnectionState.done,
            failed: snapshot.hasError,
          ),
          actions: [
            if (canChat)
              MessageAction(
                icon: Icons.chat_bubble_outline,
                kind: MessageActionStyle.primary,
                label: '聊天',
                onPressed:
                    snapshot.hasError ||
                        snapshot.connectionState != ConnectionState.done
                    ? null
                    : () => Navigator.pop(context, person),
              ),
          ],
        );
      },
    ),
  );
}

class _ContactSheet extends StatefulWidget {
  const _ContactSheet({
    required this.contact,
    required this.load,
    required this.canChat,
  });

  final MobilePortalContact contact;
  final Future<MobilePortalContact> Function(String) load;
  final bool canChat;

  @override
  State<_ContactSheet> createState() => _ContactSheetState();
}

class _ContactSheetState extends State<_ContactSheet> {
  late Future<MobilePortalContact> _profile = _fetch();

  Future<MobilePortalContact> _fetch() =>
      Future.sync(() => widget.load(widget.contact.userId));

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: MobileSheetViewport(
      header: MobileSheetHeader(
        title: '个人名片',
        close: true,
        backLabel: '关闭',
        onBack: () => Navigator.pop(context),
      ),
      content: FutureBuilder<MobilePortalContact>(
        future: _profile,
        builder: (context, snapshot) {
          final person = snapshot.data ?? widget.contact;
          final muted = EcjtuColors.mutedFor(context);
          final fields =
              <String, String>{
                ...person.details,
                if (person.phone.isNotEmpty &&
                    !person.details.containsValue(person.phone))
                  '手机': person.phone,
              }..removeWhere(
                (_, value) =>
                    value.trim().isEmpty ||
                    value == person.name ||
                    value == person.organization,
              );
          return ListView(
            primary: true,
            padding: const EdgeInsets.fromLTRB(
              22,
              MobileSheetViewport.inset,
              22,
              26,
            ),
            children: [
              Center(child: MobileContactAvatar(contact: person, size: 76)),
              const SizedBox(height: 12),
              Text(
                person.name,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (person.organization.isNotEmpty) ...[
                const SizedBox(height: 5),
                SelectableText(
                  person.organization.replaceAll(' / ', '  ›  '),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: muted, fontSize: 15, height: 1.45),
                  contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                ),
              ],
              if (fields.isNotEmpty) ...[
                const SizedBox(height: 22),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: EcjtuGlass.of(context).card,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    children: [
                      for (final field in fields.entries) ...[
                        if (field.key != fields.keys.first)
                          Divider(
                            height: 1,
                            indent: 16,
                            color: EcjtuColors.borderFor(context),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 14,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                flex: 2,
                                child: Text(
                                  field.key,
                                  style: TextStyle(color: muted),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                flex: 5,
                                child: SelectableText(
                                  field.value,
                                  textAlign: TextAlign.end,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w500,
                                  ),
                                  contextMenuBuilder:
                                      buildEcjtuPlatformTextContextMenu,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              if (snapshot.connectionState != ConnectionState.done)
                const Center(child: SheetActivityIndicator())
              else if (snapshot.hasError)
                Center(
                  child: MessageAction(
                    label: '重新读取名片',
                    onPressed: () => setState(() {
                      _profile = _fetch();
                    }),
                  ),
                )
              else if (widget.canChat)
                Center(
                  child: MessageAction(
                    icon: Icons.chat_bubble_outline,
                    kind: MessageActionStyle.primary,
                    label: '聊天',
                    onPressed: () => Navigator.pop(context, person),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}

class MobileContactDetails extends StatelessWidget {
  const MobileContactDetails({
    super.key,
    required this.person,
    required this.details,
    this.loading = false,
    this.failed = false,
  });
  final MobilePortalContact person;
  final Map<String, String> details;
  final bool loading, failed;
  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = EcjtuColors.textFrom(
      context,
      dark ? EcjtuColors.darkTextPrimary : EcjtuColors.smartWorkStrongText,
    );
    final muted = EcjtuColors.mutedFor(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            MobileContactAvatar(contact: person, size: 64),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    person.name,
                    style: TextStyle(
                      color: ink,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      height: 1.4,
                    ),
                  ),
                  if (person.organization.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    SelectableText(
                      person.organization.replaceAll(' / ', '  ›  '),
                      style: TextStyle(fontSize: 14, color: muted, height: 1.6),

                      contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
        if (failed)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              '联系人详情暂时无法读取，请稍后重试',
              style: TextStyle(
                fontSize: 14,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        if (details.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Divider(height: 1, color: EcjtuColors.borderFor(context)),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              Widget label(String text) => Text(
                text,
                style: TextStyle(color: muted, fontSize: 14, height: 1.5),
              );
              Widget value(String text) => SelectableText(
                text,
                style: TextStyle(
                  color: ink,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  height: 1.5,
                ),

                contextMenuBuilder: buildEcjtuPlatformTextContextMenu,
              );
              if (constraints.maxWidth < 460) {
                return Column(
                  children: [
                    for (final entry in details.entries)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(width: 64, child: label(entry.key)),
                            const SizedBox(width: 8),
                            Expanded(child: value(entry.value)),
                          ],
                        ),
                      ),
                  ],
                );
              }
              return Wrap(
                spacing: 16,
                runSpacing: 12,
                children: [
                  for (final entry in details.entries)
                    SizedBox(
                      width: (constraints.maxWidth - 24) / 2,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          label(entry.key),
                          const SizedBox(height: 4),
                          value(entry.value),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class MobileContactBrowser extends StatefulWidget {
  const MobileContactBrowser({
    super.key,
    required this.loadDirectory,
    required this.searchContacts,
    required this.loadContact,
    this.selected = const {},
    this.onSelected,
    this.onChat,
    this.ownUserId = '',
    this.rootLabel = '我的组织',
    this.fillHeight = false,
    this.navigation,
  });
  final Future<MobilePortalDirectory> Function(String) loadDirectory;
  final Future<List<MobilePortalContact>> Function(String) searchContacts;
  final Future<MobilePortalContact> Function(String) loadContact;
  final Set<String> selected;
  final void Function(MobilePortalContact, bool)? onSelected;
  final ValueChanged<MobilePortalContact>? onChat;
  final String ownUserId;
  final String rootLabel;
  final bool fillHeight;
  final MobileDirectoryNavigation? navigation;
  @override
  State<MobileContactBrowser> createState() => _MobileContactBrowserState();
}

class _MobileContactBrowserState extends State<MobileContactBrowser> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final _path = <MobilePortalOrganization>[
    const MobilePortalOrganization(id: '-1', name: '我的组织'),
  ];
  MobilePortalDirectory _directory = const MobilePortalDirectory();
  List<MobilePortalContact> _results = [];
  Timer? _debounce;
  int _generation = 0;
  bool _loading = true;
  String? _error;
  @override
  void initState() {
    super.initState();
    _path[0] = MobilePortalOrganization(id: '-1', name: widget.rootLabel);
    final navigation = widget.navigation;
    if (navigation != null && navigation.path.isNotEmpty) {
      _path
        ..clear()
        ..addAll(navigation.path);
    }
    unawaited(_load());
  }

  @override
  void dispose() {
    final navigation = widget.navigation;
    if (navigation != null) {
      navigation.path
        ..clear()
        ..addAll(_path);
      if (_scroll.hasClients) navigation.scrollOffset = _scroll.offset;
    }
    _generation++;
    _debounce?.cancel();
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final generation = ++_generation;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final result = await widget.loadDirectory(_path.last.id);
      if (mounted && generation == _generation) {
        setState(() => _directory = result);
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() => _error = error.toString());
      }
    } finally {
      if (mounted && generation == _generation) {
        setState(() => _loading = false);
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final offset = widget.navigation?.scrollOffset ?? 0;
          if (mounted && _scroll.hasClients && offset > 0) {
            _scroll.jumpTo(offset.clamp(0, _scroll.position.maxScrollExtent));
          }
        });
      }
    }
  }

  void _searchChanged(String value) {
    _debounce?.cancel();
    final generation = ++_generation;
    if (value.trim().isEmpty) {
      unawaited(_load());
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    _debounce = Timer(const Duration(milliseconds: 400), () async {
      try {
        final result = await widget.searchContacts(value.trim());
        if (mounted && generation == _generation) {
          setState(() => _results = result);
        }
      } catch (error) {
        if (mounted && generation == _generation) {
          setState(() => _error = error.toString());
        }
      } finally {
        if (mounted && generation == _generation) {
          setState(() => _loading = false);
        }
      }
    });
  }

  Future<void> _profile(MobilePortalContact contact) async {
    final chat = await showMobileContact(
      context,
      contact,
      widget.loadContact,
      canChat: widget.onChat != null && contact.userId != widget.ownUserId,
    );
    if (mounted && chat != null) widget.onChat?.call(chat);
  }

  @override
  Widget build(BuildContext context) {
    final searching = _search.text.trim().isNotEmpty;
    final contacts = searching ? _results : _directory.contacts;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final ink = EcjtuColors.textFrom(
      context,
      dark ? EcjtuColors.darkTextPrimary : EcjtuColors.smartWorkStrongText,
    );
    final muted = EcjtuColors.mutedFor(context);
    final orgs = searching
        ? <MobilePortalOrganization>[]
        : _directory.organizations;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WorkbenchSearchField(
          controller: _search,
          hintText: '搜索联系人',
          neutral: true,
          fontSize: 16,
          onChanged: _searchChanged,
        ),
        const SizedBox(height: 12),
        if (!searching)
          Wrap(
            spacing: 4,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (var i = 0; i < _path.length; i++) ...[
                if (i > 0) Icon(Icons.chevron_right, size: 18, color: muted),
                TextButton(
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 8,
                    ),
                    minimumSize: const Size(0, 36),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    foregroundColor: i == _path.length - 1 ? ink : muted,
                    textStyle: EcjtuTheme.buttonTextStyle(fontSize: 14),
                  ),
                  onPressed: () {
                    if (i == _path.length - 1) return;
                    _path.removeRange(i + 1, _path.length);
                    unawaited(_load());
                  },
                  child: Text(_path[i].name),
                ),
              ],
            ],
          ),
        const SizedBox(height: 8),
        if (!_loading &&
            _error == null &&
            widget.onSelected != null &&
            contacts.isNotEmpty)
          Row(
            children: [
              Checkbox(
                value: contacts.every(
                  (p) => widget.selected.contains(p.userId),
                ),
                onChanged: (_) {
                  final select = !contacts.every(
                    (p) => widget.selected.contains(p.userId),
                  );
                  for (final person in contacts) {
                    widget.onSelected!(person, select);
                  }
                },
              ),
              Text('全选', style: TextStyle(fontSize: 16, color: muted)),
              const Spacer(),
              Text(
                '共 ${contacts.length} 人',
                style: TextStyle(fontSize: 16, color: muted),
              ),
              const SizedBox(width: 8),
            ],
          ),
        if (_loading && contacts.isEmpty)
          const SmartWorkLoading(message: '正在读取通讯录')
        else if (_error != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
              SmartWorkHeaderAction(
                label: '重新读取',
                onPressed: () => searching
                    ? _searchChanged(_search.text)
                    : unawaited(_load()),
              ),
            ],
          )
        else
          _ContactViewport(
            fill: widget.fillHeight,
            height: ((orgs.length + contacts.length) * 76.0).clamp(
              76.0,
              (MediaQuery.sizeOf(context).height - 480).clamp(152.0, 380.0),
            ),
            child: MessageScrollBoundary(
              controller: _scroll,
              child: Builder(
                builder: (context) {
                  final content = Material(
                    color: Colors.transparent,
                    child: ListView.separated(
                      controller: _scroll,
                      primary: false,
                      padding: EdgeInsets.only(
                        bottom: EcjtuMobileInsets.bottomOf(context),
                      ),
                      separatorBuilder: (context, index) => Divider(
                        height: 1,
                        thickness: 1,
                        color: EcjtuColors.borderFor(context),
                      ),
                      itemCount:
                          orgs.length +
                          contacts.length +
                          (orgs.isEmpty && contacts.isEmpty ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (orgs.isEmpty && contacts.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.all(20),
                            child: Text('暂无联系人'),
                          );
                        }
                        if (index < orgs.length) {
                          final org = orgs[index];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minLeadingWidth: 36,
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: EcjtuColors.surfaceFrom(
                                  context,
                                  dark
                                      ? EcjtuColors.darkSegmentedSurface
                                      : EcjtuColors.segmentedSurface,
                                ),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: EcjtuIcon(
                                'smart_work_users.svg',
                                size: 20,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            title: Text(
                              org.name,
                              style: TextStyle(
                                color: ink,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () {
                              _path.add(org);
                              unawaited(_load());
                            },
                          );
                        }
                        final person = contacts[index - orgs.length];
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minLeadingWidth: 36,
                          leading: MobileContactAvatar(
                            contact: person,
                            size: 36,
                          ),
                          title: Text(
                            person.name,
                            style: TextStyle(
                              color: ink,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          subtitle: person.organization.isEmpty
                              ? null
                              : Text(
                                  person.organization,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: muted,
                                    height: 1.5,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: '个人名片',
                                icon: EcjtuIcon(
                                  'smart_work_id_card.svg',
                                  size: 20,
                                  color: muted,
                                ),
                                onPressed: () => _profile(person),
                              ),
                              if (widget.onSelected != null)
                                Checkbox(
                                  value: widget.selected.contains(
                                    person.userId,
                                  ),
                                  onChanged: (v) =>
                                      widget.onSelected!(person, v == true),
                                ),
                            ],
                          ),
                          onTap: () => widget.onSelected == null
                              ? (person.userId == widget.ownUserId
                                    ? _profile(person)
                                    : widget.onChat?.call(person))
                              : widget.onSelected!(
                                  person,
                                  !widget.selected.contains(person.userId),
                                ),
                        );
                      },
                    ),
                  );
                  final platform = Theme.of(context).platform;
                  if (platform == TargetPlatform.android ||
                      platform == TargetPlatform.iOS) {
                    return ScrollConfiguration(
                      behavior: ScrollConfiguration.of(
                        context,
                      ).copyWith(scrollbars: false),
                      child: content,
                    );
                  }
                  return Scrollbar(
                    controller: _scroll,
                    thumbVisibility:
                        (orgs.length + contacts.length) * 76 >
                        (MediaQuery.sizeOf(context).height - 480).clamp(
                          152.0,
                          380.0,
                        ),
                    child: content,
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}

class _ContactViewport extends StatelessWidget {
  const _ContactViewport({
    required this.fill,
    required this.height,
    required this.child,
  });
  final bool fill;
  final double height;
  final Widget child;
  @override
  Widget build(BuildContext context) =>
      fill ? Expanded(child: child) : SizedBox(height: height, child: child);
}
