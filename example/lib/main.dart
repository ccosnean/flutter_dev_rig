import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';

import 'demo_session.dart';

/// Run with `flutter run --dart-define=DEV_RIG=true`.
void main() {
  // Credentials are redacted by default. This app only has fake ones, and
  // keeping them shows how they are decoded.
  DevRig.useSession(
    () => NetworkSession(
      captureEnabled: true,
      redactionPolicy: const RedactionPolicy.none(),
    ),
  );
  final dio = Dio();
  DevRig.attachDio(dio);

  runApp(
    DevRig(
      tools: () => [
        NetworkTool(endpointRules: demoEndpointRules),
        BuildInfoTool(
          // Set with --dart-define=GIT_COMMIT=$(git rev-parse --short HEAD).
          details: () => {
            'Git commit': const String.fromEnvironment('GIT_COMMIT'),
            'API': 'https://pub.dev',
          },
        ),
      ],
      child: ExampleApp(dio: dio),
    ),
  );
}

class ExampleApp extends StatelessWidget {
  const ExampleApp({required this.dio, super.key});

  final Dio dio;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Dev Rig example',
    theme: ThemeData(colorSchemeSeed: Colors.indigo),
    darkTheme: ThemeData(
      colorSchemeSeed: Colors.indigo,
      brightness: Brightness.dark,
    ),
    home: ExamplePage(dio: dio),
  );
}

/// Makes traffic to look at in Dev Rig.
class ExamplePage extends StatefulWidget {
  const ExamplePage({required this.dio, super.key});

  final Dio dio;

  @override
  State<ExamplePage> createState() => _ExamplePageState();
}

class _ExamplePageState extends State<ExamplePage> {
  var _playing = false;
  var _sending = false;
  String? _result;

  Future<void> _play() async {
    setState(() => _playing = true);
    await playDemoSession(DevRig.session);
    if (mounted) setState(() => _playing = false);
  }

  Future<void> _send() async {
    setState(() => _sending = true);
    String result;
    try {
      final response = await widget.dio.get<Object?>(
        'https://pub.dev/api/packages/dio',
      );
      result = 'pub.dev answered with ${response.statusCode}.';
    } on DioException catch (error) {
      result = 'The request failed: ${error.type.name}.';
    }
    if (!mounted) return;
    setState(() {
      _sending = false;
      _result = result;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Dev Rig example')),
    body: ListView(
      padding: const EdgeInsets.all(24),
      children: [
        const Text(
          devRigEnabled
              ? 'Make some traffic, then open Dev Rig: hold two fingers on the '
                    'screen, or tap five times fast.'
              : 'Dev Rig is off. Run with --dart-define=DEV_RIG=true.',
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          // Without Dev Rig there is nothing to play it to.
          onPressed: devRigEnabled && !_playing ? _play : null,
          icon: const Icon(Icons.play_arrow),
          label: Text(_playing ? 'Playing…' : 'Play demo'),
        ),
        const SizedBox(height: 8),
        const Text('A made-up shopping session of 27 calls. Nothing is sent.'),
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: _sending ? null : _send,
          icon: const Icon(Icons.north_east),
          label: const Text('Send a request'),
        ),
        const SizedBox(height: 8),
        Text(
          _result ??
              'A real one, to pub.dev. Mock it in Dev Rig, then send it again.',
        ),
      ],
    ),
  );
}
