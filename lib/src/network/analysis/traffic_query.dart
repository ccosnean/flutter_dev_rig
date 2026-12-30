import 'package:flutter_dev_rig/src/core/core.dart';

/// How a request ended, as offered by the status filter.
enum StatusFilter {
  success,
  redirect,
  clientError,
  serverError,
  pending,
  transportError,
  cancelled;

  /// Null for an informational or invalid status code.
  static StatusFilter? of(CapturedOperation record) {
    if (record.status == TrafficStatus.pending) return pending;
    if (record.status == TrafficStatus.cancelled) return cancelled;
    return switch (record.deliveredResponse?.statusCode) {
      null => record.status == TrafficStatus.failed ? transportError : null,
      >= 500 => serverError,
      >= 400 => clientError,
      >= 300 => redirect,
      >= 200 => success,
      _ => null,
    };
  }
}

/// How traffic is arranged. Every view has the same requests in it.
enum TrafficView { timeline, endpoints, paths }

/// Whether the request got no response, or one with an error status.
bool isFailure(CapturedOperation record) =>
    record.status == TrafficStatus.failed ||
    (record.deliveredResponse?.statusCode ?? 0) >= 400;

/// Composable projections of immutable retained records.
final class TrafficQuery {
  const TrafficQuery({
    this.search = '',
    this.methods = const {},
    this.hosts = const {},
    this.statuses = const {},
    this.minimumElapsed,
    this.searchBodies = false,
    this.after,
    this.before,
  });
  final String search;

  /// Methods, hosts and statuses to include. Empty includes all.
  final Set<String> methods;
  final Set<String> hosts;
  final Set<StatusFilter> statuses;
  final Duration? minimumElapsed;
  final bool searchBodies;
  final DateTime? after;
  final DateTime? before;

  bool matches(CapturedOperation record) {
    final uri = record.request.uri;
    if (methods.isNotEmpty && !methods.contains(record.request.method)) {
      return false;
    }
    if (hosts.isNotEmpty && !hosts.contains(uri.host)) return false;
    if (statuses.isNotEmpty && !statuses.contains(StatusFilter.of(record))) {
      return false;
    }
    if (minimumElapsed != null &&
        (record.elapsed == null || record.elapsed! < minimumElapsed!)) {
      return false;
    }
    if (after != null && record.startedAtUtc.isBefore(after!)) return false;
    if (before != null && record.startedAtUtc.isAfter(before!)) return false;
    final term = search.trim().toLowerCase();
    if (term.isEmpty) return true;
    final code = record.deliveredResponse?.statusCode ?? '';
    final metadata =
        '${record.request.method} $uri $code ${record.failure?.category.name ?? ''} ${record.isMocked ? 'mock' : ''}'
            .toLowerCase();
    return metadata.contains(term) ||
        searchBodies &&
            '${record.request.body?.text ?? ''} ${record.deliveredResponse?.body?.text ?? ''}'
                .toLowerCase()
                .contains(term);
  }

  List<CapturedOperation> apply(Iterable<CapturedOperation> records) =>
      records.where(matches).toList()
        ..sort((a, b) => b.sequence.compareTo(a.sequence));
}

/// Explicit anchored path substitutions; no numeric-ID guessing by default.
final class EndpointRule {
  EndpointRule({required this.pattern, required this.template});
  final RegExp pattern;
  final String template;
  String? match(String path) {
    final found = pattern.firstMatch(path);
    return found != null && found.start == 0 && found.end == path.length
        ? template
        : null;
  }
}

/// Calls with the same method, origin and path or path template.
final class TrafficGroup {
  TrafficGroup({
    required this.method,
    required this.origin,
    required this.path,
    required List<CapturedOperation> records,
  }) : records = List.unmodifiable(records);
  final String method;
  final String origin;
  final String path;
  final List<CapturedOperation> records;
  String get key => '$method $origin$path';
  int get failureCount => records.where(isFailure).length;
  Duration? get averageElapsed {
    final completed = records.where((r) => r.elapsed != null).toList();
    return completed.isEmpty
        ? null
        : Duration(
            microseconds:
                completed.fold<int>(
                  0,
                  (sum, r) => sum + r.elapsed!.inMicroseconds,
                ) ~/
                completed.length,
          );
  }
}

List<TrafficGroup> groupEndpoints(
  Iterable<CapturedOperation> records, {
  List<EndpointRule> rules = const [],
}) {
  final groups = <(String, String, String), List<CapturedOperation>>{};
  for (final record in records) {
    final uri = record.request.uri;
    var path = uri.path.isEmpty ? '/' : uri.path;
    for (final rule in rules) {
      final match = rule.match(path);
      if (match != null) {
        path = match;
        break;
      }
    }
    final key = (record.request.method, uri.origin, path);
    groups.putIfAbsent(key, () => []).add(record);
  }
  return [
    for (final MapEntry(key: (method, origin, path), value: records)
        in groups.entries)
      TrafficGroup(
        method: method,
        origin: origin,
        path: path,
        records: records..sort((a, b) => b.sequence.compareTo(a.sequence)),
      ),
  ];
}

/// Real path hierarchy: origin → path segments → individual calls.
final class TrafficPathNode {
  TrafficPathNode(this.label, this.key);
  final String label;
  final String key;
  final Map<String, TrafficPathNode> children = {};
  final List<CapturedOperation> records = [];
  int get count =>
      records.length +
      children.values.fold<int>(0, (sum, child) => sum + child.count);
}

TrafficPathNode buildPathTree(Iterable<CapturedOperation> records) {
  final root = TrafficPathNode('All hosts', '');
  for (final record in records) {
    var node = root;
    for (final segment in [
      record.request.uri.origin,
      ...record.request.uri.pathSegments.where((s) => s.isNotEmpty),
    ]) {
      final parent = node;
      node = parent.children.putIfAbsent(
        segment,
        () => TrafficPathNode(
          segment,
          '${parent.key}/${Uri.encodeComponent(segment)}',
        ),
      );
    }
    node.records.add(record);
  }
  return root;
}
