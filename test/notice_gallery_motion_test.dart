import 'dart:typed_data';

import 'package:extended_image/extended_image.dart' as ext;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:huazhu/features/workbench/notices_calendar_body.dart';
import 'package:huazhu/widgets/ecjtu_image_gallery.dart';
import 'package:image/image.dart' as img;

void main() {
  final pixels = Uint8List.fromList(
    img.encodePng(
      img.fill(
        img.Image(width: 420, height: 375),
        color: img.ColorRgb8(16, 92, 176),
      ),
    ),
  );

  Future<void> open(WidgetTester t, {bool reduce = false}) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Scaffold()));
    await t.runAsync(() async {
      final context = t.element(find.byType(Scaffold));
      await precacheImage(MemoryImage(pixels), context);
      await precacheImage(
        ResizeImage(MemoryImage(pixels), width: 780),
        context,
      );
    });
    await t.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.android),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: reduce),
          child: child!,
        ),
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 100),
            child: NoticeBody(
              content: List.generate(
                4,
                (i) => '<p><img src="page-$i.png"></p>',
              ).join(),
              baseUrl: Uri.parse('https://example.org/'),
              loadAsset: (_) async => pixels,
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(Hero), findsNWidgets(4));
    await t.tap(find.byType(Hero).first);
    await t.pumpAndSettle();
    expect(find.text('1 / 4'), findsOneWidget);
  }

  testWidgets('return targets the viewed photo and removes pagination early', (
    t,
  ) async {
    await open(t);
    final gallery = find.byType(EcjtuImageGallery);
    final images = t.widget<EcjtuImageGallery>(gallery).images;
    expect(images[1].heroTag, isNotNull);
    expect(images[1].heroTag, isNot(images[0].heroTag));
    expect(images.last.heroTag, isNull);
    await t.fling(gallery, const Offset(-310, 0), 980);
    await t.pumpAndSettle();
    expect(find.text('2 / 4'), findsOneWidget);
    final articleImages = find.descendant(
      of: find.byType(NoticeBody),
      matching: find.byType(Visibility),
    );
    final thumbnails = t
        .widgetList<Visibility>(articleImages)
        .where((item) => item.child is ClipRRect);
    expect(thumbnails.map((item) => item.visible), [true, false, true, true]);
    final enabled = find.descendant(
      of: gallery,
      matching: find.byWidgetPredicate(
        (w) => w is HeroMode && w.enabled && w.child is Hero,
      ),
    );
    expect((t.widget<HeroMode>(enabled).child as Hero).tag, images[1].heroTag);
    await t.binding.handlePopRoute();
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    final counter = find.ancestor(
      of: find.text('2 / 4'),
      matching: find.byType(FadeTransition),
    );
    expect(
      t.widgetList<FadeTransition>(counter).any((f) => f.opacity.value == 0),
      isTrue,
    );
    expect(gallery, findsOneWidget);
    await t.pumpAndSettle();
    expect(gallery, findsNothing);
    expect(
      find.descendant(
        of: find.byType(NoticeBody),
        matching: find.byType(Image),
      ),
      findsNWidgets(4),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets(
    'letterbox releases immediately and the image fills its long axis',
    (t) async {
      await open(t);
      final photo = find.byType(ext.ExtendedImageGesture).first;
      final state = t.state<ext.ExtendedImageGestureState>(photo);
      final rect = state.gestureDetails!.destinationRect!;
      expect(rect.width, closeTo(390, .1));
      expect(rect.center, const Offset(195, 422));
      final route = ModalRoute.of(t.element(photo))!;
      await t.tapAt(const Offset(185, 125));
      await t.pump();
      expect(route.isCurrent, isFalse);
      await t.pumpAndSettle();
      expect(find.byType(EcjtuImageGallery), findsNothing);
    },
  );

  testWidgets(
    'drag cancellation restores the counter, completed drag restores the article',
    (t) async {
      await open(t);
      final gallery = find.byType(EcjtuImageGallery);
      final slide = t.state<ext.ExtendedImageSlidePageState>(
        find.byType(ext.ExtendedImageSlidePage),
      );
      double counterOpacity() => t
          .widgetList<Opacity>(
            find.ancestor(
              of: find.text('1 / 4'),
              matching: find.byType(Opacity),
            ),
          )
          .map((w) => w.opacity)
          .reduce((a, b) => a * b);
      Future<void> swipe(int steps) async {
        final drag = await t.startGesture(t.getCenter(gallery));
        for (var i = 0; i < steps; i++) {
          await drag.moveBy(const Offset(0, 26));
          await t.pump(const Duration(milliseconds: 16));
        }
        expect(slide.offset.dy, greaterThan(0));
        expect(counterOpacity(), steps > 4 ? isZero : lessThan(1.0));
        await drag.up();
      }

      await swipe(4);
      await t.pumpAndSettle();
      expect(find.text('1 / 4'), findsOneWidget);
      expect(counterOpacity(), 1.0);
      await swipe(12);
      await t.pumpAndSettle();
      expect(gallery, findsNothing);
      expect(find.byType(Hero), findsNWidgets(4));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'tapping a photo with an offscreen origin closes without jumping to the original',
    (t) async {
      await open(t);
      final gallery = find.byType(EcjtuImageGallery);
      for (var page = 2; page <= 4; page++) {
        await t.fling(gallery, const Offset(-310, 0), 980);
        await t.pumpAndSettle();
        expect(find.text('$page / 4'), findsOneWidget);
      }
      await t.tap(gallery);
      await t.pump(const Duration(milliseconds: 350));
      await t.pumpAndSettle();
      expect(gallery, findsNothing);
      expect(
        find.descendant(
          of: find.byType(NoticeBody),
          matching: find.byType(Image),
        ),
        findsNWidgets(4),
      );
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'double tap zoom and long press actions stay inside the gallery',
    (t) async {
      await open(t);
      final gallery = find.byType(EcjtuImageGallery);
      await t.tap(gallery);
      await t.pump(const Duration(milliseconds: 100));
      await t.tap(gallery);
      await t.pumpAndSettle();
      expect(gallery, findsOneWidget);
      final gesture = t.state<ext.ExtendedImageGestureState>(
        find.byType(ext.ExtendedImageGesture).first,
      );
      expect(gesture.gestureDetails?.totalScale, greaterThan(1.0));
      await t.longPress(gallery);
      await t.pumpAndSettle();
      expect(find.text('保存图片'), findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(gallery, findsOneWidget);
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(gallery, findsNothing);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('reduced motion supports repeated opens without missing images', (
    t,
  ) async {
    await open(t, reduce: true);
    for (var i = 0; i < 2; i++) {
      if (i == 1) {
        await t.tap(find.byType(Hero).first);
        await t.pumpAndSettle();
      }
      await t.binding.handlePopRoute();
      await t.pumpAndSettle();
      expect(find.byType(EcjtuImageGallery), findsNothing);
      expect(find.byType(Hero), findsNWidgets(4));
    }
    expect(t.takeException(), isNull);
  });
}
