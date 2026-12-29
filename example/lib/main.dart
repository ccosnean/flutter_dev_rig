import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/flutter_dev_rig.dart';

/// Run with `flutter run --dart-define=DEV_RIG=true`.
void main() {
  final dio = Dio();
  DevRig.attachDio(dio);

  runApp(
    DevRig(
      tools: () => [
        NetworkTool(),
        DevRigTool(
          title: 'Say hello',
          icon: Icons.waving_hand_outlined,
          onTap: (context) => ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Hello from a tool'))),
        ),
        DevRigTool.page(
          title: 'Build info',
          icon: Icons.info_outline,
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Build info')),
            body: const Center(child: Text('Put anything here')),
          ),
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
    home: Scaffold(
      appBar: AppBar(title: const Text('Dev Rig example')),
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 16,
          children: [
            FilledButton(
              onPressed: () =>
                  dio.get<Object?>('https://pub.dev/api/packages/dio'),
              child: const Text('Send a request'),
            ),
            const Text(
              devRigEnabled
                  ? 'Hold two fingers, or tap five times fast.'
                  : 'Dev Rig is off. Run with --dart-define=DEV_RIG=true.',
            ),
          ],
        ),
      ),
    ),
  );
}
