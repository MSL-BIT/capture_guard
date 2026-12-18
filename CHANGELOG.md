## 1.0.0

* First release on pub.dev. No changes to the API or behavior since 0.0.3.

## 0.0.3

* Android: fix the build in apps that use Android Gradle Plugin 8. The plugin no
  longer brings its own versions of AGP and Kotlin.

## 0.0.2

* Add the MIT license. No code changes.

## 0.0.1

Initial release.

* Block screenshots and screen recordings with `CaptureGuardScope` or
  `CaptureGuard.enable()`.
* iOS: show any widget in captures, and another one in the app switcher.
* Android: show a text after a screenshot (Android 14+) and set the color of the
  app in the app switcher (Android 13+).
