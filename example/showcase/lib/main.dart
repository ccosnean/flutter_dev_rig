import 'dart:async';

import 'package:app_network_core/app_network_core.dart';
import 'package:app_network_dio/app_network_dio.dart';
import 'package:app_network_flutter/app_network_flutter.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import 'sample_traffic.dart';

void main() => runApp(const AppNetworkShowcase());

class AppNetworkShowcase extends StatefulWidget {
  const AppNetworkShowcase({this.loadSamples = true, super.key});
  final bool loadSamples;
  @override
  State<AppNetworkShowcase> createState() => _AppNetworkShowcaseState();
}

class _AppNetworkShowcaseState extends State<AppNetworkShowcase> {
  final _session = AppNetworkSession(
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
          'APPNETWORK_DEMO_URL',
          defaultValue: 'http://localhost:6061',
        ),
        connectTimeout: const Duration(seconds: 3),
        receiveTimeout: const Duration(seconds: 5),
      ),
    )..interceptors.add(AppNetworkDioInterceptor(session: _session));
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
    title: '$appNetworkName inspector',
    debugShowCheckedModeBanner: false,
    theme: AppNetworkTheme.light(),
    darkTheme: AppNetworkTheme.dark(),
    themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
    home: Builder(
      builder: (context) => AppNetworkInspector(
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
