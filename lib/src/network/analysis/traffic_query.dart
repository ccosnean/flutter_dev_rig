import 'package:flutter_dev_rig/src/core/core.dart';

enum StatusFilter {
  all,
  success,
  redirect,
  clientError,
  serverError,
  pending,
  transportError,
  cancelled,
}

enum TrafficView { chronology, endpoints, paths }

/// Composable projections of immutable retained records.
final class TrafficQuery {
  const TrafficQuery({
    this.search = '',
    this.method,
    this.host,
    this.status = StatusFilter.all,
    this.minimumElapsed,
    this.searchBodies = false,
    this.after,
    this.before,
  });
  final String search;
  final String? method;
  final String? host;
  final StatusFilter status;
  final Duration? minimumElapsed;
  final bool searchBodies;
  final DateTime? after;
  final DateTime? before;

  bool matches(CapturedOperation record) {
    final code = record.deliveredResponse?.statusCode;
    if (method != null && record.request.method != method) return false;
    if (host != null && record.request.uri.host != host) return false;
    if (minimumElapsed != null &&
        (record.elapsed == null || record.elapsed! < minimumElapsed!)) {
      return false;
    }
    if (after != null && record.startedAtUtc.isBefore(after!)) return false;
    if (before != null && record.startedAtUtc.isAfter(before!)) return false;
    final statusMatches = switch (status) {
      StatusFilter.all => true,
      StatusFilter.success => code != null && code >= 200 && code < 300,
      StatusFilter.redirect => code != null && code >= 300 && code < 400,
      StatusFilter.clientError => code != null && code >= 400 && code < 500,
      StatusFilter.serverError => code != null && code >= 500,
      StatusFilter.pending => record.status == TrafficStatus.pending,
      StatusFilter.transportError =>
        record.status == TrafficStatus.failed && code == null,
      StatusFilter.cancelled => record.status == TrafficStatus.cancelled,
    };
    if (!statusMatches) return false;
    final term = search.trim().toLowerCase();
    if (term.isEmpty) return true;
    final metadata =
        '${record.request.method} ${record.request.uri} ${code ?? ''} ${record.failure?.category.name ?? ''}'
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

final class TrafficGroup {
  TrafficGroup({
    required this.key,
    required this.label,
    required List<CapturedOperation> records,
  }) : records = List.unmodifiable(records);
  final String key;
  final String label;
  final List<CapturedOperation> records;
  int get failureCount => records
      .where(
        (r) =>
            r.status == TrafficStatus.failed ||
            (r.deliveredResponse?.statusCode ?? 0) >= 400,
      )
      .length;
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
  final groups = <String, List<CapturedOperation>>{};
  for (final record in records) {
    var path = record.request.uri.path.isEmpty ? '/' : record.request.uri.path;
    for (final rule in rules) {
      final match = rule.match(path);
      if (match != null) {
        path = match;
        break;
      }
    }
    final key = '${record.request.method} ${record.request.uri.origin}$path';
    groups.putIfAbsent(key, () => []).add(record);
  }
  return [
    for (final entry in groups.entries)
      TrafficGroup(
        key: entry.key,
        label: entry.key,
        records: entry.value..sort((a, b) => b.sequence.compareTo(a.sequence)),
      ),
  ];
}

/// Real path hierarchy: origin → path segments → method → individual calls.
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
      record.request.method,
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
