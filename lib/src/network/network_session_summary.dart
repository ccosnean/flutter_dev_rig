import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

/// A compact read-only summary for embedding outside the full inspector.
/// Does not enable capture or take ownership of [session].
class NetworkSessionSummary extends StatelessWidget {
  const NetworkSessionSummary({required this.session, super.key});

  final NetworkSessionView session;

  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
    stream: session.changes,
    builder: (context, snapshot) {
      final state = session.isClosed
          ? 'Closed'
          : session.captureEnabled
          ? 'Enabled'
          : 'Paused';
      return Semantics(
        container: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(devRigName, style: Theme.of(context).textTheme.headlineSmall),
            const SizedBox(height: 8),
            Text('Recording: $state'),
            Text('Records: ${session.records.length}'),
            const SizedBox(height: 8),
            const Text(
              'Capture is opt-in. Content visibility follows the session policy.',
            ),
          ],
        ),
      );
    },
  );
}
