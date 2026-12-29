import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../analysis/analysis.dart';
import '../design/inspector_style.dart';
import '../explorer/decoded_sheet.dart';
import 'row_selection.dart';

/// A label and value, such as a header.
final class InspectorField {
  InspectorField(this.label, this.value, {this.policy}) : _values = [value];

  InspectorField._header(this.label, this._values, this.policy)
    : value = _values.join(', ');

  final String label;
  final String value;
  final RedactionPolicy? policy;
  final List<String> _values;

  /// Set for values that can be decoded or explained.
  late final RecognizedValue? recognized = () {
    final found = recognizeHeader(label, _values, policy: policy);
    return found?.reading == null && found?.decode == null ? null : found;
  }();

  static List<InspectorField> fromHeaders(
    Map<String, List<String>> values, {
    RedactionPolicy? policy,
  }) => [
    for (final MapEntry(:key, :value)
        in values.entries.toList()
          ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase())))
      InspectorField._header(key, value, policy),
  ];
}

/// Selection across the field sections of one page.
class FieldsController extends ChangeNotifier implements RowSelection {
  /// The sections on the page, by title.
  Map<String, List<InspectorField>> sections = const {};

  VoidCallback? onSelect;

  /// Sections and labels rather than fields, so a selection survives updates
  /// to a request that is still running.
  final _selected = <(String, String)>{};

  bool isSelected(String section, InspectorField field) =>
      _selected.contains((section, field.label));

  void toggle(String section, InspectorField field) {
    final key = (section, field.label);
    if (!_selected.remove(key)) _selected.add(key);
    if (!isEmpty) onSelect?.call();
    notifyListeners();
  }

  List<InspectorField> get _fields => [
    for (final MapEntry(key: section, value: fields) in sections.entries)
      for (final field in fields)
        if (isSelected(section, field)) field,
  ];

  static String _line(InspectorField field) => '${field.label}: ${field.value}';

  @override
  bool get isEmpty => _fields.isEmpty;

  @override
  String get title => switch (_fields) {
    [final field] => field.label,
    final fields => '${fields.length} rows selected',
  };

  @override
  String? get detail => switch (_fields) {
    [final field] => field.recognized?.reading,
    _ => null,
  };

  @override
  List<RowAction> get actions => switch (_fields) {
    [final field] => [
      RowAction.copy('Copy value', Icons.copy, () => field.value),
      RowAction.copy('Copy line', Icons.short_text, () => _line(field)),
      ?decodeAction(field.recognized, policy: field.policy),
    ],
    final fields => [
      RowAction.copy(
        'Copy ${fields.length} rows',
        Icons.copy,
        () => fields.map(_line).join('\n'),
      ),
    ],
  };

  @override
  List<RowAction> get moreActions {
    final all = {
      for (final MapEntry(key: section, value: fields) in sections.entries)
        if (_selected.any((key) => key.$1 == section))
          for (final field in fields) (section, field.label),
    };
    return [
      if (all.length > _fields.length)
        RowAction('Select all', Icons.select_all, (_) {
          _selected.addAll(all);
          notifyListeners();
        }),
    ];
  }

  @override
  void clear() {
    if (_selected.isEmpty) return;
    _selected.clear();
    notifyListeners();
  }
}

/// A titled group of fields that starts closed. Tapping a row selects it.
class FieldSection extends StatefulWidget {
  const FieldSection({
    required this.title,
    required this.controller,
    required this.onSelected,
    super.key,
  });

  /// One of [FieldsController.sections].
  final String title;
  final FieldsController controller;

  /// Called with the row that was tapped.
  final void Function(BuildContext row) onSelected;

  @override
  State<FieldSection> createState() => _FieldSectionState();
}

class _FieldSectionState extends State<FieldSection> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final fields = widget.controller.sections[widget.title]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          widget.title,
          detail: '${fields.length}',
          isOpen: _open,
          onTap: () => setState(() => _open = !_open),
        ),
        if (_open && fields.isEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'None recorded',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (_open) ...[
          for (final field in fields)
            _FieldRow(
              field: field,
              columns: false,
              selected: widget.controller.isSelected(widget.title, field),
              onTap: (row) {
                widget.controller.toggle(widget.title, field);
                widget.onSelected(row);
              },
            ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

/// Fields with their short labels in a column. Tapping a row selects it.
class FieldTable extends StatelessWidget {
  const FieldTable({
    required this.title,
    required this.controller,
    required this.onSelected,
    super.key,
  });

  /// One of [FieldsController.sections].
  final String title;
  final FieldsController controller;

  /// Called with the row that was tapped.
  final void Function(BuildContext row) onSelected;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final field in controller.sections[title]!)
          _FieldRow(
            field: field,
            columns: true,
            selected: controller.isSelected(title, field),
            onTap: (row) {
              controller.toggle(title, field);
              onSelected(row);
            },
          ),
      ],
    ),
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(
    this.title, {
    this.detail,
    this.isOpen,
    this.onTap,
    super.key,
  });

  final String title;
  final String? detail;

  /// Null when the section can't be collapsed.
  final bool? isOpen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Semantics(
      header: true,
      expanded: isOpen,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    detail ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(color: muted),
                  ),
                ),
                if (isOpen case final isOpen?)
                  AnimatedRotation(
                    turns: isOpen ? .5 : 0,
                    duration: const Duration(milliseconds: 150),
                    child: Icon(Icons.expand_more, color: muted),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({
    required this.field,
    required this.columns,
    required this.selected,
    required this.onTap,
  });

  final InspectorField field;
  final bool columns;
  final bool selected;
  final void Function(BuildContext row) onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dark = scheme.brightness == Brightness.dark;
    final value = inspectorMono.copyWith(color: scheme.onSurface);
    final hint = field.recognized == null
        ? null
        : recognizedStyle(scheme.onSurface);
    // Long values, such as security policies, open up when selected.
    final maxLines = selected ? null : 2;
    final overflow = selected ? TextOverflow.clip : TextOverflow.ellipsis;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected
            ? scheme.primaryContainer.withValues(alpha: dark ? .45 : .6)
            : Colors.transparent,
        child: InkWell(
          onTap: () => onTap(context),
          onLongPress: () => onTap(context),
          child: Container(
            constraints: const BoxConstraints(minHeight: 36),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.fromLTRB(13, 7, 16, 7),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  width: 3,
                  color: selected ? scheme.primary : Colors.transparent,
                ),
              ),
            ),
            child: columns
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 2,
                        child: Text(
                          field.label,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 4,
                        child: Text(
                          field.value,
                          style: value.merge(hint),
                          maxLines: maxLines,
                          overflow: overflow,
                        ),
                      ),
                    ],
                  )
                : Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${field.label}: ',
                          style: TextStyle(
                            color: dark
                                ? const Color(0xffa9c7ff)
                                : const Color(0xff3858a0),
                          ),
                        ),
                        TextSpan(text: field.value, style: hint),
                      ],
                    ),
                    style: value,
                    maxLines: maxLines,
                    overflow: overflow,
                  ),
          ),
        ),
      ),
    );
  }
}
