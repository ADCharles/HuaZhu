import 'dart:async';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/web/authenticated_web_page.dart'
    show AuthenticatedWebPage, MobileWebPresentation;
import 'package:huazhu/features/web/browser_page_configuration.dart';
import 'package:huazhu/features/web/web_page_request.dart';
import 'package:huazhu/widgets/ecjtu_mobile_workspace.dart';
import 'package:liquid_glass_widgets/kyant_backdrop.dart' show BackdropSampling;

void main() {
  late MobileWebPresentation presentation;
  late Widget observer;
  setUp(() {
    presentation = MobileWebPresentation();
    observer = Builder(
      builder: (context) {
        presentation.observe(
          context,
          paused: BackdropSampling.pausedOf(context),
        );
        return const SizedBox.shrink();
      },
    );
  });
  tearDown(() => presentation.dispose());

  test('the mobile toolbar and the page share a texture composition pass', () {
    final settings = BrowserPageConfiguration.settings(
      WebPageRequest.browserNavigation(Uri.https('example.org', '/'), ''),
      windows: false,
      mobileViewport: true,
    );
    expect(settings.useHybridComposition, isFalse);
    expect(settings.hardwareAcceleration, isNot(false));
  });

  testWidgets('workbench and first page share one native preparation', (
    t,
  ) async {
    const channel = MethodChannel(
      'com.pichillilorenzo/flutter_inappwebview_manager',
    );
    final messenger = t.binding.defaultBinaryMessenger;
    final requests = <MethodCall>[];
    final result = Completer<int>();
    messenger.setMockMethodCallHandler(channel, (call) {
      requests.add(call);
      return call.method == 'prepareWebViewProvider'
          ? result.future
          : Future.value();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final idle = AuthenticatedWebPage.prepareAndroidProvider();
    final page = AuthenticatedWebPage.prepareAndroidProvider();
    expect(requests.single.method, 'prepareWebViewProvider');
    result.complete(34);
    await Future.wait([idle, page]);
    await AuthenticatedWebPage.prepareAndroidProvider();
    expect(requests.map((call) => call.method), ['prepareWebViewProvider']);
  });

  Widget pane(
    double progress, {
    bool closing = false,
    bool fullScreen = true,
    bool parentMoving = false,
  }) => BackdropSampling(
    paused: parentMoving || (progress > 0 && progress < 1),
    child: EcjtuPaneMotion(
      fullScreen: fullScreen,
      progress: progress,
      closing: closing,
      child: observer,
    ),
  );

  testWidgets('session overlaps entry but the view waits for both', (t) async {
    await t.pumpWidget(pane(.2));
    final session = Completer<void>();
    final events = <String>[];
    final ready = presentation
        .prepareForDisplay(
          current: () => true,
          prepareSession: () {
            events.add('session');
            return session.future;
          },
        )
        .then((_) => events.add('view'));
    expect(events, ['session']);
    session.complete();
    await t.pumpWidget(pane(.5));
    expect(events, ['session']);
    await t.pumpWidget(pane(1));
    await ready;
    expect(events, ['session', 'view']);
  });

  testWidgets('a late session or a public page still waits for motion', (
    t,
  ) async {
    await t.pumpWidget(pane(.5));
    final session = Completer<void>();
    final ready = <String>[];
    final slow = presentation
        .prepareForDisplay(
          current: () => true,
          prepareSession: () => session.future,
        )
        .then((_) => ready.add('slow'));
    final direct = presentation
        .prepareForDisplay(current: () => true)
        .then((_) => ready.add('direct'));
    await t.pump();
    expect(ready, isEmpty);
    await t.pumpWidget(pane(1));
    await direct;
    expect(ready, ['direct']);
    await t.pumpWidget(pane(.6, closing: true));
    session.complete();
    await t.pump();
    expect(ready, ['direct']);
    await t.pumpWidget(pane(1));
    await slow;
    expect(ready, ['direct', 'slow']);
  });

  testWidgets('closing or superseded pages do not begin session work', (
    t,
  ) async {
    await t.pumpWidget(pane(.4, closing: true));
    var current = true;
    final pending = presentation.prepareForDisplay(
      current: () => current,
      prepareSession: () async => fail('started a stale session'),
    );
    current = false;
    await t.pumpWidget(pane(1));
    await pending;
    await presentation.prepareForDisplay(
      current: () => false,
      prepareSession: () async => fail('started a cancelled session'),
    );
  });

  testWidgets('session errors reach the page after the slide', (t) async {
    await t.pumpWidget(pane(.2));
    Object? reported;
    final ready = presentation
        .prepareForDisplay(
          current: () => true,
          prepareSession: () async => throw StateError('session'),
        )
        .catchError((Object error) {
          reported = error;
        });
    await t.pumpWidget(pane(.7));
    expect(reported, isNull);
    await t.pumpWidget(pane(1));
    await ready;
    expect(reported, isA<StateError>());
  });

  testWidgets('first Android view starts after entry including reversals', (
    t,
  ) async {
    await t.pumpWidget(pane(.4));
    final starts = <bool>[];
    final request = presentation.waitUntilSettled().then(starts.add);
    await t.pumpWidget(pane(.25, closing: true));
    await t.pumpWidget(pane(.8));
    expect(starts, isEmpty);
    await t.pumpWidget(pane(1));
    await request;
    expect(starts, [true]);
    await t.pumpWidget(pane(.7, closing: true));
    expect(starts, [true]);
  });

  testWidgets('an exit before preparation finishes cancels the native start', (
    t,
  ) async {
    await t.pumpWidget(pane(.35));
    final starts = <bool>[];
    final request = presentation.waitUntilSettled().then(starts.add);
    await t.pumpWidget(pane(.15, closing: true));
    await t.pumpWidget(pane(0));
    expect(starts, isEmpty);
    await t.pumpWidget(const SizedBox.shrink());
    presentation.dispose();
    await request;
    expect(starts, [false]);
    expect(await presentation.waitUntilSettled(), isFalse);
  });

  testWidgets(
    'a new transition during session preparation blocks the second start check',
    (t) async {
      await t.pumpWidget(pane(1));
      expect(await presentation.waitUntilSettled(), isTrue);
      await t.pumpWidget(pane(.9, closing: true));
      final starts = <bool>[];
      final request = presentation.waitUntilSettled().then(starts.add);
      await t.pumpWidget(pane(1, parentMoving: true));
      expect(starts, isEmpty);
      await t.pumpWidget(pane(1));
      await request;
      expect(starts, [true]);
    },
  );

  testWidgets(
    'a direct jump to the endpoint does not wait for an intermediate frame',
    (t) async {
      await t.pumpWidget(pane(0));
      final ready = presentation.waitUntilSettled();
      await t.pumpWidget(pane(1));
      expect(await ready, isTrue);
    },
  );

  testWidgets('split and standalone pages have no entrance barrier', (t) async {
    await t.pumpWidget(pane(.3, fullScreen: false));
    expect(await presentation.waitUntilSettled(), isTrue);
    await t.pumpWidget(observer);
    expect(await presentation.waitUntilSettled(), isTrue);
  });
}
