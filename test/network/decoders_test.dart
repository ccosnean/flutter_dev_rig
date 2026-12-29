import 'dart:convert';

import 'package:flutter_dev_rig/headless.dart';
import 'package:flutter_test/flutter_test.dart';

String base64Text(String text) => base64.encode(utf8.encode(text));
String base64Json(Object? json) =>
    base64Url.encode(utf8.encode(jsonEncode(json))).replaceAll('=', '');
String token([Map<String, Object?> claims = const {'sub': 'ada'}]) =>
    '${base64Json({'alg': 'HS256'})}.${base64Json(claims)}.c2ln';

const none = RedactionPolicy.none();

/// The decoded JSON of a header, or null when it isn't decoded.
Object? header(String name, Object value) {
  final decoded = recognizeHeader(
    name,
    value is List<String> ? value : [value as String],
    policy: none,
  )?.decode?.call();
  return decoded == null ? null : jsonDecode(decoded.text);
}

String? reading(String name, String value) =>
    recognizeHeader(name, [value], policy: none)?.reading;

DecodedValue? decode(Object? value, {String key = '', RedactionPolicy? as}) =>
    recognizeValue(value, key: key, policy: as ?? none)?.decode?.call();

void main() {
  group('credentials', () {
    test('Basic', () {
      expect(header('Authorization', 'Basic ${base64Text('ada:pass:word')}'), {
        'username': 'ada',
        'password': 'pass:word',
      });
      expect(
        header(
          'proxy-authorization',
          'basic ${base64.encode(latin1.encode('ada:café'))}',
        ),
        {'username': 'ada', 'password': 'café'},
      );
      // Words that happen to be valid Base64.
      expect(header('x-tier', 'Basic plan'), isNull);
      expect(decode('Basic plan'), isNull);
    });

    test('tokens after any scheme', () {
      for (final scheme in ['Bearer ', 'DPoP ', 'Token ', '']) {
        final value = recognizeHeader('authorization', ['$scheme${token()}'])!;
        expect(value.kind, RecognizedKind.jwt, reason: scheme);
        expect(value.action, 'Decode JWT');
        expect(jsonDecode(value.decode!().text), {
          'header': {'alg': 'HS256'},
          'claims': {'sub': 'ada'},
        });
      }
      expect(header('authorization', 'Bearer opaque-token=='), isNull);
      expect(header('authorization', 'Bearer rt_8f3a'), isNull);
    });

    test('a token says whether it expired', () {
      DateTime from(Duration offset) => DateTime.now().add(offset);
      String? note(DateTime expires) =>
          decode(token({'exp': expires.millisecondsSinceEpoch ~/ 1000}))!.note;
      expect(
        note(from(const Duration(minutes: -5, seconds: -2))),
        startsWith('Expired 5 min'),
      );
      expect(
        note(from(const Duration(days: 2, minutes: 1))),
        startsWith('Expires in 2 days'),
      );
      expect(decode(token())!.note, isNot(contains('xpire')));
    });

    test('signatures and digests', () {
      expect(
        header(
          'authorization',
          'AWS4-HMAC-SHA256 '
              'Credential=AKIDEXAMPLE/20261024/eu-central-1/s3/aws4_request, '
              'SignedHeaders=host;x-amz-date, Signature=fe5f80',
        ),
        {
          'algorithm': 'AWS4-HMAC-SHA256',
          'access_key_id': 'AKIDEXAMPLE',
          'date': '2026-10-24',
          'region': 'eu-central-1',
          'service': 's3',
          'signed_headers': ['host', 'x-amz-date'],
          'signature': 'fe5f80',
        },
      );
      expect(
        header(
          'authorization',
          'Digest username="ada", realm="a, b", uri="/x?y=1", nc=00000001',
        ),
        {
          'scheme': 'Digest',
          'username': 'ada',
          'realm': 'a, b',
          'uri': '/x?y=1',
          'nc': '00000001',
        },
      );
    });

    test('challenges', () {
      expect(
        header(
          'www-authenticate',
          'Bearer realm="shop", error="invalid_token", '
              r'error_description="The \"access\" token expired"',
        ),
        {
          'scheme': 'Bearer',
          'realm': 'shop',
          'error': 'invalid_token',
          'error_description': 'The "access" token expired',
        },
      );
      expect(header('www-authenticate', 'Negotiate, Basic realm="shop"'), [
        {'scheme': 'Negotiate'},
        {'scheme': 'Basic', 'realm': 'shop'},
      ]);
      expect(header('www-authenticate', 'Negotiate oYG2MIGzoAMK=='), isNull);
      expect(header('www-authenticate', 'Basic'), isNull);
    });
  });

  group('cookies', () {
    test('sent', () {
      expect(header('cookie', 'sid=a=b; prefs=%7B%22dark%22%3Atrue%7D; x='), {
        'sid': 'a=b',
        'prefs': '{"dark":true}',
        'x': '',
      });
      expect(header('cookie', ['a=1; b=2', 'a=3']), {
        'a': ['1', '3'],
        'b': '2',
      });
    });

    test('received', () {
      const first =
          'sid=abc; Expires=Sat, 24 Oct 2026 07:43:00 GMT; '
          'Max-Age=3600; Path=/; Secure; HttpOnly';
      final cookie = {
        'name': 'sid',
        'value': 'abc',
        'Expires': 'Sat, 24 Oct 2026 07:43:00 GMT',
        'Max-Age': 3600,
        'Path': '/',
        'Secure': true,
        'HttpOnly': true,
      };
      expect(header('set-cookie', first), cookie);
      expect(header('Set-Cookie', [first, 'theme=dark']), [
        cookie,
        {'name': 'theme', 'value': 'dark'},
      ]);
      // What they decode to can be read further.
      expect(
        recognizeValue(cookie['Expires'], key: 'Expires')!.kind,
        RecognizedKind.httpDate,
      );
      expect(
        recognizeValue(3600, key: 'Max-Age')!.reading,
        '3600 seconds is 1 h',
      );
    });
  });

  test('other headers with parts', () {
    expect(
      header(
        'traceparent',
        '00-4bf92f3577b34da6a3ce929d0e0e4736-00f067aa0ba902b7-01',
      ),
      {
        'version': '00',
        'trace_id': '4bf92f3577b34da6a3ce929d0e0e4736',
        'parent_id': '00f067aa0ba902b7',
        'sampled': true,
      },
    );
    expect(
      header(
        'x-amzn-trace-id',
        'Root=1-6bd2b3c4-abcdef012345678912345678;Sampled=1',
      ),
      {
        'Root': '1-6bd2b3c4-abcdef012345678912345678',
        'Sampled': '1',
        'started_at': '2027-04-29T03:51:32.000Z',
      },
    );
    expect(header('baggage', 'user=ada%20e,release=2.4.1;x=1'), {
      'user': 'ada e',
      'release': '2.4.1',
    });
    expect(
      header(
        'link',
        '<https://a.test/?page=2>; rel="next", <https://a.test/?page=9>; rel=last',
      ),
      [
        {'url': 'https://a.test/?page=2', 'rel': 'next'},
        {'url': 'https://a.test/?page=9', 'rel': 'last'},
      ],
    );
    expect(
      header(
        'content-disposition',
        'attachment; filename="a;b.csv"; '
            "filename*=UTF-8''comenzi%20%C8%99i%20plăți.csv",
      ),
      // Not valid, so it stays as it was sent.
      {'type': 'attachment', 'filename': 'comenzi%20%C8%99i%20plăți.csv'},
    );
    expect(
      header(
        'content-disposition',
        "attachment; filename=x.csv; filename*=UTF-8''comenzi%20%C8%99i.csv",
      ),
      {'type': 'attachment', 'filename': 'comenzi și.csv'},
    );
    expect(header('content-disposition', 'inline'), isNull);
    expect(
      header('server-timing', 'cache;desc="Hit, warm";dur=0.4, db;dur=53'),
      [
        {'name': 'cache', 'desc': 'Hit, warm', 'dur': 0.4},
        {'name': 'db', 'dur': 53},
      ],
    );
    expect(
      header(
        'content-security-policy',
        "default-src 'self'; img-src * data:; upgrade-insecure-requests",
      ),
      {
        'default-src': ["'self'"],
        'img-src': ['*', 'data:'],
        'upgrade-insecure-requests': true,
      },
    );
    expect(header('content-md5', 'XUFAKrxLKna5cZ2REBfFkg=='), {
      'md5': '5d41402abc4b2a76b9719d911017c592',
    });
    expect(header('content-digest', 'md5=:XUFAKrxLKna5cZ2REBfFkg==:'), {
      'md5': '5d41402abc4b2a76b9719d911017c592',
    });
    expect(
      header('x-goog-hash', [
        'crc32c=n03x6A==',
        'md5=XUFAKrxLKna5cZ2REBfFkg==',
      ]),
      {'crc32c': '9f4df1e8', 'md5': '5d41402abc4b2a76b9719d911017c592'},
    );
  });

  test('dates, lifetimes and sizes are read in place', () {
    for (final date in [
      'Sat, 24 Oct 2026 07:43:00 GMT',
      'Sat, 24-Oct-2026 07:43:00 GMT',
      '20261024T074300Z',
      '2026-10-24T07:43:00Z',
    ]) {
      expect(
        reading('date', date),
        startsWith('2026-10-24T07:43:00.000Z\nLocal: '),
        reason: date,
      );
    }
    expect(
      reading('x-ratelimit-reset', '1792834860'),
      startsWith('2026-10-24'),
    );
    expect(reading('date', 'Sat, 24 Foo 2026 07:43:00 GMT'), isNull);
    expect(reading('retry-after', '120'), '120 seconds is 2 min');
    expect(reading('retry-after', '30'), isNull);
    expect(reading('age', '5400'), '5400 seconds is 1 h 30 min');
    expect(
      reading('cache-control', 'public, max-age=300, s-maxage=86400'),
      'max-age is 5 min\ns-maxage is 1 day',
    );
    expect(reading('cache-control', 'no-store'), isNull);
    expect(
      reading('strict-transport-security', 'max-age=31536000; preload'),
      'max-age is 365 days',
    );
    expect(reading('content-length', '48213'), '48213 bytes is 47.1 KiB');
    expect(reading('content-length', '512'), isNull);
    // Only headers give these names a fixed meaning.
    expect(recognizeValue(72, key: 'age'), isNull);
    expect(recognizeValue(48213, key: 'content_length'), isNull);
  });

  test('ordinary headers have nothing to decode', () {
    const ordinary = {
      'accept': 'application/json, text/plain, */*',
      'accept-encoding': 'gzip, deflate, br',
      'content-type': 'multipart/form-data; boundary=demo',
      'etag': 'W/"33a64df551425fcc55e4d42a148795d9f25f89d4"',
      'user-agent': 'Shop/2.4.1 (iOS 26.2; iPhone18,1)',
      'server': 'nginx/1.27.0',
      'vary': 'Origin, Accept-Encoding',
      'x-request-id': 'req-8f3a9c1b2d4e',
      'x-api-key': 'demo-key-0123456789abcdef',
      'location': '/v1/orders/42',
      'origin': 'https://shop.example',
    };
    for (final MapEntry(:key, :value) in ordinary.entries) {
      final found = recognizeHeader(key, [value], policy: none);
      expect(found?.decode ?? found?.reading, isNull, reason: key);
    }
  });

  test('redacted headers have nothing to decode', () {
    final safe = CaptureSanitizer().headers({
      'authorization': 'Basic ${base64Text('ada:secret')}',
      'proxy-authorization': 'Bearer ${token()}',
      'cookie': 'sid=secret',
      'set-cookie': ['sid=secret; Path=/', 'b=secret'],
      'x-forwarded-authorization': 'Basic ${base64Text('ada:secret')}',
      'link': '<${'a' * 9000}>',
    });
    for (final MapEntry(:key, :value) in safe.entries) {
      expect(recognizeHeader(key, value), isNull, reason: '$key: $value');
    }
    final marker = CaptureSanitizer().headers({'x-device': token()});
    final about = recognizeHeader('x-device', marker['x-device']!)!;
    expect(about.action, 'About token');
    expect(about.decode!().text, contains('Claims are not retained'));
  });

  test('several values are decoded one by one', () {
    final jwt = token();
    expect(header('x-token', [jwt, 'plain']), [jwt, 'plain']);
    expect(header('vary', ['Origin', 'Accept']), isNull);
  });

  group('values in values', () {
    test('URLs', () {
      expect(
        jsonDecode(
          decode(
            'https://a.test/b%20c?next=%2Fcart%3Fx%3D1&tag=a&tag=b#t=1&u=2',
          )!.text,
        ),
        {
          'scheme': 'https',
          'host': 'a.test',
          'path': '/b c',
          'query': {
            'next': '/cart?x=1',
            'tag': ['a', 'b'],
          },
          'fragment': {'t': '1', 'u': '2'},
        },
      );
      expect(jsonDecode(decode('shop://callback?code=42')!.text)['query'], {
        'code': '42',
      });
      expect(header('location', '/login?next=%2Fcart'), {
        'path': '/login',
        'query': {'next': '/cart'},
      });
      expect(
        recognizeValue('https://a.test/plain', policy: none)!.decode,
        isNull,
      );
      expect(
        decode('https://a.test/?token=secret', as: RedactionPolicy())!.text,
        isNot(contains('secret')),
      );
    });

    test('JSON and escaped text', () {
      expect(decode('{"a": [1]}')!.text, '{"a": [1]}');
      expect(decode('{}'), isNull);
      expect(decode('[draft] title [1]'), isNull);
      expect(decode('caf%C3%A9')!.text, 'café');
      expect(decode('100% sure'), isNull);
      expect(decode('50%off'), isNull);
      expect(jsonDecode(decode('a=1&b=x%20y&a=2')!.text), {
        'a': ['1', '2'],
        'b': 'x y',
      });
      expect(decode('a=1'), isNull);
    });

    test('Base64 in both alphabets', () {
      expect(decode(base64Json({'user': 'ada'}))!.text, '{"user":"ada"}');
      expect(
        decode(base64Text('order:ord_7Q2M:v1'))!.text,
        'order:ord_7Q2M:v1',
      );
      expect(
        decode(
          base64Text('{"password":"secret","a":1}'),
          key: 'encoded',
          as: RedactionPolicy(),
        )!.text,
        isNot(contains('secret')),
      );
      expect(decode('eyJub3QganNvbg'), isNull);
      expect(decode('administrator'), isNull);
      expect(decode('4d7c2482348b4bc59167e54c45bbcd21'), isNull);
    });

    test('binary data shows its type and first bytes', () {
      final png = [0x89, 0x50, 0x4e, 0x47, for (var i = 0; i < 96; i++) i];
      final value = base64.encode(png);
      for (final text in [
        recognizeValue(value, key: 'image_base64', policy: none)!,
        recognizeValue('data:image/png;base64,$value', policy: none)!,
      ].map((value) => value.decode!().text)) {
        final json = jsonDecode(text) as Map;
        expect(json['type'], 'PNG image');
        expect(json['bytes'], 100);
        expect(json['hex'], allOf(startsWith('89 50 4e 47 00'), endsWith('…')));
      }
      expect(
        decode(value, key: 'image_base64', as: RedactionPolicy())!.text,
        isNot(contains('hex')),
      );
    });
  });
}
