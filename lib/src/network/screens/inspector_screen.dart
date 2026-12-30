import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../analysis/analysis.dart';
import '../design/inspector_style.dart';
import '../mocks/mock_editor.dart';
import '../mocks/mocks_page.dart';
import '../traffic/traffic_controller.dart';
import '../traffic/traffic_page.dart';
import '../widgets/copy_action.dart';
import 'request_details.dart';

/// Embeddable inspector route. The caller owns and closes [session].
class NetworkInspectorScreen extends StatefulWidget {
  const NetworkInspectorScreen({
    required this.session,
    this.actions = const [],
    this.endpointRules = const [],
    super.key,
  });
  final NetworkSession session;
  final List<Widget> actions;
  final List<EndpointRule> endpointRules;
  @override
  State<NetworkInspectorScreen> createState() => _NetworkInspectorScreenState();
}

class _NetworkInspectorScreenState extends State<NetworkInspectorScreen> {
  late var _traffic = _createTraffic();
  final _scroll = ScrollController();

  /// Keeps the list as it is when the window becomes wide or narrow.
  final _page = GlobalKey();
  var _listWidth = 410.0;

  TrafficController _createTraffic() =>
      TrafficController(widget.session, endpointRules: widget.endpointRules);

  @override
  void didUpdateWidget(NetworkInspectorScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.session == widget.session) return;
    _traffic.dispose();
    _traffic = _createTraffic();
  }

  @override
  void dispose() {
    _traffic.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _open(CapturedOperation record, {required bool isWide}) {
    _traffic.select(record);
    if (isWide) return;
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => _DetailRoute(
            session: widget.session,
            id: record.id,
            policy: widget.session.sanitizer.policy,
            onMock: _mock,
          ),
        ),
      ),
    );
  }

  void _mock(CapturedOperation record) => unawaited(
    editMockFor(
      context,
      record,
      session: widget.session,
      endpointRules: widget.endpointRules,
    ),
  );

  Future<void> _export() async {
    final text = exportRecording(
      widget.session.snapshot(),
      policy: widget.session.sanitizer.policy,
    );
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(
          widget.session.sanitizer.policy.enabled
              ? 'Export sanitized session'
              : 'Export session',
        ),
        content: SizedBox(
          width: 640,
          height: 360,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${_traffic.records.length} records · ${(text.length / 1024).toStringAsFixed(1)} KiB JSON',
              ),
              const SizedBox(height: 12),
              Text(
                widget.session.sanitizer.policy.enabled
                    ? 'Credential fields are redacted. Review other personal or business data before sharing.'
                    : 'Includes captured headers, credentials and body values.',
              ),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  child: SelectableText(
                    text.length > 12000
                        ? '${text.substring(0, 12000)}\n…preview shortened; Copy JSON includes all retained records.'
                        : text,
                    style: inspectorMono,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () =>
                copyInspectorText(context, text, label: 'Session JSON copied'),
            icon: const Icon(Icons.copy, size: 16),
            label: const Text('Copy JSON'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    void search() => _traffic.barMode = TrafficBarMode.search;
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true): search,
        const SingleActivator(LogicalKeyboardKey.keyF, meta: true): search,
        const SingleActivator(LogicalKeyboardKey.arrowDown, alt: true): () =>
            _traffic.moveSelection(1),
        const SingleActivator(LogicalKeyboardKey.arrowUp, alt: true): () =>
            _traffic.moveSelection(-1),
      },
      child: Focus(
        autofocus: true,
        // Lets a tap on the iOS status bar scroll the list to the top.
        child: PrimaryScrollController(
          controller: _scroll,
          child: Scaffold(
            body: SafeArea(
              // Lists scroll under the home indicator.
              bottom: false,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final isWide = constraints.maxWidth >= 1000;
                  final list = TrafficPage(
                    key: _page,
                    traffic: _traffic,
                    scroll: _scroll,
                    actions: [...widget.actions, _SessionActions(this)],
                    onOpen: (record) => _open(record, isWide: isWide),
                  );
                  return isWide
                      ? _buildSplit(list, constraints.maxWidth * .55)
                      : list;
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSplit(Widget list, double maxWidth) => Row(
    children: [
      SizedBox(width: _listWidth.clamp(320, maxWidth), child: list),
      MouseRegion(
        cursor: SystemMouseCursors.resizeColumn,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (event) => setState(
            () =>
                _listWidth = (_listWidth + event.delta.dx).clamp(320, maxWidth),
          ),
          child: const SizedBox(width: 9, child: VerticalDivider(width: 1)),
        ),
      ),
      Expanded(
        child: ListenableBuilder(
          listenable: _traffic,
          builder: (context, _) => switch (_traffic.selectedRecord) {
            final record? => NetworkRequestDetails(
              key: ValueKey(record.id),
              record: record,
              redactionPolicy: widget.session.sanitizer.policy,
              onMock: () => _mock(record),
            ),
            null => const _EmptyDetail(),
          },
        ),
      ),
    ],
  );
}

class _SessionActions extends StatelessWidget {
  const _SessionActions(this.inspector);

  final _NetworkInspectorScreenState inspector;

  @override
  Widget build(BuildContext context) {
    final session = inspector.widget.session;
    return ListenableBuilder(
      listenable: inspector._traffic,
      builder: (context, _) => Row(
        children: [
          if (session.mocks.all.isNotEmpty)
            IconButton(
              tooltip: 'Mocks',
              onPressed: () => unawaited(openMocks(context, session)),
              icon: Badge.count(
                count: session.mocks.enabledCount,
                isLabelVisible: session.mocks.enabledCount > 0,
                child: const Icon(Icons.alt_route),
              ),
            ),
          IconButton(
            tooltip: session.captureEnabled
                ? 'Pause capture'
                : 'Resume capture',
            onPressed: session.isClosed
                ? null
                : session.captureEnabled
                ? session.pauseCapture
                : session.resumeCapture,
            icon: Icon(
              session.captureEnabled
                  ? Icons.pause_circle_outline
                  : Icons.play_circle_outline,
            ),
          ),
          PopupMenuButton<VoidCallback>(
            tooltip: 'Session actions',
            icon: const Icon(Icons.more_horiz),
            onSelected: (action) => action(),
            itemBuilder: (_) => [
              PopupMenuItem(
                value: () => unawaited(inspector._export()),
                child: Text(
                  session.sanitizer.policy.enabled
                      ? 'Export sanitized JSON'
                      : 'Export JSON',
                ),
              ),
              PopupMenuItem(
                value: session.clear,
                child: const Text('Clear session'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _EmptyDetail extends StatelessWidget {
  const _EmptyDetail();
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          Icons.manage_search_rounded,
          size: 58,
          color: Theme.of(context).colorScheme.outline,
        ),
        const SizedBox(height: 16),
        Text(
          'Every request has a story.',
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Select a request to inspect its payload, headers and timing.',
        ),
        const SizedBox(height: 24),
        const Text(
          'Ctrl/Cmd F: search    Alt + arrows: select',
          style: inspectorMono,
        ),
      ],
    ),
  );
}

class _DetailRoute extends StatelessWidget {
  const _DetailRoute({
    required this.session,
    required this.id,
    required this.policy,
    required this.onMock,
  });
  final void Function(CapturedOperation record) onMock;
  final RedactionPolicy policy;
  final NetworkSessionView session;
  final String id;
  @override
  Widget build(BuildContext context) => StreamBuilder<void>(
    stream: session.changes,
    builder: (context, _) {
      final record = session.records.where((r) => r.id == id).firstOrNull;
      return record == null
          ? Scaffold(
              appBar: AppBar(title: const Text('Request details')),
              body: const Center(
                child: Text('This request was cleared or evicted.'),
              ),
            )
          : Scaffold(
              body: SafeArea(
                // The page scrolls under the home indicator.
                bottom: false,
                child: NetworkRequestDetails(
                  key: ValueKey(id),
                  record: record,
                  redactionPolicy: policy,
                  onBack: () => Navigator.of(context).maybePop(),
                  onMock: () => onMock(record),
                ),
              ),
            );
    },
  );
}
