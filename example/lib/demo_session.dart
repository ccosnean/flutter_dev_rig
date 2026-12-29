/// A made-up shopping session, for demos, tests and screenshots. It's recorded
/// directly and nothing is sent. All hosts, people and tokens are fake.
library;

import 'dart:convert';
import 'dart:math';

import 'package:flutter_dev_rig/headless.dart';

/// Groups the calls that differ only by an ID.
final demoEndpointRules = [
  for (final template in [
    '/v1/products/:sku',
    '/v1/products/:sku/reviews',
    '/v1/cart/items/:id',
    '/v1/orders/:id/tracking',
  ])
    EndpointRule(
      pattern: RegExp('^${template.replaceAll(RegExp(':[a-z]+'), '[^/]+')}\$'),
      template: template,
    ),
];

Future<void>? _playing;

/// Records the calls as they would happen, over about 20 seconds.
Future<void> playDemoSession(NetworkSession session) =>
    _playing ??= Future.wait([
      for (final call in _calls(DateTime.now())) _play(session, call),
    ]).whenComplete(() => _playing = null);

Future<void> _play(NetworkSession session, _Call call) async {
  await Future<void>.delayed(call.at);
  final id = session.startRequest(call.request, captureSource: 'demo');
  if (id == null || call.isPending) return;
  await Future<void>.delayed(call.took);
  _complete(session, id, call);
}

/// Records all calls at once, as if the last one had just started.
///
/// Pass the [clock] of the session to give the calls their own times. A [count]
/// above the 27 calls repeats them.
void loadDemoSession(NetworkSession session, {DemoClock? clock, int? count}) {
  final length = _calls(DateTime.now()).last.at;
  final perRound = _calls(DateTime.now()).length;
  final total = count ?? perRound;
  final rounds = (total / perRound).ceil();
  final start = (clock?.now() ?? DateTime.now()).subtract(length * rounds);
  for (var round = 0; round < rounds; round++) {
    final roundStart = start.add(length * round);
    for (final call in _calls(roundStart).take(total - round * perRound)) {
      final startedAt = roundStart.add(call.at);
      clock?._fixed = startedAt;
      final id = session.startRequest(call.request, captureSource: 'demo');
      if (id == null || call.isPending) continue;
      clock?._fixed = startedAt.add(call.took);
      _complete(session, id, call);
    }
  }
  clock?._fixed = null;
}

void _complete(NetworkSession session, String id, _Call call) =>
    session.completeRequest(
      id,
      response: call.response,
      failure: call.failure,
      elapsed: call.took,
    );

/// The real time, except while [loadDemoSession] records the past.
class DemoClock {
  DemoClock([this._realNow = DateTime.now]);

  final DateTime Function() _realNow;
  DateTime? _fixed;

  DateTime now() => _fixed ?? _realNow();
}

class _Call {
  _Call(
    int at,
    int took,
    this.request, {
    this.response,
    FailureCategory? failure,
    String? message,
  }) : at = Duration(milliseconds: at),
       took = Duration(milliseconds: took),
       failure = failure == null
           ? null
           : FailureSnapshot(category: failure, message: message);

  /// Time since the start of the session.
  final Duration at;
  final Duration took;
  final RequestSnapshot request;
  final ResponseSnapshot? response;
  final FailureSnapshot? failure;

  bool get isPending => response == null && failure == null;
}

const _api = 'https://api.shop.example';
const _auth = 'https://auth.shop.example';

