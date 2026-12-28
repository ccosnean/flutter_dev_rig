import 'dart:async';

import 'package:dio/dio.dart';
import 'package:dio_dev_rig/dio_dev_rig.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';
import 'package:network_dev_rig/network_dev_rig.dart';

import 'sample_traffic.dart';

void main() => runApp(const DevRigShowcase());

class DevRigShowcase extends StatefulWidget {
  const DevRigShowcase({this.loadSamples = true, super.key});
  final bool loadSamples;
  @override
  State<DevRigShowcase> createState() => _DevRigShowcaseState();
}

class _DevRigShowcaseState extends State<DevRigShowcase> {
  final _session = NetworkSession(
    captureEnabled: true,
    redactionPolicy: const RedactionPolicy.none(),
    limits: SessionLimits(maxRecords: 1500, maxRetainedBytes: 32 * 1024 * 1024),
  );
  late final Dio _dio;
  var _dark = true;
  var _running = false;

  @override
  void initState() {
    super.initState();
    _dio = Dio(
      BaseOptions(
        baseUrl: const String.fromEnvironment(
          'DEV_RIG_DEMO_URL',
          defaultValue: 'http://localhost:6061',
        ),
        connectTimeout: const Duration(seconds: 3),
        receiveTimeout: const Duration(seconds: 5),
      ),
    )..interceptors.add(DevRigDioInterceptor(session: _session));
    if (widget.loadSamples) loadSampleTraffic(_session);
  }

  @override
  void dispose() {
    _dio.close(force: true);
    _session.close();
    super.dispose();
  }

  Future<void> _run(BuildContext context, {bool parallel = false}) async {
    if (_running) return;
    setState(() => _running = true);
    _session.resumeCapture();
    var receivedResponse = false;
    Future<void> get(String path) async {
      try {
        await _dio.get<Object?>(
          path,
          options: Options(
            headers: {'Authorization': 'Bearer demo-only-secret'},
          ),
        );
        receivedResponse = true;
      } on DioException catch (error) {
        receivedResponse |= error.response != null;
      }
    }

    try {
      if (parallel) {
        await Future.wait([
          for (var i = 0; i < 20; i++) get('/catalog/products?page=$i'),
        ]);
      } else {
        await get('/catalog/products?api_key=demo-query-secret');
        await get('/profile');
        try {
          await _dio.post<Object?>(
            '/checkout',
            data: {
              'items': [1, 2],
              'password': 'demo-body-secret',
            },
          );
        } on DioException catch (error) {
          receivedResponse |= error.response != null;
        }
        for (final path in ['/unavailable', '/slow', '/redirect', '/large']) {
          await get(path);
        }
        try {
          await _dio.get<List<int>>(
            '/binary',
            options: Options(responseType: ResponseType.bytes),
          );
        } on DioException catch (error) {
          receivedResponse |= error.response != null;
        }
        final token = CancelToken();
        final cancellation = Timer(
          const Duration(milliseconds: 150),
          () => token.cancel(),
        );
        try {
          await _dio.get<Object?>('/slow', cancelToken: token);
        } on DioException {
          /* Expected cancellation. */
        } finally {
          cancellation.cancel();
        }
      }
      if (!receivedResponse && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Local API unavailable. Run: dart run tools/demo_server.dart (port 6061).',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _running = false);
    }
  }

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '$devRigName inspector',
    debugShowCheckedModeBanner: false,
    theme: DevRigTheme.light(),
    darkTheme: DevRigTheme.dark(),
    themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
    home: Builder(
      builder: (context) => NetworkInspectorScreen(
        session: _session,
        endpointRules: [
          EndpointRule(
            pattern: RegExp(r'^/catalog/products/[^/]+$'),
            template: '/catalog/products/:id',
          ),
        ],
        actions: [
          IconButton(
            tooltip: _dark ? 'Use light theme' : 'Use dark theme',
            onPressed: () => setState(() => _dark = !_dark),
            icon: Icon(
              _dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Showcase traffic',
            enabled: !_running,
            icon: _running
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.science_outlined),
            onSelected: (value) {
              if (value == 'sample') {
                _session.resumeCapture();
                loadSampleTraffic(_session);
              }
              if (value == 'real') unawaited(_run(context));
              if (value == 'parallel') unawaited(_run(context, parallel: true));
              if (value == 'stress') {
                _session.resumeCapture();
                loadSampleTraffic(_session, count: 1200);
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'sample',
                child: Text('Load sample traffic (synthetic)'),
              ),
              PopupMenuItem(
                value: 'real',
                child: Text('Run real local HTTP requests'),
              ),
              PopupMenuItem(
                value: 'parallel',
                child: Text('Run 20 parallel local requests'),
              ),
              PopupMenuItem(
                value: 'stress',
                child: Text('Add 1,200 synthetic records'),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}
