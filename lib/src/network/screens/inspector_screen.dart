import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../analysis/analysis.dart';
import '../design/inspector_style.dart';
import '../widgets/copy_action.dart';
import 'request_details.dart';

/// Embeddable inspector route. The caller owns and closes [session].
class NetworkInspectorScreen extends StatefulWidget {
  const NetworkInspectorScreen({
    required this.session,
    this.actions = const [],
    this.endpointRules = const [],
    super.key,
  });
  final NetworkSession session;
  final List<Widget> actions;
  final List<EndpointRule> endpointRules;
  @override
  State<NetworkInspectorScreen> createState() => _NetworkInspectorScreenState();
}

class _NetworkInspectorScreenState extends State<NetworkInspectorScreen> {
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  StreamSubscription<void>? _subscription;
  Timer? _debounce;
  var _records = <CapturedOperation>[];
  var _visible = <CapturedOperation>[];
  String? _selected;
  var _status = StatusFilter.all;
  String? _method;
  String? _host;
  var _slow = false;
  var _slowMilliseconds = 500;
  var _bodySearch = false;
  var _view = TrafficView.chronology;
  var _listWidth = 410.0;
  var _searchTerm = '';
  @override
  void initState() {
    super.initState();
    _attach();
  }

  void _attach() {
    _records = widget.session.records;
    _filter();
    _subscription = widget.session.changes.listen(
      (_) {
        if (mounted) {
          setState(() {
            _records = widget.session.records;
            _filter();
          });
        }
      },
      onDone: () {
        if (mounted) {
          setState(() {
            _records = widget.session.records;
            _filter();
          });
        }
      },
    );
  }

  @override
  void didUpdateWidget(NetworkInspectorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session != widget.session) {
      unawaited(_subscription?.cancel());
      _selected = null;
      _attach();
    }
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    _debounce?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  void _filter() {
    _visible = TrafficQuery(
      search: _searchTerm,
      status: _status,
      method: _method,
      host: _host,
      minimumElapsed: _slow ? Duration(milliseconds: _slowMilliseconds) : null,
      searchBodies: _bodySearch,
    ).apply(_records);
    if (_selected != null &&
        !_records.any((record) => record.id == _selected)) {
      _selected = null;
    }
  }

