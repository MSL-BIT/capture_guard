import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'messages.g.dart';
import 'placeholder_renderer.dart';

/// Thrown when the screen could not be protected.
class CaptureGuardException implements Exception {
  const CaptureGuardException(this.code, this.message);

  final String code;
  final String? message;

  @override
  String toString() => 'CaptureGuardException($code, $message)';
}

/// Blocks screenshots and screen recordings of the whole app.
///
/// * **iOS**: captures show a custom placeholder instead of the app.
/// * **Android**: captures are black, or refused by the system with its own
///   message, depending on the version and manufacturer. The placeholder is not
///   used, but a text can be shown to the user.
abstract final class CaptureGuard {
  static GuardRequest? _manual;

  /// Whether a protection is currently requested, by [enable] or by a mounted
  /// `CaptureGuardScope`.
  static bool get isEnabled => GuardController.instance.isRequested;

  /// Starts protecting the app until [disable] is called.
  ///
  /// [placeholder] is what iOS captures show. It can be any widget and fills
  /// the screen. It is rendered once to a still image, and again when the
  /// screen size or brightness changes, so animations and interaction do not
  /// work in it. Pass a [context] to let it use the theme, text direction and
  /// localizations found there.
  ///
  /// [backgroundColor] is painted behind the placeholder, or shown alone if
  /// there is none.
  ///
  /// If [coverWhenInactive] is true, iOS also hides the app's content while the
  /// app is inactive, most notably in the app switcher. It then shows
  /// [appSwitcherPlaceholder] on [appSwitcherBackgroundColor], which default to
  /// [placeholder] and [backgroundColor].
  ///
  /// Android always hides the content in the app switcher. It cannot show a
  /// widget there, only [appSwitcherBackgroundColor], on Android 13 or newer.
  ///
  /// [androidMessage] is shown in a dialog after the user took a screenshot on
  /// Android 14 or newer. It is not part of the captured image.
  ///
  /// The future completes once the app is protected and the placeholder is
  /// ready. Throws a [CaptureGuardException] if the protection failed.
  static Future<void> enable({
    Widget? placeholder,
    BuildContext? context,
    Color backgroundColor = const Color(0xFF000000),
    Widget? appSwitcherPlaceholder,
    Color? appSwitcherBackgroundColor,
    bool coverWhenInactive = true,
    String? androidMessage,
  }) {
    final request = GuardRequest.capture(
      placeholder: placeholder,
      context: context,
      backgroundColor: backgroundColor,
      appSwitcherPlaceholder: appSwitcherPlaceholder,
      appSwitcherBackgroundColor: appSwitcherBackgroundColor,
      coverWhenInactive: coverWhenInactive,
      androidMessage: androidMessage,
    );
    final previous = _manual;
    _manual = request;
    return GuardController.instance.replace(previous, request);
  }

  /// Ends the protection started by [enable].
  ///
  /// The app stays protected while a `CaptureGuardScope` is mounted.
  static Future<void> disable() {
    final previous = _manual;
    _manual = null;
    return GuardController.instance.replace(previous, null);
  }
}

/// One party asking for protection.
class GuardRequest {
  GuardRequest._({
    required this.content,
    required this.view,
    required this.backgroundColor,
    required this.appSwitcherContent,
    required this.appSwitcherBackgroundColor,
    required this.coverWhenInactive,
    required this.androidMessage,
  });

  factory GuardRequest.capture({
    required Widget? placeholder,
    required BuildContext? context,
    required Color backgroundColor,
    required Widget? appSwitcherPlaceholder,
    required Color? appSwitcherBackgroundColor,
    required bool coverWhenInactive,
    required String? androidMessage,
  }) {
    Widget? wrap(Widget? child, Color color) => child == null
        ? null
        : wrapPlaceholder(child, context: context, backgroundColor: color);

    final content = wrap(placeholder, backgroundColor);
    return GuardRequest._(
      content: content,
      // Share the content if it is the same, so that it is rendered only once.
      appSwitcherContent:
          appSwitcherPlaceholder == null && appSwitcherBackgroundColor == null
          ? content
          : wrap(
              appSwitcherPlaceholder ?? placeholder,
              appSwitcherBackgroundColor ?? backgroundColor,
            ),
      appSwitcherBackgroundColor: appSwitcherBackgroundColor,
      view: context == null ? null : View.maybeOf(context),
      backgroundColor: backgroundColor,
      coverWhenInactive: coverWhenInactive,
      androidMessage: androidMessage,
    );
  }

  /// What captures show.
  final Widget? content;

  /// What the app switcher shows; identical to [content] if it is the same.
  final Widget? appSwitcherContent;
  final ui.FlutterView? view;
  final Color backgroundColor;
  final Color? appSwitcherBackgroundColor;
  final bool coverWhenInactive;
  final String? androidMessage;
}

