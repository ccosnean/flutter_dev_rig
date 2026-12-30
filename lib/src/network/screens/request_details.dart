import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../design/inspector_style.dart';
import '../explorer/json_controller.dart';
import '../explorer/plain_text_body.dart';
import '../traffic/traffic_labels.dart';
import '../widgets/collapsing_pages.dart';
import '../widgets/inspector_fields.dart';
import '../widgets/inspector_page.dart';

/// One request, in a desktop pane or as a page of its own.
///
/// The summary scrolls away and the tabs stay. Swipe to change tabs, tap a
/// row to select it, and hold one to select several.
class NetworkRequestDetails extends StatelessWidget {
  const NetworkRequestDetails({
    required this.record,
    this.redactionPolicy,
    this.onBack,
    this.onMock,
    super.key,
  });

  final RedactionPolicy? redactionPolicy;
  final CapturedOperation record;

  /// Shows a back button when this fills a page without an app bar.
  final VoidCallback? onBack;

  /// Shows a button for answering the endpoint with a mock.
  final VoidCallback? onMock;

  @override
  Widget build(BuildContext context) => CollapsingPages(
    labels: const ['Overview', 'Request', 'Response', 'Timing'],
    initialPage: 2,
    onBack: onBack,
    header: _Summary(
      record: record,
      policy: redactionPolicy,
      onBack: onBack,
      onMock: onMock,
    ),
    pageBuilder: (context, index, page) => switch (index) {
      0 => _FieldsPage(
        page: page,
        failure: record.failure,
        title: 'Overview',
        fields: _overview(record, redactionPolicy),
      ),
      1 => _PayloadPage(
        page: page,
        policy: redactionPolicy,
        headers: record.request.headers,
        query: record.request.uri.queryParametersAll,
        body: record.request.body,
      ),
      2 => _PayloadPage(
        page: page,
        policy: redactionPolicy,
        headers: record.deliveredResponse?.headers ?? const {},
        body: record.deliveredResponse?.body,
        failure: record.failure,
        pending: record.status == TrafficStatus.pending,
        noResponse:
            record.deliveredResponse == null &&
            record.status != TrafficStatus.pending,
      ),
      _ => _FieldsPage(
        page: page,
        title: 'Timing',
        fields: _timing(record),
        note:
            'Measured with a monotonic clock. Dio does not expose DNS, TLS or '
            'send-phase timings here; no phase durations are inferred.',
      ),
    },
  );

  static List<InspectorField> _overview(
    CapturedOperation record,
    RedactionPolicy? policy,
  ) {
    final response = record.deliveredResponse;
    final size = response?.body?.originalSizeBytes;
    return [
      InspectorField('Status', statusLabel(record)),
      InspectorField('Method', record.request.method),
      InspectorField('URL', record.request.uri.toString(), policy: policy),
      InspectorField('Host', record.request.uri.authority),
      InspectorField('Path', record.request.uri.path),
      InspectorField('Duration', elapsedLabel(record.elapsed)),
      InspectorField(
        'Content type',
        response?.headers['content-type']?.join(', ') ?? 'Not reported',
      ),
      InspectorField(
        'Body size',
        size == null ? 'Not reported' : '$size bytes',
      ),
      InspectorField('Outcome', record.status.name),
      InspectorField('Captured by', record.captureSource),
      InspectorField('Operation', record.id),
      InspectorField('Attempt', record.attempts.last.id),
    ];
  }

  static List<InspectorField> _timing(CapturedOperation record) => [
    InspectorField('Total', elapsedLabel(record.elapsed)),
    InspectorField('Started', record.startedAtUtc.toIso8601String()),
    InspectorField('Ended', record.endedAtUtc?.toIso8601String() ?? 'Pending'),
  ];
}

class _Summary extends StatelessWidget {
  const _Summary({required this.record, this.policy, this.onBack, this.onMock});

  final CapturedOperation record;
  final RedactionPolicy? policy;
  final VoidCallback? onBack;
  final VoidCallback? onMock;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final redacted = policy?.enabled != false;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (onBack != null)
                IconButton(
                  tooltip: 'Back',
                  onPressed: onBack,
                  icon: const BackButtonIcon(),
                )
              else
                const SizedBox(width: 12, height: 48),
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    InspectorPill(
                      record.request.method,
                      color: theme.colorScheme.primary,
                    ),
                    InspectorPill(
                      statusLabel(record),
                      color: statusColor(context, record),
                    ),
                  ],
                ),
              ),
              if (onMock case final onMock?) _MockButton(onMock),
              PopupMenuButton<String>(
                tooltip: 'Copy request',
                icon: const Icon(Icons.more_horiz),
                onSelected: (value) {
                  final (text, confirmation) = switch (value) {
                    'curl' => (formatCurl(record, policy: policy), 'cURL'),
                    'url' => (record.request.uri.toString(), 'URL'),
                    _ => (formatRecordJson(record, policy: policy), 'record'),
                  };
                  InspectorPage.copy(context, text, 'Copied $confirmation');
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: 'url',
                    child: Text(redacted ? 'Copy redacted URL' : 'Copy URL'),
                  ),
                  PopupMenuItem(
                    value: 'curl',
                    child: Text(redacted ? 'Copy redacted cURL' : 'Copy cURL'),
                  ),
                  const PopupMenuItem(
                    value: 'json',
                    child: Text('Copy record JSON'),
                  ),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  record.request.uri.toString(),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: inspectorMono.copyWith(
                    fontSize: 13,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '${elapsedLabel(record.elapsed)}  ·  ${record.startedAtUtc.toLocal().toString().split('.').first}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MockButton extends StatelessWidget {
  const _MockButton(this.onTap);

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const icon = Icon(Icons.alt_route, size: 20);
    const tooltip = 'Mock the response';
    // In large text the label would push the status to another line.
    return MediaQuery.textScalerOf(context).scale(1) > 1.3
        ? IconButton(tooltip: tooltip, onPressed: onTap, icon: icon)
        : Tooltip(
            message: tooltip,
            child: TextButton.icon(
              style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
              onPressed: onTap,
              icon: icon,
              label: const Text('Mock'),
            ),
          );
  }
}

