import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

const _titleFade = 10.0;

/// The title bar without the fade below it.
double titleBarHeight(BuildContext context) =>
    math.max(52, MediaQuery.textScalerOf(context).scale(22) * 1.3 + 12);

/// Stays at the top of a page and shrinks a little as it scrolls. Tapping it goes
/// back to the top.
class PinnedTitleBar extends StatelessWidget {
  const PinnedTitleBar(
    this.title, {
    required this.scroll,
    this.actions = const [],
    super.key,
  });

  final String title;
  final ScrollController scroll;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final surface = theme.colorScheme.surface;
    final route = ModalRoute.of(context);
    final isSheet = route is ModalBottomSheetRoute;
    final canGoBack = !isSheet && (route?.impliesAppBarDismissal ?? false);
    return Column(
      children: [
        Material(
          color: surface,
          child: SizedBox(
            height: titleBarHeight(context),
            child: Row(
              children: [
                if (canGoBack)
                  IconButton(
                    tooltip: 'Back',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const BackButtonIcon(),
                  )
                else
                  const SizedBox(width: 16),
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => unawaited(
                      scroll.animateTo(
                        0,
                        duration: const Duration(milliseconds: 300),
                        curve: Curves.easeOutCubic,
                      ),
                    ),
                    child: AnimatedBuilder(
                      animation: scroll,
                      builder: (context, child) => Transform.scale(
                        scale:
                            1 -
                            .2 *
                                (scroll.hasClients ? scroll.offset / 40 : 0)
                                    .clamp(0, 1),
                        alignment: Alignment.centerLeft,
                        child: child,
                      ),
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Semantics(
                          header: true,
                          child: Text(
                            title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                ...actions,
                if (isSheet)
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.of(context).maybePop(),
                    icon: const Icon(Icons.close),
                  ),
                const SizedBox(width: 4),
              ],
            ),
          ),
        ),
        // Rows fade out under the title instead of meeting a line.
        IgnorePointer(
          child: Container(
            height: _titleFade,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [surface, surface.withValues(alpha: 0)],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
