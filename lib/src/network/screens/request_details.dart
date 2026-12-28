import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../analysis/analysis.dart';
import '../design/inspector_style.dart';
import '../explorer/json_explorer.dart';
import '../explorer/jwt_details.dart';
import '../widgets/copy_action.dart';

String elapsedLabel(Duration? elapsed) => elapsed == null
    ? 'In flight'
    : elapsed.inMilliseconds >= 1000
    ? '${(elapsed.inMicroseconds / 1000000).toStringAsFixed(2)} s'
    : '${elapsed.inMilliseconds} ms';
String statusLabel(CapturedOperation record) =>
    record.status == TrafficStatus.pending
    ? 'Pending'
    : record.status == TrafficStatus.cancelled
    ? 'Cancelled'
    : record.deliveredResponse?.statusCode.toString() ?? 'Transport error';
Color statusColor(BuildContext context, CapturedOperation record) {
  if (record.status == TrafficStatus.failed ||
      (record.deliveredResponse?.statusCode ?? 0) >= 400) {
    return Theme.of(context).colorScheme.error;
  }
  if (record.status == TrafficStatus.pending ||
      record.status == TrafficStatus.cancelled) {
    return Theme.of(context).colorScheme.tertiary;
  }
  return Theme.of(context).brightness == Brightness.dark
      ? const Color(0xff78dcc0)
      : const Color(0xff08765c);
}

/// Request details are reusable in a desktop pane or a normal Navigator route.
class NetworkRequestDetails extends StatefulWidget {
  const NetworkRequestDetails({
    required this.record,
    this.redactionPolicy,
    super.key,
  });
  final RedactionPolicy? redactionPolicy;
  final CapturedOperation record;
  @override
  State<NetworkRequestDetails> createState() => _NetworkRequestDetailsState();
}

class _NetworkRequestDetailsState extends State<NetworkRequestDetails> {
  var _tab = 2;
  @override
  Widget build(BuildContext context) {
    final record = widget.record;
    final scheme = Theme.of(context).colorScheme;
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 12, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        InspectorPill(
                          record.request.method,
                          color: scheme.primary,
                        ),
                        InspectorPill(
                          statusLabel(record),
                          color: statusColor(context, record),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Copy request',
                    onSelected: (value) =>
                        copyInspectorText(context, switch (value) {
                          'curl' => formatCurl(
                            record,
                            policy: widget.redactionPolicy,
                          ),
                          'url' => record.request.uri.toString(),
                          _ => formatRecordJson(
                            record,
                            policy: widget.redactionPolicy,
                          ),
                        }),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        value: 'url',
                        child: Text(
                          widget.redactionPolicy?.enabled == false
                              ? 'Copy URL'
                              : 'Copy redacted URL',
                        ),
                      ),
                      PopupMenuItem(
                        value: 'curl',
                        child: Text(
                          widget.redactionPolicy?.enabled == false
                              ? 'Copy cURL'
                              : 'Copy redacted cURL',
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'json',
                        child: Text('Copy record JSON'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              SelectableText(
                record.request.uri.toString(),
                minLines: 1,
                maxLines: 3,
                style: inspectorMono.copyWith(fontSize: 13),
              ),
              const SizedBox(height: 10),
              Text(
                '${elapsedLabel(record.elapsed)}  ·  ${record.captureSource}  ·  ${record.startedAtUtc.toLocal().toString().split('.').first}',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ],
          ),
        ),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final (index, label) in [
                'Overview',
                'Request',
                'Response',
                'Timing',
              ].indexed)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: _tab == index
                          ? scheme.primary
                          : scheme.onSurfaceVariant,
                      backgroundColor: _tab == index
                          ? scheme.primaryContainer.withValues(alpha: .4)
                          : null,
                    ),
                    onPressed: () => setState(() => _tab = index),
                    child: Text(label),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        const Divider(),
        Expanded(
          child: IndexedStack(
            index: _tab,
            children: [
              _Overview(record: record),
              _PayloadPane(
                policy: widget.redactionPolicy,
                key: ValueKey('${record.id}-request'),
                headers: record.request.headers,
                query: record.request.uri.queryParametersAll,
                body: record.request.body,
              ),
              _PayloadPane(
                policy: widget.redactionPolicy,
                key: ValueKey('${record.id}-response'),
                headers: record.deliveredResponse?.headers ?? {},
                body: record.deliveredResponse?.body,
                failure: record.failure,
                pending: record.status == TrafficStatus.pending,
                noResponse:
                    record.deliveredResponse == null &&
                    record.status != TrafficStatus.pending,
              ),
              _Timing(record: record),
            ],
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final minimumHeight =
            600 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
        return constraints.maxHeight < minimumHeight
            ? SingleChildScrollView(
                child: SizedBox(height: minimumHeight, child: content),
              )
            : content;
      },
    );
  }
}

