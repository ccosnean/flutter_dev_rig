import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

const _handleHeight = 20.0;

/// Shows [child] as a sheet over the app, which stays visible at the top.
/// Dragging it down by the handle or the title bar closes it.
class DevRigSheet extends StatelessWidget {
  const DevRigSheet({
    required this.position,
    required this.isOpen,
    required this.isPage,
    required this.onOpen,
    required this.onClose,
    required this.child,
    super.key,
  });

  /// 0 is below the screen, 1 is open. Follows the finger during a drag.
  final AnimationController position;

  /// Whether touches go to the sheet, and not to the app behind it.
  final bool isOpen;

  /// Whether a page is in front, rather than a menu or a sheet inside this one,
  /// which can have a handle of its own in the same place.
  final bool Function() isPage;

  /// Moves back up after a short drag.
  final VoidCallback onOpen;
  final VoidCallback onClose;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final scheme = Theme.of(context).colorScheme;
    return IgnorePointer(
      ignoring: !isOpen,
      child: Stack(
        fit: StackFit.expand,
        children: [
          FadeTransition(
            opacity: position,
            child: GestureDetector(
              onTap: onClose,
              child: const ColoredBox(color: Colors.black54),
            ),
          ),
          Padding(
            padding: EdgeInsets.only(top: media.padding.top + 10),
            child: LayoutBuilder(
              builder: (context, constraints) => SlideTransition(
                position: position.drive(
                  Tween(begin: const Offset(0, 1), end: Offset.zero),
                ),
                child: RepaintBoundary(
                  child: Material(
                    color: scheme.surface,
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(20),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Stack(
                      children: [
                        // The pages keep clear of the handle like they do of a
                        // status bar.
                        MediaQuery(
                          data: media.copyWith(
                            padding: media.padding.copyWith(top: _handleHeight),
                          ),
                          child: child,
                        ),
                        _buildHandle(scheme, constraints.maxHeight),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Lies over the title bar. Taps still reach the buttons there.
  Widget _buildHandle(ColorScheme scheme, double sheetHeight) => Positioned(
    top: 0,
    left: 0,
    right: 0,
    height: _handleHeight + kToolbarHeight,
    child: RawGestureDetector(
      behavior: HitTestBehavior.translucent,
      excludeFromSemantics: true,
      gestures: {
        _HandleDrag: GestureRecognizerFactoryWithHandlers<_HandleDrag>(
          _HandleDrag.new,
          (drag) => drag
            ..canStart = ((at) => at.dy < _handleHeight || isPage())
            ..onStart = ((_) => position.stop())
            ..onUpdate = ((details) =>
                position.value -= details.primaryDelta! / sheetHeight)
            ..onEnd = ((details) {
              final velocity = details.primaryVelocity!;
              final closes = velocity.abs() > 700
                  ? velocity > 0
                  : position.value < .7;
              closes ? onClose() : onOpen();
            })
            ..onCancel = onOpen,
        ),
      },
      child: Align(
        alignment: Alignment.topCenter,
        child: Container(
          width: 36,
          height: 5,
          margin: const EdgeInsets.only(top: 8),
          decoration: BoxDecoration(
            color: scheme.onSurfaceVariant.withValues(alpha: .5),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
      ),
    ),
  );
}

class _HandleDrag extends VerticalDragGestureRecognizer {
  bool Function(Offset position)? canStart;

  @override
  bool isPointerAllowed(PointerEvent event) =>
      canStart!(event.localPosition) && super.isPointerAllowed(event);
}
