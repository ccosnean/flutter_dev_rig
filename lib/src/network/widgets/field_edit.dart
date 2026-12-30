import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'choices.dart';
import 'edit_card.dart';
import 'inspector_fields.dart';
import 'row_selection.dart';

final _headerName = RegExp(r"^[!#$%&'*+.^_`|~0-9A-Za-z-]+$");

/// Headers from lines such as `name: value`, or what is wrong with them.
(List<InspectorField>, String?) parseHeaders(String text) {
  final headers = <InspectorField>[];
  final lines = const LineSplitter().convert(text);
  for (final (index, line) in lines.indexed) {
    if (line.trim().isEmpty) continue;
    final colon = line.indexOf(':');
    final name = colon < 0 ? '' : line.substring(0, colon).trim();
    if (!_headerName.hasMatch(name)) {
      return (
        const [],
        lines.length == 1
            ? 'Write it as name: value'
            : 'Line ${index + 1}: write it as name: value',
      );
    }
    headers.add(
      InspectorField.header(
        name.toLowerCase(),
        line.substring(colon + 1).trim(),
      ),
    );
  }
  return (headers, null);
}

/// The opposite of [parseHeaders].
String headerLines(Iterable<InspectorField> headers) =>
    headers.map((header) => '${header.label}: ${header.value}').join('\n');

/// A change to some headers that isn't applied yet. Without any it adds one.
class FieldEdit extends ChangeNotifier implements PendingEdit {
  FieldEdit(this.section, this.fields)
    : name = TextEditingController(text: fields.firstOrNull?.label),
      value = TextEditingController(text: fields.firstOrNull?.value),
      lines = TextEditingController(text: headerLines(fields)),
      _asText = fields.length > 1 {
    // Typing replaces the value.
    value.selection = TextSelection(
      baseOffset: 0,
      extentOffset: value.text.length,
    );
    for (final field in [name, value, lines]) {
      field.addListener(notifyListeners);
    }
  }

  final String section;

  /// What is replaced.
  final List<InspectorField> fields;
  final TextEditingController name;
  final TextEditingController value;
  final TextEditingController lines;

  /// Whether [lines] is edited instead of [name] and [value].
  bool get asText => _asText;
  bool _asText;
  set asText(bool asText) {
    if (asText == _asText || !asText && !canUseFields) return;
    if (asText) {
      lines.text = name.text.isEmpty && value.text.isEmpty
          ? ''
          : '${name.text}: ${value.text}';
    } else {
      final header = parseHeaders(lines.text).$1.firstOrNull;
      name.text = header?.label ?? '';
      value.text = header?.value ?? '';
    }
    _asText = asText;
    notifyListeners();
  }

  /// Whether the text fits in one name and one value.
  bool get canUseFields {
    final (headers, error) = parseHeaders(lines.text);
    return !_asText || error == null && headers.length <= 1;
  }

  String get title => switch (fields) {
    [] => 'New header',
    [final field] => field.label,
    _ => '${fields.length} headers',
  };

  String? get nameError =>
      name.text.isEmpty || _headerName.hasMatch(name.text.trim())
      ? null
      : 'Not a valid header name';

  String? get linesError => parseHeaders(lines.text).$2;

  @override
  bool get canApply => _asText
      ? linesError == null && lines.text.trim().isNotEmpty
      : name.text.trim().isNotEmpty && nameError == null;

  /// The new headers. Only if [canApply].
  List<InspectorField> get result => _asText
      ? parseHeaders(lines.text).$1
      : [
          InspectorField.header(
            name.text.trim().toLowerCase(),
            value.text.trim(),
          ),
        ];

  @override
  List<(String, String)> get symbols => const [];

  @override
  void type(String before, String after) {}

  @override
  void dispose() {
    name.dispose();
    value.dispose();
    lines.dispose();
    super.dispose();
  }
}

/// Edits headers where their rows were.
class FieldEditCard extends StatefulWidget {
  const FieldEditCard(
    this.edit, {
    required this.onApply,
    required this.onCancel,
    super.key,
  });

  final FieldEdit edit;
  final VoidCallback onApply;
  final VoidCallback onCancel;

  @override
  State<FieldEditCard> createState() => _FieldEditCardState();
}

class _FieldEditCardState extends State<FieldEditCard> {
  final _first = FocusNode();
  final _value = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusField();
  }

  @override
  void dispose() {
    _first.dispose();
    _value.dispose();
    super.dispose();
  }

  /// The value is what usually changes, unless there is no name yet.
  void _focusField() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (!mounted) return;
    final edit = widget.edit;
    (edit.asText || edit.name.text.isEmpty ? _first : _value).requestFocus();
  });

  void _setAsText(bool asText) {
    widget.edit.asText = asText;
    _focusField();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.edit,
    builder: (context, _) {
      final FieldEditCard(:edit, :onApply, :onCancel) = widget;
      final oneLine = [FilteringTextInputFormatter.singleLineFormatter];
      return EditCard(
        edit: edit,
        title: edit.title,
        onApply: onApply,
        onCancel: onCancel,
        children: [
          if (edit.fields.length <= 1) ...[
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ChoiceButton(
                  'Name and value',
                  selected: !edit.asText,
                  padding: 10,
                  onTap: edit.canUseFields ? () => _setAsText(false) : null,
                ),
                ChoiceButton(
                  'Raw',
                  selected: edit.asText,
                  padding: 10,
                  onTap: () => _setAsText(true),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          if (edit.asText)
            CodeField(
              key: const ValueKey('header lines'),
              controller: edit.lines,
              focusNode: _first,
              hint: 'name: value',
              error: edit.linesError,
            )
          else ...[
            CodeField(
              key: const ValueKey('header name'),
              controller: edit.name,
              focusNode: _first,
              inputFormatters: oneLine,
              hint: 'Name',
              error: edit.nameError,
            ),
            const SizedBox(height: 8),
            CodeField(
              key: const ValueKey('header value'),
              controller: edit.value,
              focusNode: _value,
              inputFormatters: oneLine,
              hint: 'Value',
            ),
          ],
        ],
      );
    },
  );
}
