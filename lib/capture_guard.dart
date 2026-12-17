/// Blocks screenshots and screen recordings of a Flutter app.
///
/// See [CaptureGuard] for the imperative API and [CaptureGuardScope] for
/// protecting a screen for as long as it is mounted.
library;

export 'src/capture_guard.dart' show CaptureGuard, CaptureGuardException;
export 'src/capture_guard_scope.dart' show CaptureGuardScope;
