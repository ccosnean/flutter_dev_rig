import 'dart:convert';
import 'dart:io';

import 'package:dev_rig_core/dev_rig_core.dart';
import 'package:dev_rig_showcase/sample_traffic.dart';
import 'package:network_dev_rig/analysis.dart';

void main() {
  final session = NetworkSession(
    captureEnabled: true,
    limits: SessionLimits(maxRecords: 1500, maxRetainedBytes: 32 * 1024 * 1024),
  );
  final capture = Stopwatch()..start();
  loadSampleTraffic(session, count: 1200);
  capture.stop();
  final query = Stopwatch()..start();
  final failed = const TrafficQuery(status: StatusFilter.clientError)
      .apply(session.records);
  final groups = groupEndpoints(session.records);
  final paths = buildPathTree(session.records);
  query.stop();
  final payload = jsonEncode({'payload': 'x' * (1024 * 1024 - 14)});
  final parse = Stopwatch()..start();
  final tree = JsonTreeModel(payload);
  parse.stop();
  stdout.writeln(
    const JsonEncoder.withIndent('  ').convert({
      'records': session.records.length,
      'accountedRetentionBytes': session.retainedBytes,
      'capture1200Ms': capture.elapsedMilliseconds,
      'combinedQueryGroupingUs': query.elapsedMicroseconds,
      'failedMatches': failed.length,
      'endpointGroups': groups.length,
      'pathCount': paths.count,
      'jsonBytes': utf8.encode(payload).length,
      'jsonIndexUs': parse.elapsedMicroseconds,
      'jsonNodes': tree.nodes.length,
      'note': 'Local Dart VM measurement. Not a browser/device frame-time benchmark.',
    }),
  );
  session.close();
}
