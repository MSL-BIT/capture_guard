import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A widget rendered to a PNG.
class RenderedPlaceholder {
  const RenderedPlaceholder(this.png, this.pixelRatio);

  final Uint8List png;
  final double pixelRatio;
}

/// Captures what [placeholder] would inherit at [context], so that it can be
/// rendered later outside of the app's widget tree.
///
/// Inherited themes, text direction and localizations are carried over. Other
/// inherited widgets (providers, for example) are not.
Widget wrapPlaceholder(
  Widget placeholder, {
  required BuildContext? context,
  required Color backgroundColor,
}) {
  final foreground = backgroundColor.computeLuminance() > 0.5
      ? const Color(0xFF000000)
      : const Color(0xFFFFFFFF);

  Widget result = DefaultTextStyle(
    style: TextStyle(
      color: foreground,
      fontSize: 17,
      decoration: TextDecoration.none,
    ),
    textAlign: TextAlign.center,
    child: placeholder,
  );
  if (context != null) {
    result = InheritedTheme.captureAll(context, result);
  }
  result = Directionality(
    textDirection:
        (context == null ? null : Directionality.maybeOf(context)) ??
        TextDirection.ltr,
    child: result,
  );
  final localizations = context?.findAncestorWidgetOfExactType<Localizations>();
  if (localizations != null) {
    result = Localizations(
      locale: localizations.locale,
      delegates: localizations.delegates,
      child: result,
    );
  }
  return result;
}

/// Renders [child] at the full size of [view] without showing it on screen.
///
/// Waits up to [imageTimeout] for images used by [child] to load.
Future<RenderedPlaceholder> renderPlaceholder({
  required Widget child,
  required ui.FlutterView view,
  required Color backgroundColor,
  Duration imageTimeout = const Duration(seconds: 5),
}) async {
  final pixelRatio = view.devicePixelRatio;
  final boundary = RenderRepaintBoundary();
  final renderView = RenderView(
    view: view,
    configuration: ViewConfiguration.fromView(view),
    child: boundary,
  );
  final pipelineOwner = PipelineOwner()..rootNode = renderView;
  renderView.prepareInitialFrame();

  var buildScheduled = false;
  final focusManager = FocusManager();
  final buildOwner = BuildOwner(
    focusManager: focusManager,
    onBuildScheduled: () => buildScheduled = true,
  );

  final root = RenderObjectToWidgetAdapter<RenderBox>(
    container: boundary,
    child: MediaQuery(
      data: MediaQueryData.fromView(view).copyWith(disableAnimations: true),
      child: ColoredBox(color: backgroundColor, child: child),
    ),
  ).attachToRenderTree(buildOwner);

  void pump() {
    buildScheduled = false;
    buildOwner.buildScope(root);
    pipelineOwner
      ..flushLayout()
      ..flushCompositingBits()
      ..flushPaint();
    buildOwner.finalizeTree();
  }

  try {
    pump();

    // Localizations and images load asynchronously and may reveal more of the
    // tree once they are there, so repeat until nothing new shows up.
    final deadline = DateTime.now().add(imageTimeout);
    final seen = <ImageProvider>{};
    while (DateTime.now().isBefore(deadline)) {
      final loading = _collectImages(root, seen);
      if (loading.isNotEmpty) {
        await Future.wait(
          loading,
        ).timeout(deadline.difference(DateTime.now()), onTimeout: () => []);
      } else {
        await Future<void>.delayed(Duration.zero);
        if (!buildScheduled) break;
      }
      pump();
    }

    final image = await boundary.toImage(pixelRatio: pixelRatio);
    try {
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      if (bytes == null) {
        throw StateError('The placeholder could not be encoded as PNG.');
      }
      return RenderedPlaceholder(bytes.buffer.asUint8List(), pixelRatio);
    } finally {
      image.dispose();
    }
  } finally {
    // Unmount the widgets so that their states are disposed.
    RenderObjectToWidgetAdapter<RenderBox>(
      container: boundary,
    ).attachToRenderTree(buildOwner, root);
    buildOwner
      ..buildScope(root)
      ..finalizeTree();
    pipelineOwner.rootNode = null;
    renderView.dispose();
    boundary.dispose();
    pipelineOwner.dispose();
    focusManager.dispose();
  }
}

/// Starts loading every image below [root] that is not in [seen] yet.
List<Future<void>> _collectImages(Element root, Set<ImageProvider> seen) {
  final loading = <Future<void>>[];

  void visit(Element element) {
    final provider = switch (element.widget) {
      Image(:final image) => image,
      DecoratedBox(decoration: BoxDecoration(:final image?)) => image.image,
      DecoratedBox(decoration: ShapeDecoration(:final image?)) => image.image,
      _ => null,
    };
    if (provider != null && seen.add(provider)) {
      loading.add(
        // A broken image must not prevent the rest from being rendered.
        precacheImage(provider, element, onError: (_, _) {}),
      );
    }
    element.visitChildren(visit);
  }

  root.visitChildren(visit);
  return loading;
}
