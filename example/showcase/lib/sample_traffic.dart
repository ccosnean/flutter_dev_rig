import 'dart:convert';

import 'package:app_network_core/app_network_core.dart';

/// Deterministic, explicitly synthetic fixtures. They never send requests.
void loadSampleTraffic(AppNetworkSession session, {int count = 18}) {
  final started = DateTime.utc(2026, 10, 24, 9, 41);
  String encode(Object value) =>
      base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');
  final token =
      '${encode({'alg': 'HS256', 'typ': 'JWT'})}.${encode({'sub': 'demo-user', 'name': 'Ada Example', 'role': 'developer', 'iat': 1792834860, 'exp': 1893456000})}.ZGVtby1zaWduYXR1cmU';
  final paths = [
    '/catalog/products',
    '/profile',
    '/checkout',
    '/inventory/stock',
    '/notifications',
    '/catalog/products/sku_1042',
  ];
  for (var i = 0; i < count; i++) {
    final path = paths[i % paths.length];
    final error = i % 7 == 3;
    final cancelled = i % 11 == 7;
    final id = session.startRequest(
      RequestSnapshot(
        method: path == '/checkout' ? 'POST' : 'GET',
        uri: Uri.parse(
          'https://api.example.test$path${i % 3 == 0 ? '?page=1&api_key=demo-secret' : ''}',
        ),
        headers: {
          'authorization': ['Bearer $token'],
          'accept': ['application/json'],
          'x-request-id': ['req-$i'],
        },
        body: path == '/checkout'
            ? BodyPreview(
                kind: BodyKind.json,
                text: jsonEncode({
                  'cart_id': 'cart_2048',
                  'items': [
                    {'sku': 'sku_1042', 'quantity': 2},
                  ],
                  'access_token': 'demo-secret',
                }),
              )
            : null,
      ),
      captureSource: 'showcase-fixture',
    );
    if (id == null) continue;
    session.completeRequest(
      id,
      elapsed: Duration(milliseconds: [84, 126, 412, 1204, 63, 219][i % 6]),
      failure: cancelled
          ? const FailureSnapshot(category: FailureCategory.cancelled)
          : error
          ? const FailureSnapshot(category: FailureCategory.response)
          : null,
      response: cancelled
          ? null
          : ResponseSnapshot(
              statusCode: error ? 422 : 200,
              headers: {
                'content-type': ['application/json; charset=utf-8'],
                'cache-control': ['no-cache'],
                'set-cookie': ['session=demo-secret'],
              },
              body: BodyPreview(
                kind: BodyKind.json,
                text: jsonEncode(
                  error
                      ? {
                          'error': {
                            'type': 'VALIDATION_ERROR',
                            'message': 'One item is no longer available.',
                            'fields': [
                              {
                                'path': 'items[0].sku',
                                'reason': 'out_of_stock',
                              },
                            ],
                          },
                          'request_id': 'req-$i',
                        }
                      : {
                          'data': [
                            {
                              'id': '4d7c2482-348b-4bc5-9167-e54c45bbcd21',
                              'sku': 'sku_1042',
                              'name': 'Studio headphones',
                              'price': 149.90,
                              'currency': 'EUR',
                              'in_stock': true,
                              'variants': [
                                {'color': 'Graphite', 'stock': 24},
                                {'color': 'Cloud', 'stock': 8},
                              ],
                              'metadata': {
                                'created_at': started.toIso8601String(),
                                'updated_timestamp': 1792834860,
                                'url': 'https://shop.example.test/products/sku_1042?token=demo-secret',
                                'encoded_config': base64.encode(
                                  utf8.encode(
                                    '{"theme":"dark","password":"demo-secret"}',
                                  ),
                                ),
                              },
                            },
                            {
                              'id': 'product_2049',
                              'name': 'Compact keyboard',
                              'price': 89.0,
                              'in_stock': false,
                              'variants': <Object?>[],
                              'discount': null,
                            },
                          ],
                          'pagination': {
                            'page': 1,
                            'per_page': 20,
                            'total': 128,
                            'has_more': true,
                          },
                          'auth': {'accessToken': token},
                          'meta': {
                            'request_id': 'req-$i',
                            'generated_at': started.toIso8601String(),
                          },
                        },
                ),
              ),
            ),
    );
  }
}
