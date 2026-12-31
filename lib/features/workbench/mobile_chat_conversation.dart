import '../../platform/ios_platform.dart';
import 'package:liquid_glass_widgets/liquid_glass_widgets.dart'
    show GlassScrollEdgeEffect;
import 'mobile_chat_surface.dart';
import 'mobile_chat_content.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import '../../widgets/ecjtu_chat.dart';
import '../../theme/ecjtu_glass.dart';
import '../../widgets/mobile_chrome_button.dart';
import 'package:flutter/cupertino.dart' show CupertinoIcons;
import '../../widgets/ecjtu_page.dart';
import '../../theme/ecjtu_theme.dart';
import 'mobile_chat_timeline.dart';
import 'mobile_contact_browser.dart';
import 'mobile_messages_models.dart';
import 'smart_work_widgets.dart';
import 'mobile_message_controls.dart';

class MobileChatConversation extends StatefulWidget {
  const MobileChatConversation({
    super.key,
    this.sharedHeader = false,
    required this.peer,
    required this.peerName,
    required this.profile,
    required this.historyLoading,
    required this.lines,
    required this.scroll,
    required this.connected,
    required this.sending,
    required this.draft,
    required this.lineContent,
    required this.onBack,
    required this.onProfile,
    required this.onEmoji,
    this.onEmojiSelected,
    required this.onImage,
    required this.onSend,
  });
  final bool sharedHeader;
  final String? peer, peerName;
  final MobilePortalContact? profile;
  final bool historyLoading, connected, sending;
  final List<MobileChatLine> lines;
  final ScrollController scroll;
  final TextEditingController draft;
  final Widget Function(MobileChatLine) lineContent;
  final VoidCallback onBack, onEmoji, onImage, onSend;
  final ValueChanged<String>? onEmojiSelected;
  final ValueChanged<MobilePortalContact> onProfile;
  @override
  State<MobileChatConversation> createState() => _MobileChatConversationState();
}

class _MobileChatConversationState extends State<MobileChatConversation> {
  bool _emojiOpen = false;
  Widget _timelineEdge(BuildContext context, bool mobile, Widget child) {
    if (IosPlatform.usesSystemGlass) return child;
    return GlassScrollEdgeEffect(
      fadeTop: mobile, fadeBottom: false, topFadeHeight: 26,
      fadeColor: EcjtuGlass.of(context).mobileCanvas, child: child,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      return SizedBox(
        height: constraints.hasBoundedHeight ? constraints.maxHeight : 560,
        child: _buildBody(
          context,
          constraints.hasBoundedHeight ? constraints.maxHeight : 560,
        ),
      );
    },
  );