/// The story: sign in, browse, search, fill the cart, let the token expire at
/// checkout, refresh it, pay, and follow the order over a bad connection.
List<_Call> _calls(DateTime start) {
  DateTime after(int seconds) => start.toUtc().add(Duration(seconds: seconds));
  int epoch(DateTime time) => time.millisecondsSinceEpoch ~/ 1000;
  const day = 24 * 60 * 60;

  String accessToken({required int issued, required int lifetime}) => _jwt(
    {'alg': 'RS256', 'typ': 'JWT', 'kid': 'demo-key-1'},
    {
      'iss': _auth,
      'aud': 'shop-api',
      'sub': _userId,
      'scope': 'profile cart orders',
      'roles': ['customer', 'beta'],
      'iat': epoch(after(issued)),
      'nbf': epoch(after(issued)),
      'exp': epoch(after(issued + lifetime)),
    },
  );
  // Expires just before the first checkout.
  final firstToken = accessToken(issued: 0, lifetime: 11);
  final secondToken = accessToken(issued: 12, lifetime: 3600);
  final idToken = _jwt(
    {'alg': 'ES256', 'typ': 'JWT', 'kid': 'demo-key-2'},
    {
      'iss': _auth,
      'aud': 'shop-app',
      'sub': _userId,
      'name': 'Ada Example',
      'email': 'ada@shop.example',
      'email_verified': true,
      'auth_time': epoch(after(0)),
      'iat': epoch(after(0)),
      'exp': epoch(after(3600)),
    },
  );
  final deviceToken = _jwt(
    {'alg': 'HS256', 'typ': 'JWT'},
    {
      'device': 'iPhone18,1',
      'push': true,
      'iat': epoch(after(-30 * day)),
      'exp': epoch(after(335 * day)),
    },
  );
  final paymentToken = [
    _base64Json({
      'alg': 'RSA-OAEP-256',
      'enc': 'A256GCM',
      'typ': 'JWT',
      'kid': 'payments-2026',
    }),
    _noise(1, 64),
    _noise(2, 12),
    _noise(3, 48),
    _noise(4, 16),
  ].join('.');

  RequestSnapshot request(
    String method,
    String url, {
    String? token,
    Map<String, String> headers = const {},
    BodyPreview? body,
  }) => RequestSnapshot(
    method: method,
    uri: Uri.parse(url),
    headers: _headers({
      'accept': 'application/json',
      'user-agent': 'Shop/2.4.1 (iOS 26.2; iPhone18,1)',
      if (token != null) ...{
        'authorization': 'Bearer $token',
        'traceparent':
            '00-${_hexNoise(url.length, 16)}-${_hexNoise(url.length + 1, 8)}-01',
        'cookie': 'sid=demo-session; prefs=%7B%22theme%22%3A%22dark%22%2C%22currency%22%3A%22EUR%22%7D',
      },
      if (body?.kind == BodyKind.json) 'content-type': 'application/json',
      ...headers,
    }),
    body: body,
  );

  Map<String, Object?> checkout({required int quantity}) => {
    'cart_id': 'cart_2048',
    'items': [
      {'sku': 'sku_1042', 'quantity': quantity},
    ],
    'deliver_on': _date(after(3 * day)),
    'payment_token': paymentToken,
  };

  return [
    _Call(
      0,
      126,
      request(
        'GET',
        '$_api/v1/config',
        headers: {
          'x-api-key': 'demo-key',
          // What the app says about itself, as Base64 without padding.
          'x-client-info': _base64Json({
            'app': 'shop',
            'build': 87,
            'os': 'iOS',
          }),
        },
      ),
      response: _json(
        200,
        {
          'min_version': '2.1.0',
          'maintenance': false,
          'features': {'new_checkout': true, 'reviews': true, 'chat': null},
          'encoded_theme': _base64Text('{"accent":"#4c6fff","radius":12}'),
          'updated_at': after(-2 * day).toIso8601String(),
        },
        headers: {
          'etag': '"cfg-218"',
          'cache-control': 'max-age=300, stale-while-revalidate=86400',
          'last-modified': _httpDate(after(-2 * day)),
          'strict-transport-security': 'max-age=31536000; includeSubDomains',
          'content-security-policy':
              "default-src 'self'; img-src 'self' https://img.shop.example",
        },
      ),
    ),
    _Call(
      180,
      342,
      request(
        'POST',
        '$_auth/oauth/token',
        headers: {
          'authorization': 'Basic ${_base64Text('shop-app:demo-secret')}',
          'content-type': 'application/x-www-form-urlencoded',
        },
        body: _formBody({
          'grant_type': 'password',
          'username': 'ada@shop.example',
          'password': 'demo-password',
          'scope': 'profile cart orders',
        }),
      ),
      response: _json(
        200,
        {
          'token_type': 'Bearer',
          'access_token': firstToken,
          'id_token': idToken,
          'refresh_token': 'rt_${_noise(5, 24)}',
          'expires_in': 11,
          'issued_at': epoch(after(0)),
        },
        headers: {'cache-control': 'no-store'},
        cookies: [
          'sid=demo-session; Path=/; HttpOnly; Secure; SameSite=Lax',
          'prefs=%7B%22theme%22%3A%22dark%22%2C%22currency%22%3A%22EUR%22%7D; '
              'Path=/; Max-Age=2592000; Expires=${_httpDate(after(30 * day))}',
        ],
      ),
    ),
    _Call(
      560,
      88,
      request('GET', '$_api/v1/me', token: firstToken),
      response: _json(200, {
        'id': _userId,
        'name': 'Ada Example',
        'email': 'ada@shop.example',
        'birth_date': '1990-12-10',
        'created_at': 1609495200,
        'last_login_at': after(-day).millisecondsSinceEpoch,
        'avatar_url': 'https://img.shop.example/avatars/ada.webp',
        'address': {'city': 'Cluj-Napoca', 'country': 'RO', 'line2': null},
        'preferences': {'currency': 'EUR', 'newsletter': false},
      }),
    ),
    _Call(
      570,
      214,
      request(
        'GET',
        '$_api/v1/products?category=audio&sort=popular&page=1',
        token: firstToken,
      ),
      response: _json(
        200,
        {
          'data': [
            for (final (sku, name, price, stock) in [
              ('sku_1042', 'Studio headphones', 149.9, 32),
              ('sku_1077', 'Travel earbuds', 79.5, 0),
              ('sku_1103', 'Desk speaker', 219.0, 7),
            ])
              {
                'sku': sku,
                'name': name,
                'price': price,
                'in_stock': stock > 0,
                'stock': stock,
                'image_url': 'https://img.shop.example/products/$sku.webp',
              },
          ],
          'page': {'number': 1, 'size': 3, 'total': 128, 'has_more': true},
        },
        headers: {
          'link':
              '<$_api/v1/products?category=audio&page=2>; rel="next", '
              '<$_api/v1/products?category=audio&page=43>; rel="last"',
          'server-timing': 'cache;desc="Miss";dur=0.4, db;dur=148.2',
          'x-ratelimit-remaining': '58',
          'x-ratelimit-reset': '${epoch(after(60))}',
        },
      ),
    ),
    _Call(
      580,
      61,
      request(
        'GET',
        '$_api/v1/cart',
        token: firstToken,
        headers: {'if-none-match': '"cart-17"'},
      ),
      response: ResponseSnapshot(
        statusCode: 304,
        statusMessage: 'Not Modified',
        headers: _headers({'etag': '"cart-17"'}),
      ),
    ),
    _Call(
      830,
      143,
      request(
        'GET',
        'https://img.shop.example/products/sku_1042.webp'
            '?X-Amz-Algorithm=AWS4-HMAC-SHA256'
            '&X-Amz-Credential=AKIDEXAMPLE%2F${_date(after(0)).replaceAll('-', '')}'
            '%2Feu-central-1%2Fs3%2Faws4_request'
            '&X-Amz-Date=${_compactDate(after(0))}&X-Amz-Expires=900',
        headers: {'accept': 'image/webp,image/*'},
      ),
      response: ResponseSnapshot(
        statusCode: 200,
        statusMessage: 'OK',
        headers: _headers({
          'content-type': 'image/webp',
          'content-length': '48213',
          'content-md5': base64.encode([for (var i = 0; i < 16; i++) i * 13]),
          'cache-control': 'public, max-age=31536000, immutable',
        }),
        body: BodyPreview(
          kind: BodyKind.binary,
          originalSizeBytes: 48213,
          unavailableReason: 'Binary content is not decoded.',
        ),
      ),
    ),
    // Typing on cancels the previous search.
    _Call(
      2600,
      380,
      request('GET', '$_api/v1/search?q=hea', token: firstToken),
      failure: FailureCategory.cancelled,
      message: 'The request was cancelled by a newer search.',
    ),
    _Call(
      2990,
      231,
      request('GET', '$_api/v1/search?q=headphones', token: firstToken),
      response: _json(200, {
        'query': 'headphones',
        'took_ms': 12,
        'hits': [
          {'sku': 'sku_1042', 'score': 9.81, 'match': 'Studio headphones'},
          {'sku': 'sku_1077', 'score': 4.02, 'match': 'Travel earbuds'},
        ],
        'suggestions': <Object?>[],
      }),
    ),
    // One of each kind of value that Dev Rig recognizes.
    _Call(
      4700,
      97,
      request('GET', '$_api/v1/products/sku_1042', token: firstToken),
      response: _json(200, {
        'id': '4d7c2482-348b-4bc5-9167-e54c45bbcd21',
        'name': 'Studio headphones',
        'price': 149.9,
        'in_stock': true,
        'discount': null,
        'released_on': '2026-03-14',
        'updated_at': after(-3 * 3600).toIso8601String(),
        'restock_at': '2027-01-12T08:30:00+02:00',
        'created_at': 1771999200,
        'viewed_timestamp': after(4).millisecondsSinceEpoch,
        'manual_url':
            'https://shop.example/open?file=manuals%2Fsku_1042.pdf&lang=en',
        'campaign': 'utm_source=newsletter&utm_campaign=new%20in%20audio',
        'metadata': '{"supplier":{"id":88,"country":"DE"},"fragile":true}',
        'encoded_specs': _base64Text(
          '{"driver_mm":40,"impedance_ohm":32,"wireless":true}',
        ),
        'thumbnail_base64': base64.encode([
          0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, // A PNG header.
          for (var i = 0; i < 40; i++) i * 37 % 256,
        ]),
        'share_token': _jwt(
          {'alg': 'HS256', 'typ': 'JWT'},
          {'sku': 'sku_1042', 'ref': 'ada', 'exp': epoch(after(7 * day))},
        ),
        'variants': [
          {'color': 'Graphite', 'stock': 24},
          {'color': 'Cloud', 'stock': 8},
        ],
      }),
    ),
    _Call(
      4710,
      173,
      request(
        'GET',
        '$_api/v1/products/sku_1042/reviews?limit=2',
        token: firstToken,
      ),
      response: _json(200, [
        {
          'rating': 5,
          'title': 'Încă le port 🎧',
          'text': 'Comfortable for a full day.\nThe case is great too.',
          'created_at': after(-9 * day).toIso8601String(),
        },
        {
          'rating': 3,
          'title': 'Good, but heavy',
          'text': null,
          'created_at': after(-31 * day).toIso8601String(),
        },
      ]),
    ),
    _Call(
      6900,
      134,
      request(
        'POST',
        '$_api/v1/cart/items',
        token: firstToken,
        headers: {'idempotency-key': '0f8b3a52-6f0e-4d59-8a55-2c1f4bb7a9d0'},
        body: _jsonBody({'sku': 'sku_1042', 'quantity': 2}),
      ),
      response: _json(
        201,
        {
          'id': 1,
          'sku': 'sku_1042',
          'quantity': 2,
          'added_at': after(7).toIso8601String(),
        },
        headers: {'location': '/v1/cart/items/1'},
      ),
    ),
    _Call(
      7400,
      58,
      request(
        'POST',
        'https://events.shop.example/v1/batch',
        headers: {'x-device-token': deviceToken},
        body: _jsonBody({
          'sent_at': after(7).millisecondsSinceEpoch,
          'events': [
            for (final (index, name) in [
              'product_viewed',
              'reviews_opened',
              'added_to_cart',
            ].indexed)
              {
                'name': name,
                'timestamp': after(5 + index).millisecondsSinceEpoch,
              },
          ],
          'context_base64': _base64Text('{"screen":"product","ab":"B"}'),
        }),
      ),
      response: _json(202, {'accepted': 3}),
    ),
    _Call(
      8300,
      102,
      request(
        'PATCH',
        '$_api/v1/cart/items/1',
        token: firstToken,
        body: _jsonBody({'quantity': 9}),
      ),
      response: _json(200, {'id': 1, 'sku': 'sku_1042', 'quantity': 9}),
    ),
    _Call(
      9500,
      1840,
      request('GET', '$_api/v1/shipping/rates?country=RO', token: firstToken),
      response: _json(200, {
        'rates': [
          {'carrier': 'Standard', 'price': 4.9, 'eta': _date(after(4 * day))},
          {'carrier': 'Express', 'price': 12.5, 'eta': _date(after(day))},
        ],
      }),
    ),
    _Call(
      9700,
      612,
      request(
        'PUT',
        '$_api/v1/me/avatar',
        token: firstToken,
        headers: {'content-type': 'multipart/form-data; boundary=demo'},
        body: BodyPreview(
          kind: BodyKind.multipart,
          text: jsonEncode({
            'crop': ['0,0,512,512'],
            '_files': '1 file(s); content and names omitted',
          }),
        ),
      ),
      response: _json(200, {
        'avatar_url': 'https://img.shop.example/avatars/ada.webp?v=2',
      }),
    ),
    _Call(
      12000,
      79,
      request(
        'POST',
        '$_api/v1/checkout',
        token: firstToken,
        body: _jsonBody(checkout(quantity: 9)),
      ),
      response: _json(
        401,
        {
          'error': 'token_expired',
          'message': 'The access token has expired.',
          'expired_at': epoch(after(11)),
        },
        headers: {
          'www-authenticate':
              'Bearer realm="shop", error="invalid_token", '
              'error_description="The access token expired"',
        },
      ),
      failure: FailureCategory.response,
    ),
    _Call(
      12100,
      298,
      request(
        'POST',
        '$_auth/oauth/token',
        headers: {'content-type': 'application/x-www-form-urlencoded'},
        body: _formBody({
          'grant_type': 'refresh_token',
          'refresh_token': 'rt_${_noise(5, 24)}',
        }),
      ),
      response: _json(
        200,
        {
          'token_type': 'Bearer',
          'access_token': secondToken,
          'refresh_token': 'rt_${_noise(6, 24)}',
          'expires_in': 3600,
          'issued_at': epoch(after(12)),
        },
        headers: {'cache-control': 'no-store'},
      ),
    ),
    _Call(
      12450,
      187,
      request(
        'POST',
        '$_api/v1/checkout',
        token: secondToken,
        body: _jsonBody(checkout(quantity: 9)),
      ),
      response: _json(422, {
        'error': 'validation_failed',
        'fields': [
          {
            'path': 'items[0].quantity',
            'reason': 'max_per_order',
            'allowed': 4,
          },
        ],
      }),
      failure: FailureCategory.response,
    ),
    _Call(
      14600,
      946,
      request(
        'POST',
        '$_api/v1/checkout',
        token: secondToken,
        body: _jsonBody(checkout(quantity: 2)),
      ),
      response: _json(
        201,
        {
          'order_id': 'ord_7Q2M',
          'status': 'paid',
          'total': {'amount': 304.7, 'currency': 'EUR'},
          'paid_at': after(15).toIso8601String(),
          'receipt_url': 'https://shop.example/receipts/ord_7Q2M',
          'payment_token': paymentToken,
        },
        headers: {'location': '/v1/orders/ord_7Q2M'},
      ),
    ),
    _Call(
      15600,
      166,
      request(
        'POST',
        '$_api/graphql',
        token: secondToken,
        body: _jsonBody({
          'operationName': 'RecentOrders',
          'query':
              r'query RecentOrders($first: Int!) { '
              r'orders(first: $first) { edges { cursor node { id } } } }',
          'variables': {'first': 2},
        }),
      ),
      response: _json(200, {
        'data': {
          'orders': {
            'edges': [
              for (final id in ['ord_7Q2M', 'ord_6P9K'])
                {
                  'cursor': _base64Text('order:$id:v1'),
                  'node': {'id': id},
                },
            ],
          },
        },
        'errors': null,
      }),
    ),
    _Call(
      16100,
      312,
      request('GET', '$_api/v1/orders/ord_7Q2M/tracking', token: secondToken),
      response: _text(
        502,
        'text/html',
        '<html>\n<head><title>502 Bad Gateway</title></head>\n'
            '<body><h1>502 Bad Gateway</h1></body>\n</html>',
      ),
      failure: FailureCategory.response,
    ),
    _Call(
      16900,
      148,
      request('GET', '$_api/v1/orders/ord_7Q2M/tracking', token: secondToken),
      response: _json(200, {
        'order_id': 'ord_7Q2M',
        'carrier': 'Express',
        'events': [
          {'status': 'packed', 'at': after(16).toIso8601String()},
          {'status': 'label_created', 'at': after(15).toIso8601String()},
        ],
      }),
    ),
    _Call(
      17100,
      74,
      request(
        'GET',
        '$_api/v1/orders/export?format=csv',
        token: secondToken,
        headers: {'accept': 'text/csv'},
      ),
      response: _text(
        200,
        'text/csv',
        'order,total,currency\nord_7Q2M,304.70,EUR\nord_6P9K,79.50,EUR\n',
        headers: {
          'content-disposition':
              'attachment; filename="orders.csv"; '
              "filename*=UTF-8''comenzi%20%C8%99i%20pl%C4%83%C8%9Bi.csv",
        },
      ),
    ),
    _Call(
      17400,
      66,
      request('DELETE', '$_api/v1/cart/items/1', token: secondToken),
      response: ResponseSnapshot(statusCode: 204, statusMessage: 'No Content'),
    ),
    _Call(
      17600,
      3000,
      request('GET', '$_api/v1/recommendations', token: secondToken),
      failure: FailureCategory.receiveTimeout,
      message: 'No data received within 3 seconds.',
    ),
    _Call(
      18200,
      12,
      request('GET', 'https://maps.shop.example/v2/pickup?near=46.77,23.59'),
      failure: FailureCategory.connection,
      message: 'Failed host lookup: maps.shop.example',
    ),
    _Call(
      19000,
      0,
      request(
        'GET',
        '$_api/v1/notifications/stream',
        token: secondToken,
        headers: {'accept': 'text/event-stream'},
      ),
    ),
  ];
}

