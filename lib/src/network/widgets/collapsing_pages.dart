import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Height of the pinned tabs at normal text size.
double pinnedTabsHeight(BuildContext context) =>
    math.max(48, MediaQuery.textScalerOf(context).scale(14) + 28);

/// Shared between a header and the end of each page. See [SliverPageEnd].
class HeaderMetrics {
  double height = 0;
}

/// What a page of [CollapsingPages] needs to scroll the header with it.
class CollapsingPage {
  const CollapsingPage({
    required this.scroll,
    required this.leading,
    required this.metrics,
  });

  final ScrollController scroll;

  /// The header and pinned tabs. They go before the page's own slivers.
  final List<Widget> leading;
  final HeaderMetrics metrics;
}

/// Swipeable pages under a header that scrolls away and tabs that stay.
///
/// Each page has its own scroll view with the header and tabs in it, so all of
/// it scrolls as one. While swiping, a page moves its header the other way and
/// neighbouring headers line up, which makes them look like a single one that
/// stands still. NestedScrollView would share one, but it can't scroll a single
/// page to a search match without moving the others.
class CollapsingPages extends StatefulWidget {
  const CollapsingPages({
    required this.header,
    required this.labels,
    required this.pageBuilder,
    this.initialPage = 0,
    this.onBack,
    super.key,
  });

  final Widget header;
  final List<String> labels;
  final Widget Function(BuildContext context, int index, CollapsingPage page)
  pageBuilder;
  final int initialPage;

  /// Adds a back button to the tabs once the header is out of sight.
  final VoidCallback? onBack;

  @override
  State<CollapsingPages> createState() => _CollapsingPagesState();
}

