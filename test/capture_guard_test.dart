import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:capture_guard/capture_guard.dart';
import 'package:capture_guard/src/messages.g.dart';
import 'package:capture_guard/src/capture_guard.dart' show GuardController;

const red = Color(0xFFFF0000);
const blue = Color(0xFF0000FF);

class FakeApi extends Fake implements CaptureGuardHostApi {
  final calls = <String>[];
  Uint8List? png;
  Uint8List? appSwitcherPng;
  int? appSwitcherColor;
  String? message;
  PlatformException? error;

  @override
  Future<void> enable(
    int backgroundColor,
    int? appSwitcherColor,
    bool coverWhenInactive,
    String? message,
  ) async {
    this.message = message;
    this.appSwitcherColor = appSwitcherColor;
    calls.add('enable ${backgroundColor.toRadixString(16)} $coverWhenInactive');
    if (error case final error?) throw error;
  }

  @override
  Future<void> setPlaceholder(Uint8List? png, double pixelRatio) async {
    calls.add('placeholder ${png == null ? 'none' : 'image'}');
    this.png = png;
  }

  @override
  Future<void> setAppSwitcherPlaceholder(
    Uint8List? png,
    double pixelRatio,
  ) async {
    calls.add('switcher ${png == null ? 'none' : 'image'}');
    appSwitcherPng = png;
  }

  @override
  Future<void> disable() async => calls.add('disable');
}

/// Returns the size and the center pixel of [png].
Future<(Size, Color)> decode(Uint8List png) async {
  final codec = await ui.instantiateImageCodec(png);
  final image = (await codec.getNextFrame()).image;
  final data = (await image.toByteData())!;
  final i = (image.height ~/ 2 * image.width + image.width ~/ 2) * 4;
  final [r, g, b, a] = data.buffer.asUint8List(i, 4);
  return (
    Size(image.width.toDouble(), image.height.toDouble()),
    Color.fromARGB(a, r, g, b),
  );
}

