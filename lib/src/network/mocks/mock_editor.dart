import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../analysis/analysis.dart';
import '../design/inspector_style.dart';
import '../explorer/json_controller.dart';
import '../explorer/json_edit.dart';
import '../explorer/plain_text_body.dart';
import '../widgets/choices.dart';
import '../widgets/field_edit.dart';
import '../widgets/inspector_fields.dart';
import '../widgets/inspector_page.dart';
import 'text_page.dart';

/// Edits the mock for the endpoint of [record]. Without one, it starts from the
/// response that [record] got.
Future<void> editMockFor(
  BuildContext context,
  CapturedOperation record, {
  required NetworkSession session,
  List<EndpointRule> endpointRules = const [],
}) {
  final captured = ResponseMock.from(record);
  final rule = endpointRules
      .where((rule) => rule.match(captured.path) != null)
      .firstOrNull;
  return _open(
    context,
    MockEditor(
      mocks: session.mocks,
      saved: session.mocks.find(
        record.request.method,
        record.request.uri,
        body: record.request.body?.text,
      ),
      captured: captured,
      request: record.request,
      endpointRule: rule,
      missingBody: record.deliveredResponse?.body?.unavailableReason,
    ),
  );
}

Future<void> editMock(
  BuildContext context,
  ResponseMock mock,
  NetworkSession session,
) => _open(context, MockEditor(mocks: session.mocks, saved: mock));

/// Which requests [mock] answers, for a title or sentence.
String requestsOf(ResponseMock mock) => switch (mock.query) {
  null || '' => '${mock.method} ${mock.path}',
  final query => '${mock.method} ${mock.path}?$query',
};

/// Says what a saved mock does, over the page the editor was opened from.
Future<void> _open(BuildContext context, MockEditor editor) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final saved = await Navigator.of(context)
      .push(MaterialPageRoute<ResponseMock>(builder: (_) => editor));
  if (saved == null) return;
  messenger?.showSnackBar(
    SnackBar(
      content: Text(
        saved.once
            ? 'The next ${requestsOf(saved)} gets this response.'
            : 'Every ${requestsOf(saved)} gets this response.',
      ),
    ),
  );
}

/// Edits a response and which requests get it. Pops with the mock it saved.
class MockEditor extends StatefulWidget {
  const MockEditor({
    required this.mocks,
    this.saved,
    this.captured,
    this.request,
    this.endpointRule,
    this.missingBody,
    super.key,
  }) : assert(saved != null || captured != null);

  final ResponseMocks mocks;

  /// The mock to change, or null to add one.
  final ResponseMock? saved;

  /// The response of the request this was opened from.
  final ResponseMock? captured;

  /// The request of [captured].
  final RequestSnapshot? request;

  /// Groups the path with others, which can then share the mock.
  final EndpointRule? endpointRule;

  /// Why the body of [captured] is empty.
  final String? missingBody;

  @override
  State<MockEditor> createState() => _MockEditorState();
}

class _MockEditorState extends State<MockEditor> {
  final _status = TextEditingController();
  late final _headers = FieldsController(
    onEdited: (_, headers) => _setHeaders(headers),
  );
  late JsonController _body;
  late var _once = widget.saved?.once ?? true;
  late var _path = _initial.path;
  late var _pattern = _initial.pathPattern;
  late var _query = _initial.query;
  late var _requestBody = _initial.requestBody;

  ResponseMock get _initial => widget.saved ?? widget.captured!;

  @override
  void initState() {
    super.initState();
    _body = _bodyController(_initial.body);
    _fillFields(_initial);
  }

  @override
  void dispose() {
    _status.dispose();
    _headers.dispose();
    _body.dispose();
    super.dispose();
  }

  void _fillFields(ResponseMock mock) {
    _status.text = '${mock.statusCode}';
    // In the order of a captured response.
    final names = mock.headers.keys.toList()..sort();
    _headers.sections = {
      _headersTitle: [
        for (final name in names)
          for (final value in mock.headers[name]!)
            InspectorField.header(name, value),
      ],
    };
  }

  // Headers. Each value is a row, as several can have the same name.

  static const _headersTitle = 'Headers';

  List<InspectorField> get _headerRows => _headers.sections[_headersTitle]!;

  void _setHeaders(List<InspectorField> headers) =>
      setState(() => _headers.sections = {_headersTitle: headers});

  Map<String, List<String>> get _headerMap {
    final headers = <String, List<String>>{};
    for (final header in _headerRows) {
      headers.putIfAbsent(header.label, () => []).add(header.value);
    }
    return headers;
  }

