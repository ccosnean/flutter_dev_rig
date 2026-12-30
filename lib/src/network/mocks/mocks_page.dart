import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../design/inspector_style.dart';
import '../traffic/traffic_rows.dart';
import 'mock_editor.dart';

Future<void> openMocks(BuildContext context, NetworkSession session) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => MocksPage(session: session)),
    );

/// The mocks of a session. They can be switched off to keep them for later.
class MocksPage extends StatelessWidget {
  const MocksPage({required this.session, super.key});

  final NetworkSession session;

  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
    stream: session.changes,
    builder: (context, _) {
      final mocks = session.mocks.all;
      return Scaffold(
        appBar: AppBar(title: const Text('Mocks')),
        body: mocks.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text(
                    'No mocks. Open a request and tap Mock to add one.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            : SafeArea(
                child: ListView(
                  children: [
                    for (final mock in mocks)
                      _MockRow(
                        mock,
                        key: ValueKey(mock.key),
                        onTap: () =>
                            unawaited(editMock(context, mock, session)),
                        onSwitch: (on) =>
                            session.mocks.save(mock.withEnabled(on)),
                      ),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        session.mocks.isKept
                            ? 'Saved on this device with their response data '
                                  'until you delete them.'
                            : 'Kept until the app restarts.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      );
    },
  );
}

class _MockRow extends StatelessWidget {
  const _MockRow(
    this.mock, {
    required this.onTap,
    required this.onSwitch,
    super.key,
  });

  final ResponseMock mock;
  final VoidCallback onTap;
  final ValueChanged<bool> onSwitch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ListTile(
      onTap: onTap,
      title: MiddleEllipsis(
        requestsOf(mock),
        style: inspectorMono.copyWith(fontSize: 13, color: scheme.onSurface),
      ),
      subtitle: Text(
        '${mock.statusCode} · '
        '${mock.once ? 'Next request' : 'Every request'} · '
        '${Uri.parse(mock.origin).authority}'
        '${mock.requestBody == null ? '' : ' · Same request body'}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Switch(value: mock.enabled, onChanged: onSwitch),
    );
  }
}
