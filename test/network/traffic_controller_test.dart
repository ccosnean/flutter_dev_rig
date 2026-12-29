import 'package:flutter_dev_rig/headless.dart';
import 'package:flutter_dev_rig/src/network/traffic/traffic_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late NetworkSession session;
  late TrafficController traffic;
  setUp(() {
    session = NetworkSession(captureEnabled: true);
    traffic = TrafficController(
      session,
      endpointRules: [
        EndpointRule(pattern: RegExp(r'^/users/\d+$'), template: '/users/:id'),
      ],
    );
  });
  tearDown(() {
    traffic.dispose();
    session.close();
  });

  String add(String path, {String method = 'GET', int? code = 200}) {
    final id = session.startRequest(
      RequestSnapshot(
        method: method,
        uri: Uri.parse('https://example.test$path'),
      ),
    )!;
    session.completeRequest(
      id,
      response: code == null ? null : ResponseSnapshot(statusCode: code),
      failure: code == null
          ? const FailureSnapshot(category: FailureCategory.connection)
          : null,
    );
    return id;
  }

  List<String> rows() => [
    for (final item in traffic.items)
      '${'  ' * item.depth}${switch (item) {
        RequestItem(detail: null, :final record) => record.request.uri.path,
        RequestItem(:final detail?, :final record, :final showsMethod) => [if (showsMethod) record.request.method, if (detail.isNotEmpty) detail else '·'].join(' '),
        EndpointItem(:final group) => '${group.method} ${group.path} (${group.records.length})',
        PathItem(:final label, :final count) => '$label ($count)',
      }}',
  ];

  /// Session changes arrive in the next microtasks.
  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  test('every view has the same requests', () async {
    add('/users/1?tab=a');
    add('/users/2');
    add('/users/1/posts/latest');
    add('/users/1', method: 'DELETE');
    await settle();
    Set<String> ids() => {
      for (final item in traffic.items)
        if (item is RequestItem) item.record.id,
    };
    expect(rows(), [
      '/users/1',
      '/users/1/posts/latest',
      '/users/2',
      '/users/1',
    ]);
    final all = ids();

    traffic.view = TrafficView.endpoints;
    expect(ids(), all);
    expect(rows(), [
      'DELETE /users/:id (1)',
      '  /users/1',
      'GET /users/1/posts/latest (1)',
      '  ·',
      'GET /users/:id (2)',
      '  /users/2',
      '  /users/1?tab=a',
    ]);

    traffic.view = TrafficView.paths;
    expect(ids(), all);
    expect(rows(), [
      'example.test (4)',
      '  /users (4)',
      '    /1 (3)',
      '      DELETE ·',
      '      GET ?tab=a',
      '      /posts/latest (1)',
      '        GET ·',
      '    /2 (1)',
      '      GET ·',
    ]);
  });

  test('groups close one by one or together', () async {
    add('/a');
    add('/b');
    await settle();
    traffic
      ..view = TrafficView.endpoints
      ..toggleGroup('GET https://example.test/a');
    expect(rows(), ['GET /b (1)', '  ·', 'GET /a (1)']);
    traffic.closeGroups();
    expect(rows(), ['GET /b (1)', 'GET /a (1)']);
    expect(traffic.hasOpenGroups, isFalse);
    traffic.openGroups();
    expect(rows(), hasLength(4));
  });

  test('values of a filter add up, different filters narrow down', () async {
    add('/ok');
    add('/missing', code: 404);
    add('/broken', code: 500, method: 'POST');
    add('/offline', code: null);
    await settle();
    traffic
      ..toggleFilter(traffic.statuses, StatusFilter.clientError)
      ..toggleFilter(traffic.statuses, StatusFilter.serverError);
    expect(rows(), ['/broken', '/missing']);
    traffic.toggleFilter(traffic.methods, 'POST');
    expect(rows(), ['/broken']);
    expect(traffic.filterCount, 3);
    traffic
      ..resetFilters()
      ..toggleFilter(traffic.statuses, StatusFilter.transportError);
    expect(rows(), ['/offline']);
  });

  test('the keyboard selects requests, not headings', () async {
    final a = add('/a');
    final b = add('/b');
    await settle();
    traffic
      ..view = TrafficView.endpoints
      ..moveSelection(1);
    expect(traffic.selected, b);
    traffic.moveSelection(1);
    expect(traffic.selected, a);
    traffic.moveSelection(1);
    expect(traffic.selected, a);
    session.clear();
    await settle();
    expect(traffic.selected, isNull);
  });
}