class _FieldsPage extends StatefulWidget {
  const _FieldsPage({
    required this.page,
    required this.title,
    required this.fields,
    this.failure,
    this.note,
  });

  final CollapsingPage page;
  final String title;
  final List<InspectorField> fields;
  final FailureSnapshot? failure;
  final String? note;

  @override
  State<_FieldsPage> createState() => _FieldsPageState();
}

class _FieldsPageState extends State<_FieldsPage> {
  final _fields = FieldsController();

  @override
  void dispose() {
    _fields.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _fields.sections = {widget.title: widget.fields};
    return InspectorPage(
      page: widget.page,
      fields: _fields,
      content: (onSelected) => [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.failure case final failure?) _FailureBanner(failure),
              FieldTable(
                title: widget.title,
                controller: _fields,
                onSelected: onSelected,
              ),
              if (widget.note case final note?)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    note,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PayloadPage extends StatefulWidget {
  const _PayloadPage({
    required this.page,
    required this.headers,
    this.policy,
    this.query = const {},
    this.body,
    this.failure,
    this.pending = false,
    this.noResponse = false,
  });

  final CollapsingPage page;
  final Map<String, List<String>> headers;
  final RedactionPolicy? policy;
  final Map<String, List<String>> query;
  final BodyPreview? body;
  final FailureSnapshot? failure;
  final bool pending;
  final bool noResponse;

  @override
  State<_PayloadPage> createState() => _PayloadPageState();
}

class _PayloadPageState extends State<_PayloadPage> {
  final _fields = FieldsController();
  late var _json = _createJson();

  JsonController? _createJson() => switch (widget.body?.text) {
    final text? => JsonController(text, policy: widget.policy),
    null => null,
  };

  @override
  void didUpdateWidget(_PayloadPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.body?.text == widget.body?.text &&
        oldWidget.policy == widget.policy) {
      return;
    }
    _json?.dispose();
    _json = _createJson();
  }

  @override
  void dispose() {
    _fields.dispose();
    _json?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final headers = InspectorField.fromHeaders(
      widget.headers,
      policy: widget.policy,
    );
    final query = InspectorField.fromHeaders(
      widget.query,
      policy: widget.policy,
    );
    _fields.sections = {'Headers': headers, 'Query parameters': query};
    final body = widget.body;
    final json = _json;
    return InspectorPage(
      page: widget.page,
      fields: _fields,
      json: json,
      content: (onSelected) => [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.failure case final failure?) _FailureBanner(failure),
              FieldSection(
                title: 'Headers',
                controller: _fields,
                onSelected: onSelected,
              ),
              if (query.isNotEmpty)
                FieldSection(
                  title: 'Query parameters',
                  controller: _fields,
                  onSelected: onSelected,
                ),
              const Divider(height: 1),
              if (widget.pending)
                const _EmptyBody('Waiting for response…', Icons.hourglass_empty)
              else if (json == null)
                _EmptyBody(
                  body?.unavailableReason ??
                      (widget.noResponse
                          ? 'No HTTP response received.'
                          : 'No body.'),
                  widget.noResponse
                      ? Icons.cloud_off_outlined
                      : Icons.data_object,
                )
              else ...[
                SectionHeading(
                  'Body',
                  detail: json.tree == null
                      ? null
                      : json.lines.length == 1
                      ? '1 line'
                      : '${json.lines.length} lines',
                ),
                if (body!.isRedacted || body.isTruncated) _BodyNote(body),
                if (json.tree == null)
                  PlainTextBody(json.text, note: notJsonNote),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _FailureBanner extends StatelessWidget {
  const _FailureBanner(this.failure);

  final FailureSnapshot failure;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    color: Theme.of(context).colorScheme.errorContainer.withValues(alpha: .35),
    child: Text([failure.category.name, ?failure.message].join(': ')),
  );
}

class _BodyNote extends StatelessWidget {
  const _BodyNote(this.body);

  final BodyPreview body;

  @override
  Widget build(BuildContext context) {
    final muted = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Row(
        children: [
          Icon(
            body.isRedacted ? Icons.lock_outline : Icons.content_cut,
            size: 14,
            color: muted,
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              [
                if (body.isRedacted) 'Sensitive content redacted or omitted',
                if (body.isTruncated) 'Preview limit reached',
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: muted),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyBody extends StatelessWidget {
  const _EmptyBody(this.message, this.icon);

  final String message;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 56),
    child: Column(
      children: [
        Icon(icon, size: 32, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
      ],
    ),
  );
}