/// Keeps the native side in line with the current requests.
///
/// The most recent request decides what is shown.
class GuardController with WidgetsBindingObserver {
  GuardController._();

  static GuardController instance = GuardController._();

  @visibleForTesting
  static void reset({CaptureGuardHostApi? api}) {
    WidgetsBinding.instance.removeObserver(instance);
    instance = GuardController._();
    if (api != null) instance._api = api;
    CaptureGuard._manual = null;
  }

  CaptureGuardHostApi _api = CaptureGuardHostApi();
  final _requests = <GuardRequest>[];
  Future<void> _queue = Future.value();
  Timer? _refreshTimer;
  (Size, Brightness)? _renderedFor;

  /// The request that the native side was last set up for.
  GuardRequest? _applied;

  bool get isRequested => _requests.isNotEmpty;

  bool get _usesPlaceholder => defaultTargetPlatform == TargetPlatform.iOS;

  /// Swaps [previous] for [next]; either can be null to add or remove one.
  ///
  /// [next] takes over the position of [previous], so that updating a request
  /// does not bring it to the front.
  Future<void> replace(GuardRequest? previous, GuardRequest? next) {
    final index = previous == null ? -1 : _requests.indexOf(previous);
    if (index >= 0) {
      _requests.removeAt(index);
      if (next != null) _requests.insert(index, next);
    } else if (next != null) {
      _requests.add(next);
    }
    return _enqueue(_apply);
  }

  /// Runs native calls one after the other, so that they cannot overtake.
  Future<void> _enqueue(Future<void> Function() action) {
    final result = _queue.then((_) => action());
    _queue = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<void> _apply() async {
    final binding = WidgetsFlutterBinding.ensureInitialized();
    final request = _requests.lastOrNull;
    if (request != null && request == _applied) return;
    _applied = null;
    binding.removeObserver(this);
    try {
      if (request == null) {
        _refreshTimer?.cancel();
        _renderedFor = null;
        await _api.disable();
        return;
      }
      binding.addObserver(this);
      // Protect first: rendering the placeholder may take a moment.
      await _api.enable(
        request.backgroundColor.toARGB32(),
        request.appSwitcherBackgroundColor?.toARGB32(),
        request.coverWhenInactive,
        request.androidMessage,
      );
    } on PlatformException catch (e) {
      throw CaptureGuardException(e.code, e.message);
    }
    _applied = request;
    await _updatePlaceholders(request);
  }

  Future<void> _updatePlaceholders(GuardRequest request) async {
    if (!_usesPlaceholder) return;
    _renderedFor = _environmentOf(_viewFor(request));

    final placeholder = await _render(
      request,
      request.content,
      request.backgroundColor,
    );
    // Skip it if another request is about to be applied anyway.
    if (_requests.lastOrNull != request) return;
    await _api.setPlaceholder(placeholder?.png, placeholder?.pixelRatio ?? 1);

    final appSwitcher = identical(request.appSwitcherContent, request.content)
        ? placeholder
        : await _render(
            request,
            request.appSwitcherContent,
            request.appSwitcherBackgroundColor ?? request.backgroundColor,
          );
    if (_requests.lastOrNull != request) return;
    await _api.setAppSwitcherPlaceholder(
      appSwitcher?.png,
      appSwitcher?.pixelRatio ?? 1,
    );
  }

  /// Returns null if there is nothing to render or if it failed.
  Future<RenderedPlaceholder?> _render(
    GuardRequest request,
    Widget? content,
    Color backgroundColor,
  ) async {
    if (content == null) return null;
    try {
      return await renderPlaceholder(
        child: content,
        view: _viewFor(request),
        backgroundColor: backgroundColor,
      );
    } catch (error, stack) {
      // The app is still protected, only with a plain background.
      FlutterError.reportError(
        FlutterErrorDetails(
          exception: error,
          stack: stack,
          library: 'capture_guard',
          context: ErrorDescription('while rendering a placeholder'),
        ),
      );
      return null;
    }
  }

  ui.FlutterView _viewFor(GuardRequest request) {
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    return request.view ?? dispatcher.implicitView ?? dispatcher.views.first;
  }

  (Size, Brightness) _environmentOf(ui.FlutterView view) =>
      (view.physicalSize, view.platformDispatcher.platformBrightness);

  @override
  void didChangeMetrics() => _scheduleRefresh();

  @override
  void didChangePlatformBrightness() => _scheduleRefresh();

  /// Renders the placeholder again after a rotation, resize or theme change.
  void _scheduleRefresh() {
    _refreshTimer?.cancel();
    if (!_usesPlaceholder) return;
    _refreshTimer = Timer(const Duration(milliseconds: 200), () {
      unawaited(
        _enqueue(() async {
          final request = _requests.lastOrNull;
          if (request == null) return;
          if (_environmentOf(_viewFor(request)) == _renderedFor) return;
          await _updatePlaceholders(request);
        }),
      );
    });
  }
}