class _Overview extends StatelessWidget {
  const _Overview({required this.record});
  final CapturedOperation record;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text('REQUEST OVERVIEW', style: Theme.of(context).textTheme.labelSmall),
      const SizedBox(height: 18),
      for (final item in {
        'Status': statusLabel(record),
        'Method': record.request.method,
        'Host': record.request.uri.authority,
        'Path': record.request.uri.path,
        'Duration': elapsedLabel(record.elapsed),
        'Content type':
            record.deliveredResponse?.headers['content-type']?.join(', ') ??
            'Not reported',
        'Original body size':
            record.deliveredResponse?.body?.originalSizeBytes == null
            ? 'Not reported'
            : '${record.deliveredResponse!.body!.originalSizeBytes} bytes',
        'Outcome': record.status.name,
        'Origin': 'Network',
        'Operation': record.id,
        'Attempt': record.attempts.last.id,
      }.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(item.key, style: Theme.of(context).textTheme.labelSmall),
              const SizedBox(height: 4),
              SelectableText(item.value, style: inspectorMono),
            ],
          ),
        ),
      if (record.failure != null)
        Text(
          record.failure!.message ?? record.failure!.category.name,
          style: TextStyle(color: Theme.of(context).colorScheme.error),
        ),
    ],
  );
}

class _PayloadPane extends StatelessWidget {
  const _PayloadPane({
    required this.headers,
    this.policy,
    this.query,
    this.body,
    this.failure,
    this.pending = false,
    this.noResponse = false,
    super.key,
  });
  final Map<String, List<String>> headers;
  final RedactionPolicy? policy;
  final Map<String, List<String>>? query;
  final BodyPreview? body;
  final FailureSnapshot? failure;
  final bool pending;
  final bool noResponse;
  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (failure != null)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          color: Theme.of(context).colorScheme.errorContainer
              .withValues(alpha: .35),
          child: Text('${failure!.category.name}: ${failure!.message ?? ''}'),
        ),
      ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 210),
        child: SingleChildScrollView(
          child: Column(
            children: [
              _HeaderTable(title: 'Headers', values: headers),
              if (query != null && query!.isNotEmpty)
                _HeaderTable(title: 'Query parameters', values: query!),
            ],
          ),
        ),
      ),
      if (body?.isRedacted == true || body?.isTruncated == true)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          color: Theme.of(context).colorScheme.tertiaryContainer
              .withValues(alpha: .35),
          child: Text(
            [
              if (body!.isRedacted) 'Sensitive content redacted or omitted',
              if (body!.isTruncated) 'Preview limit reached',
            ].join(' · '),
            style: const TextStyle(fontSize: 12),
          ),
        ),
      Expanded(
        child: pending
            ? const Center(child: Text('Waiting for response…'))
            : body?.text != null
            ? JsonExplorer(text: body!.text!, redactionPolicy: policy)
            : Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        noResponse
                            ? Icons.cloud_off_outlined
                            : Icons.data_object,
                        size: 32,
                        color: Theme.of(context).colorScheme.outline,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        body?.unavailableReason ??
                            (noResponse
                                ? 'No HTTP response received.'
                                : 'No body.'),
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
      ),
    ],
  );
}

class _HeaderTable extends StatelessWidget {
  const _HeaderTable({required this.title, required this.values});
  final String title;
  final Map<String, List<String>> values;
  @override
  Widget build(BuildContext context) => ExpansionTile(
    dense: true,
    title: Text(
      '$title (${values.length})',
      style: const TextStyle(fontSize: 12),
    ),
    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    children: [
      if (values.isEmpty)
        const Align(
          alignment: Alignment.centerLeft,
          child: Text('None recorded', style: inspectorMono),
        ),
      for (final entry in values.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SelectableText(
                  '${entry.key}: ${entry.value.join(', ')}',
                  style: inspectorMono,
                ),
              ),
              for (final value in entry.value.where(looksLikeJwt))
                IconButton(
                  tooltip: 'Decode JWT',
                  icon: const Icon(Icons.data_object, size: 18),
                  onPressed: () => showJwtInspector(context, value),
                ),
              IconButton(
                tooltip: 'Copy ${entry.key}',
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy, size: 14),
                onPressed: () =>
                    copyInspectorText(context, entry.value.join(', ')),
              ),
            ],
          ),
        ),
    ],
  );
}

class _Timing extends StatelessWidget {
  const _Timing({required this.record});
  final CapturedOperation record;
  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(20),
    children: [
      Text(
        elapsedLabel(record.elapsed),
        style: Theme.of(context).textTheme.headlineLarge,
      ),
      const SizedBox(height: 4),
      const Text('Overall elapsed time'),
      const SizedBox(height: 24),
      SelectableText(
        'Started  ${record.startedAtUtc.toIso8601String()}\nEnded    ${record.endedAtUtc?.toIso8601String() ?? 'Pending'}',
        style: inspectorMono,
      ),
      const SizedBox(height: 24),
      const Text(
        'Measured with a monotonic clock. Dio does not expose DNS, TLS or send-phase timings here; no phase durations are inferred.',
      ),
    ],
  );
}
