import 'package:flutter/material.dart';

/// Shows a popup menu anchored to [anchorContext] using a precomputed
/// [RelativeRect] via [showMenu], avoiding Flutter 3.38's `PopupMenuButton`
/// `LayoutBuilder` `localToGlobal` assertion during route/transition layout.
Future<T?> showAnchoredPopupMenu<T>({
  required BuildContext anchorContext,
  required List<PopupMenuEntry<T>> items,
  Color? color,
  T? initialValue,
}) {
  final renderObject = anchorContext.findRenderObject();
  final overlayObject =
      Overlay.maybeOf(anchorContext)?.context.findRenderObject();

  if (renderObject is! RenderBox ||
      !renderObject.hasSize ||
      overlayObject is! RenderBox ||
      !overlayObject.hasSize) {
    return Future.value(null);
  }

  final topLeft = renderObject.localToGlobal(
    Offset.zero,
    ancestor: overlayObject,
  );
  final bottomRight = renderObject.localToGlobal(
    renderObject.size.bottomRight(Offset.zero),
    ancestor: overlayObject,
  );

  final position = RelativeRect.fromRect(
    Rect.fromPoints(topLeft, bottomRight),
    Offset.zero & overlayObject.size,
  );

  return showMenu<T>(
    context: anchorContext,
    position: position,
    items: items,
    color: color,
    initialValue: initialValue,
  );
}
