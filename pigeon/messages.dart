import 'package:pigeon/pigeon.dart';

// After editing this file, regenerate the bindings with:
//   dart run pigeon --input pigeon/messages.dart

@ConfigurePigeon(
  PigeonOptions(
    dartPackageName: 'capture_guard',
    dartOut: 'lib/src/messages.g.dart',
    kotlinOut:
        'android/src/main/kotlin/dev/captureguard/capture_guard/Messages.g.kt',
    kotlinOptions: KotlinOptions(package: 'dev.captureguard.capture_guard'),
    swiftOut: ['ios/capture_guard/Sources/capture_guard/Messages.g.swift'],
  ),
)
@HostApi()
abstract class CaptureGuardHostApi {
  /// Starts blocking captures. Calling it again updates the options.
  ///
  /// [appSwitcherColor] fills the app switcher. If null, iOS uses
  /// [backgroundColor] and Android keeps the color of the app's theme.
  ///
  /// [message] is shown after a screenshot attempt (Android 14+ only).
  ///
  /// Throws if the protection could not be put in place.
  void enable(
    int backgroundColor,
    int? appSwitcherColor,
    bool coverWhenInactive,
    String? message,
  );

  /// Sets the image shown in captures (iOS only), or removes it.
  void setPlaceholder(Uint8List? png, double pixelRatio);

  /// Sets the image shown in the app switcher (iOS only), or removes it.
  void setAppSwitcherPlaceholder(Uint8List? png, double pixelRatio);

  /// Stops blocking captures and drops the placeholders.
  void disable();
}
