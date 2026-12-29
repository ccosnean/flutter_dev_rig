import 'dart:async';

import 'package:flutter/material.dart';

import '../analysis/analysis.dart';
import '../widgets/bar_parts.dart';
import 'filter_sheet.dart';
import 'traffic_controller.dart';
import 'traffic_labels.dart';

/// Floats over the traffic list: search, filters and view.
class TrafficBar extends StatelessWidget {
  const TrafficBar(this.traffic, {super.key});

  final TrafficController traffic;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: traffic,
    builder: (context, _) => MorphingBar(
      child: switch (traffic.barMode) {
        TrafficBarMode.idle => _IdleBar(traffic, key: const ValueKey('idle')),
        TrafficBarMode.search => _SearchBar(
          traffic,
          key: const ValueKey('search'),
        ),
        TrafficBarMode.view => _ViewBar(traffic, key: const ValueKey('view')),
      },
    ),
  );
}

class _IdleBar extends StatelessWidget {
  const _IdleBar(this.traffic, {super.key});

  final TrafficController traffic;

  @override
  Widget build(BuildContext context) {
    final filters = traffic.filterCount;
    return BarSurface(
      radius: 26,
      child: Padding(
        padding: const EdgeInsets.all(4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 2,
          children: [
            _BarButton(
              Icons.search,
              traffic.search.isEmpty ? 'Search' : traffic.search,
              tooltip: 'Search',
              isActive: traffic.search.isNotEmpty,
              onTap: () => traffic.barMode = TrafficBarMode.search,
            ),
            _BarButton(
              Icons.tune,
              filters == 0 ? 'Filter' : 'Filter $filters',
              tooltip: 'Filters',
              isActive: filters > 0,
              onTap: () => showFilterSheet(context, traffic),
            ),
            _BarButton(
              viewIcon(traffic.view),
              viewLabel(traffic.view),
              tooltip: 'Show as',
              isActive: traffic.view != TrafficView.timeline,
              onTap: () => traffic.barMode = TrafficBarMode.view,
            ),
          ],
        ),
      ),
    );
  }
}

/// Tinted, with its value as the label, while it changes the list.
class _BarButton extends StatelessWidget {
  const _BarButton(
    this.icon,
    this.label, {
    required this.tooltip,
    required this.isActive,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = isActive ? scheme.onPrimaryContainer : scheme.onSurface;
    // Three labels don't fit next to each other in large text.
    final showLabel = MediaQuery.textScalerOf(context).scale(1) <= 1.3;
    return Flexible(
      child: Tooltip(
        message: tooltip,
        child: Material(
          color: isActive ? scheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(22),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 44, minWidth: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(icon, size: 20, color: color),
                    if (showLabel) ...[
                      const SizedBox(width: 7),
                      Flexible(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 120),
                          child: Text(
                            label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: color,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Open while the field has focus. The search itself stays after that.
class _SearchBar extends StatefulWidget {
  const _SearchBar(this.traffic, {super.key});

  final TrafficController traffic;

  @override
  State<_SearchBar> createState() => _SearchBarState();
}

class _SearchBarState extends State<_SearchBar> {
  late final _text = TextEditingController(text: widget.traffic.search);
  late var _applied = widget.traffic.search;
  final _focus = FocusNode();
  Timer? _debounce;

  TrafficController get _traffic => widget.traffic;

  @override
  void initState() {
    super.initState();
    // Autofocus would do nothing, because the page already has the focus.
    _focus
      ..addListener(_onFocusChanged)
      ..requestFocus();
    _traffic.addListener(_onTraffic);
  }

  @override
  void dispose() {
    _traffic.removeListener(_onTraffic);
    _debounce?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  /// Empties the field when the search is reset from the list.
  void _onTraffic() {
    if (_applied == _traffic.search) return;
    _debounce?.cancel();
    _applied = _text.text = _traffic.search;
  }

  void _onFocusChanged() {
    if (_focus.hasFocus) return;
    _search();
    _traffic.barMode = TrafficBarMode.idle;
  }

  /// Returns the focus to the page, which has the keyboard shortcuts.
  void _close() =>
      _focus.unfocus(disposition: UnfocusDisposition.previouslyFocusedChild);

  void _search() {
    _debounce?.cancel();
    final term = _text.text.trim();
    if (term == _applied) return;
    _applied = term;
    _traffic.updateFilters(() => _traffic.search = term);
  }

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: const BoxConstraints(maxWidth: 560),
    // Makes the buttons part of the field, or tapping one would unfocus it.
    child: TextFieldTapRegion(
      child: BarSurface(
        radius: 26,
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _text,
                focusNode: _focus,
                autocorrect: false,
                textInputAction: TextInputAction.search,
                onEditingComplete: _close,
                onChanged: (_) {
                  _debounce?.cancel();
                  _debounce = Timer(const Duration(milliseconds: 150), _search);
                },
                decoration: const InputDecoration(
                  hintText: 'URL, method, status…',
                  hintMaxLines: 1,
                  filled: false,
                  border: InputBorder.none,
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: 14),
                  prefixIcon: Icon(Icons.search, size: 20),
                ),
              ),
            ),
            _BodiesToggle(
              isOn: _traffic.searchBodies,
              onTap: () => _traffic.updateFilters(
                () => _traffic.searchBodies = !_traffic.searchBodies,
              ),
            ),
            IconButton(
              tooltip: 'Clear search',
              constraints: barIconConstraints,
              onPressed: () {
                _text.clear();
                _close();
              },
              icon: const Icon(Icons.close, size: 20),
            ),
            const SizedBox(width: 4),
          ],
        ),
      ),
    ),
  );
}

class _BodiesToggle extends StatelessWidget {
  const _BodiesToggle({required this.isOn, required this.onTap});

  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Tooltip(
      message: 'Search in bodies too',
      child: Semantics(
        toggled: isOn,
        child: Material(
          color: isOn ? scheme.primaryContainer : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            canRequestFocus: false,
            onTap: onTap,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  widthFactor: 1,
                  child: Text(
                    'Bodies',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: isOn
                          ? scheme.onPrimaryContainer
                          : scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Stays open to try the views on the list behind it. Scrolling closes it.
class _ViewBar extends StatelessWidget {
  const _ViewBar(this.traffic, {super.key});

  final TrafficController traffic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: BarSurface(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  const SizedBox(width: 8),
                  Text('Show as', style: theme.textTheme.titleSmall),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: traffic.view == TrafficView.timeline
                          ? null
                          : TextButton(
                              style: TextButton.styleFrom(
                                minimumSize: const Size(44, 44),
                              ),
                              onPressed: traffic.hasOpenGroups
                                  ? traffic.closeGroups
                                  : traffic.openGroups,
                              child: Text(
                                traffic.hasOpenGroups
                                    ? 'Collapse all'
                                    : 'Expand all',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close views',
                    constraints: barIconConstraints,
                    onPressed: () => traffic.barMode = TrafficBarMode.idle,
                    icon: const Icon(Icons.close, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Row(
                spacing: 4,
                children: [
                  for (final view in TrafficView.values)
                    Expanded(
                      child: Semantics(
                        selected: view == traffic.view,
                        child: BarAction(
                          viewIcon(view),
                          viewLabel(view),
                          isMain: view == traffic.view,
                          onTap: () => traffic.view = view,
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