  Widget _buildBody(BuildContext context, double availableHeight) {
    if (widget.peer == null) {
      return MobileChatSurface(
        child: SizedBox(
          height: double.infinity,
          child: Center(
            child: Text('选择联系人，开始聊天', style: TextStyle(fontSize: 16)),
          ),
        ),
      );
    }
    final colors = Theme.of(context).colorScheme;
    final mobile = EcjtuMetrics.phoneLayout(context);
    final rows = ((availableHeight - 180) / 38).floor().clamp(1, 3);
    return ColoredBox(
      color: EcjtuMetrics.phoneLayout(context)
          ? EcjtuGlass.of(context).mobileCanvas
          : Colors.transparent,
      child: MobileChatSurface(
        child: Padding(
          key: const ValueKey('chat-conversation-insets'),
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!widget.sharedHeader) ...[
                if (mobile)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(21, 14.5, 21, 0),
                    child: Row(
                      children: [
                        Tooltip(
                          message: '返回聊天',
                          child: MobileChromeButton(
                            onTap: widget.onBack,
                            icon: Icon(
                              CupertinoIcons.chevron_left,
                              size: 21,
                              color: MobileChromeButton.ink(context),
                            ),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            widget.peerName ?? '',
                            textAlign: TextAlign.center,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (widget.profile case final person?)
                          Tooltip(
                            message: '个人名片',
                            child: MobileChromeButton(
                              onTap: () => widget.onProfile(person),
                              icon: Icon(
                                CupertinoIcons.person_crop_circle,
                                size: 22,
                                color: MobileChromeButton.ink(context),
                              ),
                            ),
                          )
                        else
                          const SizedBox.square(dimension: 44),
                      ],
                    ),
                  )
                else
                  EcjtuChatHeader(
                    title: Text(widget.peerName ?? ''),
                    actions: [
                      SizedBox(
                        width: EcjtuMetrics.phoneLayout(context) ? 112 : 150,
                        child: widget.historyLoading
                            ? const SmartWorkLoadingText(
                                message: '正在读取聊天记录',
                                maxLines: 1,
                              )
                            : const SizedBox.shrink(),
                      ),
                      EcjtuBackAction(label: '返回聊天', onPressed: widget.onBack),
                      IconButton(
                        tooltip: '个人名片',
                        color: colors.primary,
                        icon: const Icon(Icons.badge_outlined),
                        onPressed: widget.profile == null
                            ? null
                            : () => widget.onProfile(widget.profile!),
                      ),
                    ],
                  ),
                if (!mobile)
                  SizedBox(height: EcjtuMetrics.pageHeaderGapFor(context)),
              ],
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _timelineEdge(context, mobile, EcjtuChatTimeline(
                        scrollCacheExtent: const ScrollCacheExtent.pixels(0),
                        plain: mobile,
                        padding: mobile
                            ? const EdgeInsets.fromLTRB(16, 26, 16, 8)
                            : const EdgeInsets.all(10),
                        listKey: ValueKey(widget.peer),
                        controller: widget.scroll,
                        itemCount: widget.lines.length,
                        itemBuilder: (context, reverseIndex) {
                          final index = widget.lines.length - 1 - reverseIndex;
                          final line = widget.lines[index];
                          final date = DateTime.fromMillisecondsSinceEpoch(
                            line.timestamp,
                          );
                          final person = line.mine ? null : widget.profile;
                          return Column(
                            children: [
                              if (line.timestamp > 0 &&
                                  (index == 0 ||
                                      line.timestamp -
                                              widget
                                                  .lines[index - 1]
                                                  .timestamp >
                                          300000))
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 10,
                                  ),
                                  child: Text(
                                    '${date.month}/${date.day} ${date.hour.toString().padLeft(2, '0')}:${date.minute.toString().padLeft(2, '0')}',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(fontSize: 14),
                                  ),
                                ),
                              EcjtuChatBubble(
                                mine: line.mine,
                                media: line.type == 'img',
                                avatar: person == null
                                    ? null
                                    : InkWell(
                                        onTap: () => widget.onProfile(person),
                                        child: MobileContactAvatar(
                                          contact: person,
                                          size: 32,
                                        ),
                                      ),
                                footer: line.state.isEmpty
                                    ? null
                                    : Text(
                                        line.errorReason.isEmpty
                                            ? line.state
                                            : '${line.state} · ${line.errorReason}',
                                        style: Theme.of(context)
                                            .textTheme
                                            .labelSmall
                                            ?.copyWith(
                                              fontSize: 14,
                                              color:
                                                  line.state == '发送失败' ||
                                                      line.state == '未确认'
                                                  ? colors.error
                                                  : null,
                                            ),
                                      ),
                                child: widget.lineContent(line),
                              ),
                              const SizedBox(height: 10),
                            ],
                          );
                        },
                      )),
                    if (mobile && widget.historyLoading && widget.lines.isEmpty)
                      const Center(
                        child: SmartWorkLoadingText(
                          message: '正在读取聊天记录',
                          maxLines: 1,
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: mobile
                    ? EdgeInsets.fromLTRB(
                        16,
                        0,
                        16,
                        12 + MediaQuery.paddingOf(context).bottom,
                      )
                    : EdgeInsets.zero,
                child: EcjtuChatComposer(
                  controller: widget.draft,
                  onSubmit: widget.connected && !widget.sending
                      ? widget.onSend
                      : null,
                  accessory: _emojiOpen
                      ? Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: SizedBox(
                            height: rows * 38.0 - 2,
                            child: GridView.builder(
                              padding: EdgeInsets.zero,
                              primary: false,
                              gridDelegate:
                                  const SliverGridDelegateWithMaxCrossAxisExtent(
                                    maxCrossAxisExtent: 40,
                                    mainAxisExtent: 36,
                                    mainAxisSpacing: 2,
                                    crossAxisSpacing: 2,
                                  ),
                              itemCount: mobileChatEmojiCodes.length,
                              itemBuilder: (context, index) => IconButton(
                                padding: const EdgeInsets.all(4),
                                onPressed: () {
                                  widget.onEmojiSelected?.call(
                                    mobileChatEmojiCodes[index],
                                  );
                                  setState(() => _emojiOpen = false);
                                },
                                icon: Image.asset(
                                  'assets/chat/emoji/${mobileChatEmojiCodes[index]}.png',
                                  width: 26,
                                  height: 26,
                                ),
                              ),
                            ),
                          ),
                        )
                      : null,
                  leadingActions: [
                    IconButton(
                      tooltip: '表情',
                      onPressed: !widget.connected
                          ? null
                          : () {
                              if (!_emojiOpen) FocusScope.of(context).unfocus();
                              setState(() => _emojiOpen = !_emojiOpen);
                            },
                      icon: const Icon(Icons.emoji_emotions_outlined, size: 22),
                    ),
                    IconButton(
                      tooltip: '图片',
                      onPressed: widget.sending || !widget.connected
                          ? null
                          : widget.onImage,
                      icon: const Icon(Icons.image_outlined, size: 22),
                    ),
                  ],
                  sendAction: MessageAction(
                    icon: Icons.send_outlined,
                    kind: MessageActionStyle.primary,
                    label: widget.sending ? '发送中' : '发送',
                    onPressed: widget.sending || !widget.connected
                        ? null
                        : widget.onSend,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
