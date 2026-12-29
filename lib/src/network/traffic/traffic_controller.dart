import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../analysis/analysis.dart';

/// One row of the traffic list.
sealed class TrafficItem {
  const TrafficItem(this.depth);

  /// How many groups it's in.
  final int depth;
}

final class RequestItem extends TrafficItem {
  const RequestItem(this.record) : detail = null, showsMethod = true, super(0);

  /// A request under a heading, which already has its path or method.
  const RequestItem.inGroup(
    this.record,
    super.depth, {
    required String this.detail,
    required this.showsMethod,
  });

  final CapturedOperation record;

  /// What the heading doesn't say about the URL. Null outside of a group.
  final String? detail;
  final bool showsMethod;
}

/// The heading of an endpoint.
final class EndpointItem extends TrafficItem {
  const EndpointItem(this.group, {required this.isOpen}) : super(0);

  final TrafficGroup group;
  final bool isOpen;
}

/// The heading of a host or a part of a path.
final class PathItem extends TrafficItem {
  const PathItem(
    this.key,
    this.label,
    this.count,
    super.depth, {
    required this.isOpen,
  });

  final String key;
  final String label;
  final int count;
  final bool isOpen;
}

/// What the floating bar of the list shows.
enum TrafficBarMode { idle, search, view }

/// Filters, arrangement and selection for the requests of one session.
class TrafficController extends ChangeNotifier {
  TrafficController(this.session, {this.endpointRules = const []}) {
    _load();
    void sessionChanged() {
      _load();
      notifyListeners();
    }

    _subscription = session.changes.listen(
      (_) => sessionChanged(),
      onDone: sessionChanged,
    );
  }

  final NetworkSession session;
  final List<EndpointRule> endpointRules;
  late final StreamSubscription<void> _subscription;

  @override
  void dispose() {
    unawaited(_subscription.cancel());
    super.dispose();
  }

  /// Everything in the session.
  List<CapturedOperation> get records => _records;
  var _records = const <CapturedOperation>[];

  /// The records that pass the filters, newest first.
  List<CapturedOperation> get visible => _visible;
  var _visible = const <CapturedOperation>[];

  /// Characters in the longest visible method.
  int get methodLength => _visible.fold(
    3,
    (longest, record) => math.max(longest, record.request.method.length),
  );

  /// The rows to show: [visible] in the shape of [view].
  List<TrafficItem> get items => _items;
  var _items = const <TrafficItem>[];

  void _load() {
    _records = session.records;
    if (selectedRecord == null) _selected = null;
    _filter();
  }

  void _filter() {
    _visible = TrafficQuery(
      search: search,
      searchBodies: searchBodies,
      statuses: statuses,
      methods: methods,
      hosts: hosts,
      minimumElapsed: slowerThan,
    ).apply(_records);
    _arrange();
  }

  // Filters

  /// Counts changes to the filters, which start the list from the top.
  int get filterVersion => _filterVersion;
  var _filterVersion = 0;

  var search = '';
  var searchBodies = false;
  final statuses = <StatusFilter>{};
  final methods = <String>{};
  final hosts = <String>{};
  Duration? slowerThan;

  /// Values picked in the filter sheet, so without the search.
  int get filterCount =>
      statuses.length +
      methods.length +
      hosts.length +
      (slowerThan == null ? 0 : 1);

  bool get isFiltering => filterCount > 0 || search.isNotEmpty;

  /// Changes filters or the search in [change].
  void updateFilters(VoidCallback change) {
    change();
    _filterVersion++;
    _filter();
    notifyListeners();
  }

  void toggleFilter<T>(Set<T> filter, T value) =>
      updateFilters(() => filter.remove(value) || filter.add(value));

  void resetFilters() => updateFilters(() {
    search = '';
    searchBodies = false;
    statuses.clear();
    methods.clear();
    hosts.clear();
    slowerThan = null;
  });

