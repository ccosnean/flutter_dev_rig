import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// Local-only reproducible backend for inspecting real Dio HTTP traffic.
Future<void> main(List<String> arguments) async {
  final port = arguments.isEmpty ? 6061 : int.parse(arguments.first);
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln(
    'AppNetwork demo API: http://localhost:$port (Ctrl+C to stop)',
  );
  await for (final request in server) {
    unawaited(_handle(request));
  }
}

Future<void> _handle(HttpRequest request) async {
  final response = request.response;
  response.headers
    ..set('Access-Control-Allow-Origin', '*')
    ..set('Access-Control-Allow-Methods', 'GET, POST, OPTIONS')
    ..set('Access-Control-Allow-Headers', 'authorization,content-type')
    ..set(
      'Access-Control-Expose-Headers',
      'content-type,content-length,x-request-id',
    )
    ..set('x-request-id', 'demo-${DateTime.now().microsecondsSinceEpoch}');
  try {
    if (request.method == 'OPTIONS') {
      response.statusCode = 204;
      await response.close();
      return;
    }
    await request.drain<void>();
    final path = request.uri.path;
    if (path == '/slow') {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
    }
    if (path == '/redirect') {
      response.statusCode = 307;
      response.headers.set('location', '/catalog/products');
      await response.close();
      return;
    }
    if (path == '/binary') {
      response.headers.contentType = ContentType.binary;
      response.add(List.generate(1024, (i) => i % 256));
      await response.close();
      return;
    }
    response.headers.contentType = ContentType.json;
    Object? payload;
    if (path == '/checkout') {
      response.statusCode = 422;
      payload = {
        'error': 'Payment method required',
        'password': 'backend-secret',
      };
    } else if (path == '/unavailable') {
      response.statusCode = 503;
      payload = {'error': 'Service temporarily unavailable', 'retry_after': 30};
    } else if (path == '/large') {
      payload = {
        'items': List.generate(
          10000,
          (i) => {'index': i, 'description': 'Large payload sample ' * 8},
        ),
      };
    } else if (path == '/profile') {
      payload = {
        'name': 'Ada Example',
        'id': '4d7c2482-348b-4bc5-9167-e54c45bbcd21',
        'accessToken': 'eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJkZW1vIn0.signature',
        'created_at': '2026-10-24T09:41:00Z',
      };
    } else {
      payload = {
        'data': [
          {
            'id': 'sku_1042',
            'name': 'Studio headphones',
            'price': 149.9,
            'in_stock': true,
            'variants': [
              {'color': 'Graphite', 'stock': 24},
              {'color': 'Cloud', 'stock': 8},
            ],
          },
        ],
        'page': request.uri.queryParameters['page'] ?? '1',
        'meta': {
          'generated_at': DateTime.now().toUtc().toIso8601String(),
          'password': 'backend-secret',
        },
      };
    }
    response.write(jsonEncode(payload));
    await response.close();
  } on Object {
    try {
      await response.close();
    } on Object {
      /* Deliberate cancellation can close the socket early. */
    }
  }
}