  Future<void> _editHeaders() async {
    final edited = await editText(
      context,
      title: _headersTitle,
      controller: () => TextEditingController(text: headerLines(_headerRows)),
      hint: 'name: value',
      check: (text) => parseHeaders(text).$2,
    );
    if (edited == null || !mounted) return;
    _headers.clear();
    _setHeaders(parseHeaders(edited).$1);
  }

  // Body. It's edited in parts, because typing in a field with thousands of
  // lines takes seconds per key.

  JsonController _bodyController(String text) =>
      JsonController(text, onEdited: _setBody);

  void _setBody(String text) {
    final before = _body;
    setState(() => _body = _bodyController(text)..continueFrom(before));
    // A field with a part of it can still be on screen in this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => before.dispose());
  }

  bool get _isBodyLong => _body.text.length > maxEditableLength;

  Future<void> _editBody() async {
    final edited = await editText(
      context,
      title: 'Body',
      controller: () => JsonEditingController(
        _isBodyLong ? '' : _body.formatted,
        isCode: () => true,
      ),
      hint: 'Empty body',
    );
    if (edited != null && mounted) _setBody(edited);
  }

  int? get _statusCode => switch (int.tryParse(_status.text)) {
    final code? when code >= 100 && code <= 599 => code,
    _ => null,
  };

  String? get _bodyNote {
    final body = _body.text;
    if (body.isEmpty) {
      return widget.missingBody == null || widget.saved != null
          ? null
          : 'The original body is not available: ${widget.missingBody}';
    }
    final isJson = _headerMap['content-type']?.join().contains('json') ?? false;
    if (isJson && _body.tree == null) {
      return 'Not valid JSON, or too large to check. The app gets it as it is.';
    }
    return body.contains('<REDACTED')
        ? 'Redacted values are sent as shown. Replace the ones your app needs.'
        : null;
  }

  bool get _canSave =>
      _statusCode != null &&
      (_headers.edit?.canApply ?? true) &&
      (_body.edit?.canApply ?? true);

  /// Only one part changes at a time.
  bool get _isEditing => _headers.edit != null || _body.edit != null;

  void _save() {
    _headers.applyEdit();
    _body.applyEdit();
    final mock = ResponseMock(
      method: _initial.method,
      origin: _initial.origin,
      path: _path,
      pathPattern: _pattern,
      query: _query,
      requestBody: _requestBody,
      statusCode: _statusCode!,
      headers: _headerMap,
      body: _body.text,
      once: _once,
    );
    // It has another key if it now covers other paths.
    if (widget.saved case final saved? when saved.key != mock.key) {
      widget.mocks.remove(saved);
    }
    widget.mocks.save(mock);
    Navigator.of(context).pop(mock);
  }