const _userId = '7c9e6679-7425-40de-944b-e07fc1f90ae7';

Map<String, List<String>> _headers(Map<String, String> values) => {
  for (final MapEntry(:key, :value) in values.entries) key: [value],
};

BodyPreview _jsonBody(Object value) =>
    BodyPreview(kind: BodyKind.json, text: jsonEncode(value));

/// Captured forms are stored as fields rather than the encoded string.
BodyPreview _formBody(Map<String, String> fields) =>
    BodyPreview(kind: BodyKind.form, text: jsonEncode(fields));

ResponseSnapshot _json(
  int status,
  Object body, {
  Map<String, String> headers = const {},
  List<String> cookies = const [],
}) => _response(
  status,
  'application/json; charset=utf-8',
  BodyKind.json,
  jsonEncode(body),
  headers,
  cookies,
);

ResponseSnapshot _text(
  int status,
  String type,
  String body, {
  Map<String, String> headers = const {},
}) => _response(
  status,
  '$type; charset=utf-8',
  BodyKind.text,
  body,
  headers,
  const [],
);

ResponseSnapshot _response(
  int status,
  String contentType,
  BodyKind kind,
  String body,
  Map<String, String> headers,
  List<String> cookies,
) {
  final size = utf8.encode(body).length;
  return ResponseSnapshot(
    statusCode: status,
    headers: {
      ..._headers({
        'content-type': contentType,
        'content-length': '$size',
        'x-request-id': 'req-${_noise(size, 6)}',
        ...headers,
      }),
      if (cookies.isNotEmpty) 'set-cookie': cookies,
    },
    body: BodyPreview(kind: kind, text: body, originalSizeBytes: size),
  );
}

