import 'package:flutter/widgets.dart';

import 'capture_guard.dart';

/// Protects the app for as long as this widget is mounted.
///
/// The whole app is protected, not just [child]. This includes routes pushed
/// on top, because the screen below them stays mounted.
///
/// The parameters are those of [CaptureGuard.enable]. The placeholders can
/// use the theme, text direction and localizations available at this widget.
/// They are rendered again if those localizations change, or if one is replaced
/// by a widget with another type or key.
class CaptureGuardScope extends StatefulWidget {
  const CaptureGuardScope({
    super.key,
    this.enabled = true,
    this.placeholder,
    this.backgroundColor = const Color(0xFF000000),
    this.appSwitcherPlaceholder,
    this.appSwitcherBackgroundColor,
    this.coverWhenInactive = true,
    this.androidMessage,
    this.onError,
    required this.child,
  });

  /// Whether to protect the app.
  final bool enabled;

  /// What iOS captures show instead of the app.
  final Widget? placeholder;

  /// Painted behind [placeholder].
  final Color backgroundColor;

  /// What the iOS app switcher shows. Defaults to [placeholder].
  final Widget? appSwitcherPlaceholder;

  /// Painted behind [appSwitcherPlaceholder]. Defaults to [backgroundColor].
  ///
  /// On Android 13 or newer, this is the color of the app in the app switcher.
  final Color? appSwitcherBackgroundColor;

  /// Whether to hide the app's content in the iOS app switcher too.
  final bool coverWhenInactive;

  /// Shown in a dialog after a screenshot attempt on Android 14 or newer.
  final String? androidMessage;

  /// Called if the app could not be protected, for example to hide [child].
  ///
  /// If null, the error is reported through [FlutterError.reportError].
  final void Function(Object error)? onError;

  final Widget child;

  @override
  State<CaptureGuardScope> createState() => _CaptureGuardScopeState();
}

class _CaptureGuardScopeState extends State<CaptureGuardScope> {
  GuardRequest? _request;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    Localizations.maybeLocaleOf(context);
    Directionality.maybeOf(context);
    _update();
  }

  @override
  void didUpdateWidget(CaptureGuardScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.enabled != oldWidget.enabled ||
        widget.backgroundColor != oldWidget.backgroundColor ||
        widget.appSwitcherBackgroundColor !=
            oldWidget.appSwitcherBackgroundColor ||
        widget.coverWhenInactive != oldWidget.coverWhenInactive ||
        widget.androidMessage != oldWidget.androidMessage ||
        !_isSame(widget.placeholder, oldWidget.placeholder) ||
        !_isSame(
          widget.appSwitcherPlaceholder,
          oldWidget.appSwitcherPlaceholder,
        )) {
      _update();
    }
  }

  bool _isSame(Widget? a, Widget? b) =>
      identical(a, b) || (a != null && b != null && Widget.canUpdate(a, b));

  void _update() {
    final next = widget.enabled
        ? GuardRequest.capture(
            placeholder: widget.placeholder,
            context: context,
            backgroundColor: widget.backgroundColor,
            appSwitcherPlaceholder: widget.appSwitcherPlaceholder,
            appSwitcherBackgroundColor: widget.appSwitcherBackgroundColor,
            coverWhenInactive: widget.coverWhenInactive,
            androidMessage: widget.androidMessage,
          )
        : null;
    final previous = _request;
    _request = next;
    if (previous == null && next == null) return;
    _report(GuardController.instance.replace(previous, next));
  }

  Future<void> _report(Future<void> change) async {
    try {
      await change;
    } catch (error, stack) {
      final onError = mounted ? widget.onError : null;
      if (onError != null) {
        onError(error);
      } else {
        FlutterError.reportError(
          FlutterErrorDetails(
            exception: error,
            stack: stack,
            library: 'capture_guard',
            context: ErrorDescription('while protecting the screen'),
          ),
        );
      }
    }
  }

  @override
  void dispose() {
    final previous = _request;
    _request = null;
    if (previous != null) {
      _report(GuardController.instance.replace(previous, null));
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