  @override
  Widget build(BuildContext context) {
    final saved = widget.saved;
    return Scaffold(
      appBar: AppBar(
        title: Text(saved == null ? 'New mock' : 'Edit mock'),
        actions: [
          if (saved != null)
            IconButton(
              tooltip: 'Delete mock',
              onPressed: () {
                widget.mocks.remove(saved);
                Navigator.of(context).pop();
              },
              icon: const Icon(Icons.delete_outline),
            ),
          // Only the parts that depend on the text rebuild while typing.
          ListenableBuilder(
            listenable: Listenable.merge([_status, _headers, _body]),
            builder: (context, _) => ListenableBuilder(
              listenable: Listenable.merge([_headers.edit, _body.edit]),
              builder: (context, _) => TextButton(
                onPressed: _canSave ? _save : null,
                child: const Text('Save'),
              ),
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: SafeArea(
        // The body scrolls under the home indicator.
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: InspectorPage(
              fields: _headers,
              json: _body,
              content: (onSelected) => [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  sliver: SliverToBoxAdapter(child: _buildForm(context)),
                ),
                SliverToBoxAdapter(
                  child: FieldSection(
                    title: _headersTitle,
                    controller: _headers,
                    onSelected: onSelected,
                    enabled: !_isEditing,
                    action: TextButton(
                      key: const ValueKey('edit headers'),
                      style: _headingButton,
                      onPressed: _isEditing
                          ? null
                          : () => unawaited(_editHeaders()),
                      child: const Text('Edit as text'),
                    ),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverToBoxAdapter(child: _buildBodyHeading(context)),
                ),
                if (_body.tree == null && _body.text.isNotEmpty)
                  SliverToBoxAdapter(child: PlainTextBody(_body.text)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Any query, and those of the mock and of the request it was opened from.
  Set<String?> get _queries => {
    null,
    widget.saved?.query,
    widget.request?.uri.query,
  };

  Set<String?> get _requestBodies => {
    null,
    widget.saved?.requestBody,
    widget.request?.body?.text,
  };

  Widget _buildForm(BuildContext context) {
    final theme = Theme.of(context);
    final captured = widget.captured;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Requests to answer'),
        Text(
          '${_initial.method} ${_initial.origin}$_path',
          style: inspectorMono.copyWith(
            fontSize: 13,
            color: theme.colorScheme.onSurface,
          ),
        ),
        if ((captured, widget.endpointRule) case (final captured?, final rule?))
          _Option('Path', [
            ChoiceButton(
              captured.path,
              selected: _pattern == null,
              onTap: () => setState(() {
                _path = captured.path;
                _pattern = null;
              }),
            ),
            ChoiceButton(
              rule.template,
              selected: _pattern != null,
              onTap: () => setState(() {
                _path = rule.template;
                _pattern = rule.pattern;
              }),
            ),
          ]),
        _Option('Query', [
          for (final query in _queries)
            ChoiceButton(
              switch (query) {
                null => 'Any',
                '' => 'None',
                _ => query,
              },
              selected: query == _query,
              onTap: () => setState(() => _query = query),
            ),
        ]),
        if (_requestBodies.length > 1)
          _Option('Request body', [
            for (final body in _requestBodies)
              ChoiceButton(
                body == null ? 'Any' : 'Same as captured',
                selected: body == _requestBody,
                onTap: () => setState(() => _requestBody = body),
              ),
          ]),
        _Option('How often', [
          ChoiceButton(
            'Next request',
            selected: _once,
            onTap: () => setState(() => _once = true),
          ),
          ChoiceButton(
            'Every request',
            selected: !_once,
            onTap: () => setState(() => _once = false),
          ),
        ]),
        const SizedBox(height: 10),
        Text(
          'Headers are not compared. Nothing is sent to the server.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
        const Divider(height: 1),
        _Heading(
          'Response',
          action: widget.saved == null || captured == null
              ? null
              : TextButton(
                  style: _headingButton,
                  onPressed: () {
                    _headers
                      ..clear()
                      ..cancelEdit();
                    _fillFields(captured);
                    _setBody(captured.body);
                  },
                  child: const Text('Use captured'),
                ),
        ),
        ListenableBuilder(
          listenable: _status,
          builder: (context, _) => ChoiceSection('Status', topPadding: 0, [
            SizedBox(
              width: MediaQuery.textScalerOf(context).scale(40) + 44,
              child: TextField(
                key: const ValueKey('status'),
                controller: _status,
                keyboardType: TextInputType.number,
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  errorText: _statusCode == null ? '100–599' : null,
                ),
              ),
            ),
            for (final code in const [200, 401, 404, 500])
              ChoiceButton(
                '$code',
                selected: _statusCode == code,
                onTap: () => _status.text = '$code',
              ),
          ]),
        ),
      ],
    );
  }

  Widget _buildBodyHeading(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _Heading(
        'Body',
        action: TextButton(
          key: const ValueKey('edit body'),
          style: _headingButton,
          onPressed: _isEditing ? null : () => unawaited(_editBody()),
          child: Text(_isBodyLong ? 'Replace all' : 'Edit as text'),
        ),
      ),
      if (_bodyNote case final note?)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            note,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ),
    ],
  );
}

final _headingButton = TextButton.styleFrom(
  minimumSize: const Size(48, 48),
  padding: const EdgeInsets.symmetric(horizontal: 4),
);

class _Heading extends StatelessWidget {
  const _Heading(this.text, {this.action});

  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: action == null ? 8 : 0),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Semantics(
            header: true,
            child: Text(
              text,
              style: Theme.of(context).textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        if (action case final action?) Flexible(child: action),
      ],
    ),
  );
}

/// Choices next to their label, or under it if there is little room.
class _Option extends StatelessWidget {
  const _Option(this.label, this.choices);

  final String label;
  final List<Widget> choices;

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    if (scaler.scale(1) > 1.3) return ChoiceSection(label, choices);
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: scaler.scale(96),
            constraints: const BoxConstraints(minHeight: 44),
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              label,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
          Expanded(child: Wrap(spacing: 8, runSpacing: 8, children: choices)),
        ],
      ),
    );
  }
}