  void _change(VoidCallback action) => setState(() {
    action();
    _filter();
  });
  void _searchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 150), () {
      if (mounted) _change(() => _searchTerm = value);
    });
  }

  void _move(int delta) {
    if (_visible.isEmpty) return;
    final index = _visible.indexWhere((record) => record.id == _selected);
    setState(
      () => _selected =
          _visible[(index + delta).clamp(0, _visible.length - 1)].id,
    );
  }

  void _open(CapturedOperation record, bool wide) {
    setState(() => _selected = record.id);
    if (!wide) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _DetailRoute(
            session: widget.session,
            id: record.id,
            policy: widget.session.sanitizer.policy,
          ),
        ),
      );
    }
  }

  Future<void> _export() async {
    final text = exportRecording(
      widget.session.snapshot(),
      policy: widget.session.sanitizer.policy,
    );
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          widget.session.sanitizer.policy.enabled
              ? 'Export sanitized session'
              : 'Export session',
        ),
        content: SizedBox(
          width: 640,
          height: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_records.length} records · ${(text.length / 1024).toStringAsFixed(1)} KiB JSON',
              ),
              const SizedBox(height: 12),
              Text(
                widget.session.sanitizer.policy.enabled
                    ? 'Credential fields are redacted. Review other personal or business data before sharing.'
                    : 'Includes captured headers, credentials and body values.',
              ),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  child: SelectableText(
                    text.length > 12000
                        ? '${text.substring(0, 12000)}\n…preview shortened; Copy JSON includes all retained records.'
                        : text,
                    style: inspectorMono,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () =>
                copyInspectorText(context, text, label: 'Session JSON copied'),
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy JSON'),
          ),
        ],
      ),
    );
  }

  Future<void> _filters() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          void change(VoidCallback action) {
            _change(action);
            update(() {});
          }

          final methods = {
            ?_method,
            ..._records.map((record) => record.request.method),
          }.toList()..sort();
          final hosts = {
            ?_host,
            ..._records.map((record) => record.request.uri.host),
          }.toList()..sort();
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Filter traffic',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Close filters',
                        onPressed: () => Navigator.pop(context),
                        icon: const Icon(Icons.close),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),
                  DropdownButtonFormField<String>(
                    initialValue: _method,
                    decoration: const InputDecoration(labelText: 'Method'),
                    items: [
                      const DropdownMenuItem<String>(
                        child: Text('All methods'),
                      ),
                      for (final method in methods)
                        DropdownMenuItem(value: method, child: Text(method)),
                    ],
                    onChanged: (value) => change(() => _method = value),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _host,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Host'),
                    items: [
                      const DropdownMenuItem<String>(child: Text('All hosts')),
                      for (final host in hosts)
                        DropdownMenuItem(value: host, child: Text(host)),
                    ],
                    onChanged: (value) => change(() => _host = value),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Slow requests'),
                    subtitle: Text(
                      'Completed in $_slowMilliseconds ms or longer',
                    ),
                    value: _slow,
                    onChanged: (value) => change(() => _slow = value),
                  ),
                  if (_slow) ...[
                    DropdownButtonFormField<int>(
                      initialValue: _slowMilliseconds,
                      decoration: const InputDecoration(
                        labelText: 'Minimum duration',
                      ),
                      items: [
                        for (final milliseconds in [
                          100,
                          250,
                          500,
                          1000,
                          2000,
                          5000,
                          10000,
                        ])
                          DropdownMenuItem(
                            value: milliseconds,
                            child: Text('$milliseconds ms'),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          change(() => _slowMilliseconds = value);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Search body previews'),
                    subtitle: const Text('Search captured body values'),
                    value: _bodySearch,
                    onChanged: (value) => change(() => _bodySearch = value),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final failures = _records
        .where(
          (r) =>
              r.status == TrafficStatus.failed ||
              (r.deliveredResponse?.statusCode ?? 0) >= 400,
        )
        .length;
    final pending = _records
        .where((r) => r.status == TrafficStatus.pending)
        .length;
    final activeFilters =
        _method != null ||
        _host != null ||
        _slow ||
        _bodySearch ||
        _status != StatusFilter.all ||
        _searchTerm.isNotEmpty;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            _searchFocus.requestFocus,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true):
            _searchFocus.requestFocus,
        const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
            _move(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
            _move(-1),
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: const Text(devRigName, overflow: TextOverflow.ellipsis),
            actions: [
              ...widget.actions,
              IconButton(
                tooltip: widget.session.captureEnabled
                    ? 'Pause capture'
                    : 'Resume capture',
                onPressed: widget.session.isClosed
                    ? null
                    : widget.session.captureEnabled
                    ? widget.session.pauseCapture
                    : widget.session.resumeCapture,
                icon: Icon(
                  widget.session.captureEnabled
                      ? Icons.pause_circle_outline
                      : Icons.play_circle_outline,
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Session actions',
                onSelected: (value) {
                  if (value == 'clear') widget.session.clear();
                  if (value == 'export') unawaited(_export());
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'export',
                    child: Text(
                      widget.session.sanitizer.policy.enabled
                          ? 'Export sanitized JSON'
                          : 'Export JSON',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'clear',
                    child: Text('Clear session'),
                  ),
                ],
              ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: Wrap(
                    spacing: 20,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        'Network activity',
                        style: Theme.of(context).textTheme.titleLarge
                            ?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      Text('${_records.length} requests', style: inspectorMono),
                      if (failures > 0)
                        Text(
                          '$failures failed',
                          style: inspectorMono.copyWith(color: scheme.error),
                        ),
                      if (pending > 0)
                        Text(
                          '$pending pending',
                          style: inspectorMono.copyWith(color: scheme.tertiary),
                        ),
                      InspectorPill(
                        widget.session.isClosed
                            ? 'CLOSED'
                            : widget.session.captureEnabled
                            ? 'RECORDING'
                            : 'PAUSED',
                        color: widget.session.captureEnabled
                            ? scheme.primary
                            : scheme.tertiary,
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _search,
                          focusNode: _searchFocus,
                          onChanged: _searchChanged,
                          decoration: InputDecoration(
                            hintText: 'Search URL, method, status…',
                            prefixIcon: const Icon(Icons.search, size: 20),
                            suffixIcon: _search.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear search',
                                    onPressed: () {
                                      _search.clear();
                                      _searchChanged('');
                                    },
                                    icon: const Icon(Icons.close, size: 18),
                                  ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'Filters',
                        onPressed: _filters,
                        icon: Icon(
                          Icons.tune,
                          color: activeFilters ? scheme.primary : null,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final (value, label) in const [
                          (StatusFilter.all, 'All'),
                          (StatusFilter.success, '2xx'),
                          (StatusFilter.redirect, '3xx'),
                          (StatusFilter.clientError, '4xx'),
                          (StatusFilter.serverError, '5xx'),
                          (StatusFilter.pending, 'Pending'),
                          (StatusFilter.transportError, 'Transport'),
                          (StatusFilter.cancelled, 'Cancelled'),
                        ])
                          Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(label),
                              selected: _status == value,
                              onSelected: (_) => _change(() => _status = value),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if (activeFilters)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Wrap(
                      spacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          '${_visible.length} matches',
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        if (_method != null)
                          InputChip(
                            label: Text(_method!),
                            onDeleted: () => _change(() => _method = null),
                          ),
                        if (_host != null)
                          InputChip(
                            label: Text(_host!),
                            onDeleted: () => _change(() => _host = null),
                          ),
                        if (_slow)
                          InputChip(
                            label: Text('≥ $_slowMilliseconds ms'),
                            onDeleted: () => _change(() => _slow = false),
                          ),
                        if (_bodySearch)
                          InputChip(
                            label: const Text('Body search'),
                            onDeleted: () => _change(() => _bodySearch = false),
                          ),
                        TextButton(
                          onPressed: () {
                            _debounce?.cancel();
                            _search.clear();
                            _change(() {
                              _searchTerm = '';
                              _status = StatusFilter.all;
                              _method = null;
                              _host = null;
                              _slow = false;
                              _slowMilliseconds = 500;
                              _bodySearch = false;
                            });
                          },
                          child: const Text('Reset filters'),
                        ),
                      ],
                    ),
                  ),
                const Divider(),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final wide = constraints.maxWidth >= 1000;
                      final compactViews =
                          (!wide && constraints.maxWidth < 380) ||
                          MediaQuery.textScalerOf(context).scale(1) > 1.5;
                      final list = Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.all(12),
                            child: SegmentedButton<TrafficView>(
                              showSelectedIcon: false,
                              segments: [
                                ButtonSegment(
                                  value: TrafficView.chronology,
                                  label: compactViews
                                      ? null
                                      : const Text('Timeline'),
                                  icon: compactViews
                                      ? const Icon(Icons.view_timeline_outlined)
                                      : null,
                                  tooltip: 'Timeline',
                                ),
                                ButtonSegment(
                                  value: TrafficView.endpoints,
                                  label: compactViews
                                      ? null
                                      : const Text('Endpoints'),
                                  icon: compactViews
                                      ? const Icon(Icons.account_tree_outlined)
                                      : null,
                                  tooltip: 'Endpoints',
                                ),
                                ButtonSegment(
                                  value: TrafficView.paths,
                                  label: compactViews
                                      ? null
                                      : const Text('Paths'),
                                  icon: compactViews
                                      ? const Icon(Icons.folder_outlined)
                                      : null,
                                  tooltip: 'Paths',
                                ),
                              ],
                              selected: {_view},
                              onSelectionChanged: (value) =>
                                  setState(() => _view = value.single),
                            ),
                          ),
                          Expanded(child: _list(wide)),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            color: scheme.surfaceContainerLow,
                            child: Text(
                              '${_visible.length} of ${_records.length} requests · ${(widget.session.retainedBytes / 1048576).toStringAsFixed(1)} MiB retained',
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                          ),
                        ],
                      );
                      if (!wide) return list;
                      final selected = _records
                          .where((r) => r.id == _selected)
                          .firstOrNull;
                      return Row(
                        children: [
                          SizedBox(
                            width: _listWidth.clamp(
                              320,
                              constraints.maxWidth * .55,
                            ),
                            child: list,
                          ),
                          MouseRegion(
                            cursor: SystemMouseCursors.resizeColumn,
                            child: GestureDetector(
                              onHorizontalDragUpdate: (event) => setState(
                                () => _listWidth = (_listWidth + event.delta.dx)
                                    .clamp(320, constraints.maxWidth * .55),
                              ),
                              child: Container(
                                width: 6,
                                color: scheme.outlineVariant.withValues(
                                  alpha: .3,
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: selected == null
                                ? const _EmptyDetail()
                                : NetworkRequestDetails(
                                    key: ValueKey(selected.id),
                                    record: selected,
                                    redactionPolicy:
                                        widget.session.sanitizer.policy,
                                  ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(bool wide) {
    if (_visible.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                _records.isEmpty ? Icons.wifi_tethering : Icons.search_off,
                size: 42,
                color: Theme.of(context).colorScheme.outline,
              ),
              const SizedBox(height: 16),
              Text(
                _records.isEmpty
                    ? widget.session.captureEnabled
                          ? 'Waiting for traffic'
                          : 'Capture is paused'
                    : 'No matching requests',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(
                _records.isEmpty
                    ? 'Attach the interceptor to your Dio instance, then make a request.'
                    : 'Try a different search or reset your filters.',
                textAlign: TextAlign.center,
              ),
              if (_records.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 20),
                  child: SelectableText(
                    'dio.interceptors.add(\n  DevRigDioInterceptor(session: session),\n);',
                    style: inspectorMono,
                  ),
                ),
            ],
          ),
        ),
      );
    }
    Widget row(CapturedOperation record) => _RequestRow(
      key: ValueKey(record.id),
      record: record,
      selected: record.id == _selected,
      onTap: () => _open(record, wide),
    );
    if (_view == TrafficView.chronology) {
      return ListView.builder(
        itemCount: _visible.length,
        itemBuilder: (_, index) => row(_visible[index]),
      );
    }
    if (_view == TrafficView.endpoints) {
      final groups = groupEndpoints(_visible, rules: widget.endpointRules);
      return ListView.builder(
        itemCount: groups.length,
        itemBuilder: (_, index) {
          final group = groups[index];
          return ExpansionTile(
            key: PageStorageKey(group.key),
            title: Text(
              group.label,
              style: inspectorMono,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              '${group.records.length} calls · ${group.failureCount} failed · avg ${elapsedLabel(group.averageElapsed)}',
              style: const TextStyle(fontSize: 11),
            ),
            children: group.records.map(row).toList(),
          );
        },
      );
    }
    final tree = buildPathTree(_visible);
    Widget branch(TrafficPathNode node, int depth) => ExpansionTile(
      key: PageStorageKey('path:${node.key}'),
      tilePadding: EdgeInsets.only(
        left: 16 + depth.clamp(0, 6) * 10.0,
        right: 12,
      ),
      title: Text(
        node.label,
        style: inspectorMono,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text('${node.count}', style: inspectorMono),
      children: [
        for (final child in node.children.values) branch(child, depth + 1),
        ...node.records.map(row),
      ],
    );
    return ListView(
      children: [for (final node in tree.children.values) branch(node, 0)],
    );
  }
}

class _RequestRow extends StatelessWidget {
  const _RequestRow({
    required this.record,
    required this.selected,
    required this.onTap,
    super.key,
  });
  final CapturedOperation record;
  final bool selected;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      selected: selected,
      button: true,
      label:
          '${record.request.method} ${record.request.uri.path} ${statusLabel(record)}',
      child: Material(
        color: selected
            ? scheme.primaryContainer.withValues(alpha: .35)
            : Colors.transparent,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: scheme.outlineVariant.withValues(alpha: .35),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (MediaQuery.textScalerOf(context).scale(1) > 1.5) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      InspectorPill(
                        record.request.method,
                        color: scheme.primary,
                      ),
                      InspectorPill(
                        statusLabel(record),
                        color: statusColor(context, record),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  _RequestPath(uri: record.request.uri),
                ] else
                  Row(
                    children: [
                      InspectorPill(
                        record.request.method,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(child: _RequestPath(uri: record.request.uri)),
                      const SizedBox(width: 8),
                      InspectorPill(
                        statusLabel(record),
                        color: statusColor(context, record),
                      ),
                    ],
                  ),
                const SizedBox(height: 7),
                Wrap(
                  spacing: 10,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      record.request.uri.host,
                      style: Theme.of(context).textTheme.labelSmall,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    Text(
                      elapsedLabel(record.elapsed),
                      style: inspectorMono.copyWith(fontSize: 10),
                    ),
                    Text(
                      record.startedAtUtc.toLocal().toIso8601String().substring(
                        11,
                        19,
                      ),
                      style: inspectorMono.copyWith(
                        fontSize: 10,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Keep both the route prefix and identifying suffix in narrow list panes.
class _RequestPath extends StatelessWidget {
  const _RequestPath({required this.uri});
  final Uri uri;

  @override
  Widget build(BuildContext context) {
    final path = uri.path.isEmpty ? '/' : uri.path;
    final style = DefaultTextStyle.of(context).style.merge(
      inspectorMono.copyWith(fontWeight: FontWeight.w600, fontSize: 13),
    );
    return Tooltip(
      message: uri.toString(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final painter = TextPainter(
            textDirection: TextDirection.ltr,
            textScaler: MediaQuery.textScalerOf(context),
            maxLines: 1,
          );
          bool fits(String value) {
            painter.text = TextSpan(text: value, style: style);
            painter.layout();
            return painter.width <= constraints.maxWidth;
          }

          var display = path;
          if (!fits(path)) {
            final characters = path.runes.map(String.fromCharCode).toList();
            String shorten(int keep) {
              final suffixLength = (keep + 1) ~/ 2;
              return '${characters.take(keep - suffixLength).join()}…'
                  '${characters.skip(characters.length - suffixLength).join()}';
            }

            var low = 0;
            var high = characters.length - 1;
            while (low < high) {
              final middle = (low + high + 1) ~/ 2;
              if (fits(shorten(middle))) {
                low = middle;
              } else {
                high = middle - 1;
              }
            }
            display = shorten(low);
          }
          painter.dispose();
          return Text(
            display,
            style: style,
            semanticsLabel: path,
            textDirection: TextDirection.ltr,
            maxLines: 1,
            overflow: TextOverflow.clip,
          );
        },
      ),
    );
  }
}

class _EmptyDetail extends StatelessWidget {
  const _EmptyDetail();
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.manage_search_rounded,
          size: 58,
          color: Theme.of(context).colorScheme.outline,
        ),
        const SizedBox(height: 16),
        Text(
          'Every request has a story.',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Select a request to inspect its payload, headers and timing.',
        ),
        const SizedBox(height: 24),
        const Text(
          'Ctrl/Cmd F: search    Alt + arrows: select',
          style: inspectorMono,
        ),
      ],
    ),
  );
}

class _DetailRoute extends StatelessWidget {
  const _DetailRoute({
    required this.session,
    required this.id,
    required this.policy,
  });
  final RedactionPolicy policy;
  final NetworkSessionView session;
  final String id;
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Request details')),
    body: SafeArea(
      child: StreamBuilder<void>(
        stream: session.changes,
        builder: (_, snapshot) {
          final record = session.records.where((r) => r.id == id).firstOrNull;
          return record == null
              ? const Center(
                  child: Text('This request was cleared or evicted.'),
                )
              : NetworkRequestDetails(
                  key: ValueKey(id),
                  record: record,
                  redactionPolicy: policy,
                );
        },
      ),
    ),
  );
}
