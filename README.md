# capture_guard

Blocks screenshots and screen recordings of a Flutter app. On iOS, captures show
a Flutter widget of your choice instead.

| Without protection | iOS screenshot with protection |
|---|---|
| ![](doc/ios_unprotected.png) | ![](doc/ios_protected.png) |

## Installation

```yaml
dependencies:
  capture_guard:
    git:
      url: https://github.com/MSL-BIT/capture_guard.git
      ref: v0.0.3
```

Requires Flutter 3.44, iOS 15 and Android 7 (API 24) or newer.

On Android, the versions of the Android Gradle Plugin (AGP) and Kotlin come from
your app. Tested with AGP 8.11.1 and Kotlin 2.2.20, and with AGP 9.3.1, with and
without built-in Kotlin.

## Usage

Protect the app while a screen is mounted:

```dart
CaptureGuardScope(
  placeholder: const MyCapturePlaceholder(), // iOS: any widget
  androidMessage: 'Screenshots are disabled.', // Android 14+
  appSwitcherPlaceholder: const Center(child: MyLogo()), // iOS
  appSwitcherBackgroundColor: Colors.white, // iOS and Android 13+
  child: const AccountPage(),
)
```

Or switch it on and off yourself:

```dart
await CaptureGuard.enable(
  context: context, // optional, for theme and localizations
  placeholder: const MyCapturePlaceholder(),
  androidMessage: 'Screenshots are disabled.',
);
await CaptureGuard.disable();
```

`enable` throws a `CaptureGuardException` if the app could not be protected.
`CaptureGuardScope` passes it to `onError`.

## What happens on a capture

| | iOS | Android |
|---|---|---|
| Screenshot | Shows the placeholder | Black, or refused by the system, depending on version and manufacturer |
| Screen recording | Shows the placeholder | Black |
| App switcher | Shows `appSwitcherPlaceholder` | Shows `appSwitcherBackgroundColor` (Android 13+), below the app icon added by the system |
| Message to the user | – | `androidMessage` in a dialog, Android 14+ |

## The placeholders

- `placeholder` is for captures, `appSwitcherPlaceholder` for the app switcher.
  Without the second one, the app switcher shows the first. It also covers the
  app while it is inactive for other reasons, such as Control Center or a
  system dialog. `coverWhenInactive: false` turns this off.
- They are rendered once to still images, and again when the screen size or
  brightness changes. Animations and interaction do not work.
- Images are awaited for up to 5 seconds. Until a placeholder is ready, its
  background color is shown.
- With a context, they can use inherited themes, text direction and localizations.
  Other inherited widgets, such as providers, are not available. Pass values in.
- To replace a placeholder of a mounted `CaptureGuardScope`, give the new one
  another `key`.

## Limits

- **iOS has no public API for this.** The plugin moves the Flutter view into the
  private view that secure text fields draw in, which iOS leaves out of captures.
  Test every new iOS version. `example/ios/RunnerTests` checks the parts this
  relies on.
- The whole Flutter view is protected, not single widgets. A `CaptureGuardScope`
  also stays active below routes that are pushed on top of it.
- Other native windows are not protected: the iOS keyboard, native screens
  presented over Flutter, and other Android activities or dialogs.
- It cannot stop a photo of the screen, or a rooted or jailbroken device.

## Development

```sh
dart run pigeon --input pigeon/messages.dart # after changing the native API
flutter test
```

## License

[MIT](LICENSE)