  // View

  TrafficView get view => _view;
  var _view = TrafficView.timeline;

  /// Groups are open until they are closed: changing the view hides nothing.
  final _closed = <String>{};

  set view(TrafficView value) {
    if (value == _view) return;
    _view = value;
    _closed.clear();
    _arrange();
    notifyListeners();
  }

  void toggleGroup(String key) {
    if (!_closed.remove(key)) _closed.add(key);
    _arrange();
    notifyListeners();
  }

  bool get hasOpenGroups => _items.any(
    (item) => switch (item) {
      EndpointItem(:final isOpen) || PathItem(:final isOpen) => isOpen,
      RequestItem() => false,
    },
  );

  void closeGroups() {
    _closed.addAll([
      for (final item in _items)
        ?switch (item) {
          EndpointItem(:final group) => group.key,
          PathItem(:final key) => key,
          RequestItem() => null,
        },
    ]);
    _arrange();
    notifyListeners();
  }

  void openGroups() {
    _closed.clear();
    _arrange();
    notifyListeners();
  }

  void _arrange() => _items = switch (_view) {
    TrafficView.timeline => [
      for (final record in _visible) RequestItem(record),
    ],
    TrafficView.endpoints => [
      for (final group in groupEndpoints(_visible, rules: endpointRules)) ...[
        EndpointItem(group, isOpen: !_closed.contains(group.key)),
        if (!_closed.contains(group.key))
          for (final record in group.records)
            RequestItem.inGroup(
              record,
              1,
              // A path template hides the actual path.
              detail:
                  (record.request.uri.path == group.path
                      ? ''
                      : record.request.uri.path) +
                  _query(record),
              showsMethod: false,
            ),
      ],
    ],
    TrafficView.paths => [
      for (final host in buildPathTree(_visible).children.values)
        ..._branch(host, host.label.replaceFirst('https://', ''), 0),
    ],
  };

  static String _query(CapturedOperation record) =>
      record.request.uri.hasQuery ? '?${record.request.uri.query}' : '';

  Iterable<TrafficItem> _branch(
    TrafficPathNode node,
    String label,
    int depth,
  ) sync* {
    final isOpen = !_closed.contains(node.key);
    yield PathItem(node.key, label, node.count, depth, isOpen: isOpen);
    if (!isOpen) return;
    for (final record in node.records) {
      yield RequestItem.inGroup(
        record,
        depth + 1,
        detail: _query(record),
        showsMethod: true,
      );
    }
    for (var child in node.children.values) {
      // Folders with nothing but another folder in them share a row.
      var label = '/${child.label}';
      while (child.records.isEmpty && child.children.length == 1) {
        child = child.children.values.single;
        label += '/${child.label}';
      }
      yield* _branch(child, label, depth + 1);
    }
  }

  // Selection

  String? get selected => _selected;
  String? _selected;

  CapturedOperation? get selectedRecord =>
      _records.where((record) => record.id == _selected).firstOrNull;

  void select(CapturedOperation record) {
    _selected = record.id;
    notifyListeners();
  }

  /// Called with the row to scroll into view.
  void Function(int item)? onReveal;

  /// Selects the request [step] rows down from the selected one.
  void moveSelection(int step) {
    final requests = [
      for (final (index, item) in _items.indexed)
        if (item is RequestItem) (index, item.record),
    ];
    if (requests.isEmpty) return;
    final from = requests.indexWhere((request) => request.$2.id == _selected);
    final to = from < 0 ? 0 : (from + step).clamp(0, requests.length - 1);
    select(requests[to].$2);
    onReveal?.call(requests[to].$1);
  }

  // Floating bar

  TrafficBarMode get barMode => _barMode;
  var _barMode = TrafficBarMode.idle;

  set barMode(TrafficBarMode value) {
    if (value == _barMode) return;
    _barMode = value;
    notifyListeners();
  }
}