void main() {
  late FakeApi api;

  setUp(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    api = FakeApi();
    GuardController.reset(api: api);
  });

  final ios = TargetPlatformVariant.only(TargetPlatform.iOS);
  final android = TargetPlatformVariant.only(TargetPlatform.android);

  testWidgets('protects first, then sends the rendered widget', (tester) async {
    await tester.runAsync(() async {
      await CaptureGuard.enable(
        placeholder: const ColoredBox(color: red, child: SizedBox.expand()),
      );
      expect(CaptureGuard.isEnabled, isTrue);
      expect(api.calls, [
        'enable ff000000 true',
        'placeholder image',
        'switcher image',
      ]);
      expect(await decode(api.png!), (tester.view.physicalSize, red));

      await CaptureGuard.disable();
      expect(CaptureGuard.isEnabled, isFalse);
      expect(api.calls.last, 'disable');
    });
  }, variant: ios);

  testWidgets('shows the placeholder in the app switcher by default', (
    tester,
  ) async {
    await tester.runAsync(() async {
      await CaptureGuard.enable(
        placeholder: const ColoredBox(color: red, child: SizedBox.expand()),
      );
      expect(api.appSwitcherColor, isNull);
      expect(api.appSwitcherPng, same(api.png));
    });
  }, variant: ios);

  testWidgets('can show something else in the app switcher', (tester) async {
    await tester.runAsync(() async {
      await CaptureGuard.enable(
        placeholder: const ColoredBox(color: red, child: SizedBox.expand()),
        appSwitcherPlaceholder: const SizedBox(),
        appSwitcherBackgroundColor: blue,
      );
      expect(api.appSwitcherColor, blue.toARGB32());
      expect((await decode(api.png!)).$2, red);
      expect((await decode(api.appSwitcherPng!)).$2, blue);
    });
  }, variant: ios);

  testWidgets('works with an app switcher placeholder only', (tester) async {
    await tester.runAsync(() async {
      await CaptureGuard.enable(
        appSwitcherPlaceholder: const ColoredBox(
          color: blue,
          child: SizedBox.expand(),
        ),
      );
      expect(api.png, isNull);
      expect((await decode(api.appSwitcherPng!)).$2, blue);
    });
  }, variant: ios);

  testWidgets('waits for images', (tester) async {
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      Canvas(recorder).drawColor(blue, BlendMode.src);
      final image = await recorder.endRecording().toImage(4, 4);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);

      await CaptureGuard.enable(
        placeholder: SizedBox.expand(
          child: Image.memory(bytes!.buffer.asUint8List(), fit: BoxFit.fill),
        ),
      );
      expect((await decode(api.png!)).$2, blue);
    });
  }, variant: ios);

  testWidgets('survives a broken image', (tester) async {
    await tester.runAsync(() async {
      await CaptureGuard.enable(
        backgroundColor: blue,
        placeholder: Image.memory(
          Uint8List.fromList([1, 2, 3]),
          errorBuilder: (_, _, _) => const SizedBox(),
        ),
      );
      expect((await decode(api.png!)).$2, blue);
    });
  }, variant: ios);

  testWidgets('uses inherited values of the context', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.rtl,
        child: IconTheme(
          data: const IconThemeData(color: red),
          child: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    TextDirection? direction;
    Color? color;
    await tester.runAsync(
      () => CaptureGuard.enable(
        context: context,
        placeholder: Builder(
          builder: (c) {
            direction = Directionality.of(c);
            color = IconTheme.of(c).color;
            return const SizedBox();
          },
        ),
      ),
    );
    expect(direction, TextDirection.rtl);
    expect(color, red);
  }, variant: ios);

  testWidgets('does not render the placeholder on Android', (tester) async {
    await tester.runAsync(() async {
      await CaptureGuard.enable(
        placeholder: const SizedBox(),
        androidMessage: 'No screenshots',
      );
      expect(api.calls, ['enable ff000000 true']);
      expect(api.message, 'No screenshots');
    });
  }, variant: android);

  testWidgets('reports a failed protection', (tester) async {
    api.error = PlatformException(code: 'unsupported', message: 'nope');
    await tester.runAsync(() async {
      await expectLater(
        CaptureGuard.enable(),
        throwsA(
          isA<CaptureGuardException>().having(
            (e) => e.code,
            'code',
            'unsupported',
          ),
        ),
      );
      // Later calls still work.
      api.error = null;
      await CaptureGuard.enable();
    });
  }, variant: ios);

  testWidgets('scope protects while it is mounted', (tester) async {
    // Again, so that its futures belong to the fake async zone of this test.
    GuardController.reset(api: api);
    Widget scope({bool enabled = true}) =>
        CaptureGuardScope(enabled: enabled, child: const SizedBox());

    await tester.pumpWidget(scope());
    await tester.pumpAndSettle();
    expect(api.calls, [
      'enable ff000000 true',
      'placeholder none',
      'switcher none',
    ]);

    await tester.pumpWidget(scope(enabled: false));
    await tester.pumpAndSettle();
    expect(api.calls.last, 'disable');

    await tester.pumpWidget(scope());
    await tester.pumpWidget(const SizedBox());
    await tester.pumpAndSettle();
    expect(api.calls.last, 'disable');
    expect(CaptureGuard.isEnabled, isFalse);
  }, variant: ios);

  testWidgets('stays protected until the last scope is gone', (tester) async {
    // Again, so that its futures belong to the fake async zone of this test.
    GuardController.reset(api: api);
    Widget scope(Color color, Widget child) =>
        CaptureGuardScope(backgroundColor: color, child: child);

    await tester.pumpWidget(scope(red, scope(blue, const SizedBox())));
    await tester.pumpAndSettle();
    await tester.pumpWidget(scope(red, const SizedBox()));
    await tester.pumpAndSettle();
    expect(api.calls, [
      'enable ff0000ff true',
      'placeholder none',
      'switcher none',
      'enable ffff0000 true',
      'placeholder none',
      'switcher none',
    ]);
    expect(CaptureGuard.isEnabled, isTrue);
  }, variant: ios);

  testWidgets('scope passes errors to onError', (tester) async {
    // Again, so that its futures belong to the fake async zone of this test.
    GuardController.reset(api: api);
    api.error = PlatformException(code: 'unsupported');
    Object? error;
    await tester.pumpWidget(
      CaptureGuardScope(onError: (e) => error = e, child: const SizedBox()),
    );
    await tester.pumpAndSettle();
    expect(error, isA<CaptureGuardException>());
  }, variant: ios);

  testWidgets('renders again after a rotation', (tester) async {
    addTearDown(tester.view.reset);
    await tester.runAsync(() async {
      await CaptureGuard.enable(placeholder: const SizedBox.expand());
      tester.view.physicalSize = const Size(600, 300);
      await Future<void>.delayed(const Duration(seconds: 1));
      expect((await decode(api.png!)).$1, const Size(600, 300));
      expect((await decode(api.appSwitcherPng!)).$1, const Size(600, 300));
      await CaptureGuard.disable();
    });
  }, variant: ios);
}
