import 'package:flutter/material.dart';
import '../app/remote_features.dart';
import 'ecjtu_page.dart';

class FeatureUnavailable extends StatelessWidget {
  const FeatureUnavailable(
    this.feature, {
    super.key,
    this.back,
    this.backLabel = '返回',
    this.inline = false,
  });
  final RemoteFeature feature;
  final VoidCallback? back;
  final String backLabel;
  final bool inline;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: RemoteFeatures.current,
    builder: (context, _) => _buildMessage(context),
  );

  Widget _buildMessage(BuildContext context) {
    final service = RemoteFeatures.current.status(feature);
    final message = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
      child: Semantics(
        liveRegion: true,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (service != null && service.state.blocking) ...[
              Icon(
                service.state == ServiceState.maintenance
                    ? Icons.build_outlined
                    : Icons.cloud_off_outlined,
                semanticLabel: service.state.label,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
                size: 28,
              ),
              const SizedBox(height: 12),
            ],
            Text(
              RemoteFeatures.current.description(feature),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    );
    if (inline) return Center(child: SingleChildScrollView(child: message));
    return EcjtuPageColumn(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EcjtuSectionTitle(
            feature.label,
            action: back == null
                ? null
                : EcjtuBackAction(label: backLabel, onPressed: back!),
          ),
          message,
        ],
      ),
    );
  }
}

class FeatureAdvisory extends StatelessWidget {
  const FeatureAdvisory(
    this.feature, {
    super.key,
    this.bounded = false,
    this.related = const [],
  });
  final RemoteFeature feature;
  final bool bounded;
  final List<RemoteFeature> related;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: RemoteFeatures.current,
    builder: (context, _) {
      final remote = RemoteFeatures.current;
      if (!remote.allows(feature)) return const SizedBox.shrink();
      final items = <String, ServiceNotice>{};
      for (final scope in [feature, ...related]) {
        if (!remote.allows(scope)) continue;
        final service = remote.status(scope);
        if (service != null) items[service.message] = service;
        final note = remote.note(scope);
        if (note != null) {
          items.putIfAbsent(
            note,
            () => (state: ServiceState.info, message: note),
          );
        }
      }
      if (items.isEmpty) return const SizedBox.shrink();
      final content = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (final item in items.values) _row(context, item)],
      );
      if (!bounded) return content;
      return ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: (MediaQuery.sizeOf(context).height * .18).clamp(
            48.0,
            120.0,
          ),
        ),
        child: SingleChildScrollView(primary: false, child: content),
      );
    },
  );

  Widget _row(BuildContext context, ServiceNotice notice) {
    final scheme = Theme.of(context).colorScheme;
    final (color, icon) = switch (notice.state) {
      ServiceState.info => (scheme.primary, Icons.info_outline_rounded),
      ServiceState.recovered => (
        scheme.brightness == Brightness.dark
            ? const Color(0xFF76D9A8)
            : const Color(0xFF116948),
        Icons.check_circle_outline_rounded,
      ),
      _ => (
        scheme.brightness == Brightness.dark
            ? const Color(0xFFFFCC80)
            : const Color(0xFF935306),
        Icons.warning_amber_rounded,
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Semantics(
        liveRegion: true,
        container: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: color.withValues(
              alpha: scheme.brightness == Brightness.dark ? 0.11 : 0.075,
            ),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  icon,
                  color: color,
                  size: 20,
                  semanticLabel: notice.state.label,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    notice.message,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurface,
                      height: 1.45,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