String _date(DateTime time) => time.toIso8601String().substring(0, 10);

String _compactDate(DateTime time) =>
    '${time.toIso8601String().substring(0, 19).replaceAll(RegExp('[-:]'), '')}Z';

String _httpDate(DateTime time) {
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', //
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];
  final day = '${time.day}'.padLeft(2, '0');
  return '${days[time.weekday - 1]}, $day ${months[time.month - 1]} '
      '${time.year} ${time.toIso8601String().substring(11, 19)} GMT';
}

String _base64Text(String text) => base64.encode(utf8.encode(text));

String _base64Json(Object value) =>
    base64Url.encode(utf8.encode(jsonEncode(value))).replaceAll('=', '');

String _jwt(Map<String, Object> header, Map<String, Object> claims) =>
    '${_base64Json(header)}.${_base64Json(claims)}.${_noise(7, 32)}';

/// Looks like a signature or random ID, but is the same on every run.
String _noise(int seed, int bytes) =>
    base64Url.encode(_noiseBytes(seed, bytes)).replaceAll('=', '');

String _hexNoise(int seed, int bytes) => [
  for (final byte in _noiseBytes(seed, bytes))
    byte.toRadixString(16).padLeft(2, '0'),
].join();

List<int> _noiseBytes(int seed, int count) {
  final random = Random(seed);
  return [for (var i = 0; i < count; i++) random.nextInt(256)];
}