class _CollapsingPagesState extends State<CollapsingPages>
    with SingleTickerProviderStateMixin {
  late final _pages = PageController(initialPage: widget.initialPage);
  late final _tabs = TabController(
    length: widget.labels.length,
    initialIndex: widget.initialPage,
    vsync: this,
  );
  final _metrics = HeaderMetrics();
  final _scrolls = <int, ScrollController>{};
  late var _current = widget.initialPage;

  @override
  void dispose() {
    _pages.dispose();
    _tabs.dispose();
    super.dispose();
  }

  double get _currentOffset {
    final scroll = _scrolls[_current];
    return scroll != null && scroll.hasClients ? scroll.offset : 0;
  }

  /// Where a new page starts, so its header lines up with the current one.
  double get _startOffset =>
      _currentOffset.clamp(0, _metrics.height).toDouble();

  /// Lines up the other headers before a swipe shows them. A page keeps its
  /// place unless the header is in view.
  void _alignHeaders() {
    final offset = _currentOffset;
    for (final MapEntry(key: index, value: scroll) in _scrolls.entries) {
      if (index == _current || !scroll.hasClients) continue;
      final target = offset < _metrics.height
          ? math.max(0.0, offset)
          : math.max(scroll.offset, _metrics.height);
      if (target != scroll.offset) scroll.jumpTo(target);
    }
  }

  bool _onSwipe(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) _alignHeaders();
    final page = _pages.page;
    if (page == null) return false;
    // A tapped tab animates the indicator itself.
    if (!_tabs.indexIsChanging) {
      if (notification is ScrollUpdateNotification) {
        if ((page - _tabs.index).abs() > 1) _tabs.index = page.round();
        _tabs.offset = (page - _tabs.index).clamp(-1.0, 1.0);
      } else if (notification is ScrollEndNotification) {
        _tabs.index = page.round();
        _tabs.offset = 0;
      }
    }
    if (notification is ScrollEndNotification) _current = page.round();
    return false;
  }

  void _onTab(int index) {
    if (index == _current) {
      final scroll = _scrolls[index];
      if (scroll == null || !scroll.hasClients) return;
      unawaited(
        scroll.animateTo(
          0,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOutCubic,
        ),
      );
    } else {
      unawaited(
        _pages.animateToPage(
          index,
          duration: _tabs.animationDuration,
          curve: Curves.ease,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      NotificationListener<ScrollNotification>(
        onNotification: _onSwipe,
        child: PageView(
          controller: _pages,
          children: [
            for (var index = 0; index < widget.labels.length; index++)
              _Page(this, index),
          ],
        ),
      );
}

class _Page extends StatefulWidget {
  const _Page(this.owner, this.index);

  final _CollapsingPagesState owner;
  final int index;

  @override
  State<_Page> createState() => _PageState();
}

class _PageState extends State<_Page> with AutomaticKeepAliveClientMixin {
  late final _scroll = ScrollController(
    initialScrollOffset: widget.owner._startOffset,
  );

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    widget.owner._scrolls[widget.index] = _scroll;
  }

  @override
  void dispose() {
    widget.owner._scrolls.remove(widget.index);
    _scroll.dispose();
    super.dispose();
  }

  Widget _still(Widget child) => AnimatedBuilder(
    animation: widget.owner._pages,
    child: child,
    builder: (context, child) {
      final pages = widget.owner._pages;
      final ready = pages.hasClients && pages.position.hasContentDimensions;
      return Transform.translate(
        offset: ready
            ? Offset(
                pages.position.pixels -
                    widget.index * pages.position.viewportDimension,
                0,
              )
            : Offset.zero,
        child: child,
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final owner = widget.owner;
    // The header is drawn outside the page while swiping; the clip is what
    // makes the two halves meet.
    return ClipRect(
      child: owner.widget.pageBuilder(
        context,
        widget.index,
        CollapsingPage(
          scroll: _scroll,
          metrics: owner._metrics,
          leading: [
            SliverToBoxAdapter(
              child: _still(
                _MeasureHeight(
                  metrics: owner._metrics,
                  child: owner.widget.header,
                ),
              ),
            ),
            PinnedHeaderSliver(child: _still(_buildTabs(context))),
          ],
        ),
      ),
    );
  }

  Widget _buildTabs(BuildContext context) {
    final owner = widget.owner;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      child: Container(
        height: pinnedTabsHeight(context),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: scheme.outlineVariant.withValues(alpha: .5),
            ),
          ),
        ),
        child: Row(
          children: [
            if (owner.widget.onBack case final onBack?)
              AnimatedBuilder(
                animation: _scroll,
                child: IconButton(
                  tooltip: 'Back',
                  onPressed: onBack,
                  icon: const BackButtonIcon(),
                ),
                builder: (context, child) {
                  final hidden = owner._metrics.height - 48;
                  final shown = hidden <= 0 || !_scroll.hasClients
                      ? 0.0
                      : ((_scroll.offset - hidden) / 48).clamp(0.0, 1.0);
                  return shown == 0
                      ? const SizedBox.shrink()
                      : ClipRect(
                          child: Align(
                            widthFactor: shown,
                            child: Opacity(opacity: shown, child: child),
                          ),
                        );
                },
              ),
            Expanded(
              child: TabBar(
                controller: owner._tabs,
                onTap: owner._onTab,
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                dividerHeight: 0,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                labelStyle: theme.textTheme.labelLarge,
                unselectedLabelColor: scheme.onSurfaceVariant,
                indicatorSize: TabBarIndicatorSize.tab,
                indicatorPadding: const EdgeInsets.symmetric(vertical: 7),
                splashBorderRadius: BorderRadius.circular(12),
                indicator: BoxDecoration(
                  color: scheme.primaryContainer.withValues(alpha: .6),
                  borderRadius: BorderRadius.circular(12),
                ),
                tabs: [
                  for (final label in owner.widget.labels) Tab(text: label),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MeasureHeight extends SingleChildRenderObjectWidget {
  const _MeasureHeight({required this.metrics, required super.child});

  final HeaderMetrics metrics;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderMeasureHeight(metrics);
}

class _RenderMeasureHeight extends RenderProxyBox {
  _RenderMeasureHeight(this._metrics);

  final HeaderMetrics _metrics;

  @override
  void performLayout() {
    super.performLayout();
    _metrics.height = size.height;
  }
}

/// Ends a page: leaves room for the floating bar, and makes short pages long
/// enough to scroll the header away.
class SliverPageEnd extends LeafRenderObjectWidget {
  const SliverPageEnd({required this.minimum, this.metrics, super.key});

  final double minimum;
  final HeaderMetrics? metrics;

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderSliverPageEnd(minimum, metrics);

  @override
  void updateRenderObject(
    BuildContext context,
    // ignore: library_private_types_in_public_api
    _RenderSliverPageEnd renderObject,
  ) => renderObject.minimum = minimum;
}

class _RenderSliverPageEnd extends RenderSliver {
  _RenderSliverPageEnd(this._minimum, this._metrics);

  double _minimum;
  set minimum(double value) {
    if (value == _minimum) return;
    _minimum = value;
    markNeedsLayout();
  }

  final HeaderMetrics? _metrics;

  @override
  void performLayout() {
    final metrics = _metrics;
    final extent = metrics == null
        ? _minimum
        : math.max(
            _minimum,
            // The header sliver comes first, so its height is already known.
            constraints.viewportMainAxisExtent +
                metrics.height -
                constraints.precedingScrollExtent,
          );
    final paintExtent = calculatePaintOffset(constraints, from: 0, to: extent);
    geometry = SliverGeometry(
      scrollExtent: extent,
      paintExtent: paintExtent,
      maxPaintExtent: extent,
    );
  }
}
