import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../analysis/analysis.dart';
import '../design/inspector_style.dart';
import '../explorer/decoded_sheet.dart';
import 'field_edit.dart';
import 'row_selection.dart';

/// A label and value, such as a header.
final class InspectorField {
  InspectorField(this.label, this.value, {this.policy})
    : _values = [value],
      _isUnique = true;

  /// One of several headers that may have the same name.
  InspectorField.header(this.label, this.value)
    : policy = null,
      _values = [value],
      _isUnique = false;

  InspectorField._header(this.label, this._values, this.policy)
    : value = _values.join(', '),
      _isUnique = true;

  final String label;
  final String value;
  final RedactionPolicy? policy;
  final List<String> _values;
  final bool _isUnique;

  /// Identifies it in its section, also after an update if labels are unique.
  Object get id => _isUnique ? label : this;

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
  FieldsController({this.onEdited});

  /// Gets all fields of a section after a change. Null when they can't be
  /// changed.
  final void Function(String section, List<InspectorField> fields)? onEdited;

  /// The sections on the page, by title.
  Map<String, List<InspectorField>> sections = const {};

  VoidCallback? onSelect;

  /// Sections and IDs rather than fields, so a selection survives updates
  /// to a request that is still running.
  final _selected = <(String, Object)>{};

  bool isSelected(String section, InspectorField field) =>
      _selected.contains((section, field.id));

  /// Whether taps add and remove rows, as for JSON lines.
  var _selecting = false;

  /// Selects only this row, or nothing if it was the only one. Several can be
  /// selected after [hold], or with a modifier key.
  void tap(String section, InspectorField field) {
    final keyboard = HardwareKeyboard.instance;
    final key = (section, field.id);
    final add =
        _selecting || keyboard.isControlPressed || keyboard.isMetaPressed;
    final wasSelected = _selected.contains(key);
    if (add) {
      wasSelected ? _selected.remove(key) : _selected.add(key);
    } else {
      final wasOnlyThis = wasSelected && _selected.length == 1;
      _selected.clear();
      if (!wasOnlyThis) _selected.add(key);
    }
    _changed();
  }

  /// Adds this row, and lets taps add others.
  void hold(String section, InspectorField field) {
    _selecting = true;
    _selected.add((section, field.id));
    _changed();
  }

  void _changed() {
    if (_selected.isEmpty) _selecting = false;
    if (!isEmpty) onSelect?.call();
    notifyListeners();
  }

  List<InspectorField> get _fields => [
    for (final MapEntry(key: section, value: fields) in sections.entries)
      for (final field in fields)
        if (isSelected(section, field)) field,
  ];

  // Editing

  @override
  FieldEdit? get edit => _edit;
  FieldEdit? _edit;

  RowAction? _editAction(String label) => onEdited == null
      ? null
      : RowAction(label, Icons.edit_outlined, (_) => _startEdit());

  RowAction get _removeAction => RowAction('Remove', Icons.delete_outline, (_) {
    final section = _selected.first.$1;
    final removed = _fields;
    clear();
    onEdited!(section, [
      for (final field in sections[section]!)
        if (!removed.contains(field)) field,
    ]);
  });

  void _startEdit() {
    _edit = FieldEdit(_selected.first.$1, _fields);
    notifyListeners();
  }

  /// Opens an empty field at the end of [section].
  void add(String section) {
    clear();
    // Other rows on the page may be selected.
    onSelect?.call();
    _edit = FieldEdit(section, const []);
    notifyListeners();
  }

  @override
  void cancelEdit() {
    final edit = _edit;
    if (edit == null) return;
    _edit = null;
    notifyListeners();
    // Its text fields are still on screen in this frame.
    WidgetsBinding.instance.addPostFrameCallback((_) => edit.dispose());
  }

  @override
  void applyEdit() {
    final edit = _edit;
    if (edit == null || !edit.canApply) return;
    final result = edit.result;
    final before = sections[edit.section]!;
    clear();
    cancelEdit();
    // The new ones take the place of the first that they replace.
    onEdited!(edit.section, [
      for (final field in before)
        if (field == edit.fields.firstOrNull)
          ...result
        else if (!edit.fields.contains(field))
          field,
      if (edit.fields.isEmpty) ...result,
    ]);
  }

  @override
  void dispose() {
    _edit?.dispose();
    super.dispose();
  }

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
    [final field] =>
      field.recognized?.reading ??
          (_selecting ? 'Tap more rows to add them' : null),
    _ => null,
  };

  @override
  List<RowAction> get actions => switch (_fields) {
    [final field] => [
      ?_editAction('Edit'),
      RowAction.copy('Copy value', Icons.copy, () => field.value),
      if (onEdited == null)
        RowAction.copy('Copy line', Icons.short_text, () => _line(field)),
      ?decodeAction(field.recognized, policy: field.policy),
    ],
    final fields => [
      ?_editAction('Edit ${fields.length} rows'),
      RowAction.copy(
        'Copy ${fields.length} rows',
        Icons.copy,
        () => fields.map(_line).join('\n'),
      ),
      if (onEdited != null) _removeAction,
    ],
  };

  @override
  List<RowAction> get moreActions {
    final all = {
      for (final MapEntry(key: section, value: fields) in sections.entries)
        if (_selected.any((key) => key.$1 == section))
          for (final field in fields) (section, field.id),
    };
    return [
      if ((onEdited, _fields) case (_?, [final field])) ...[
        _removeAction,
        RowAction.copy('Copy line', Icons.short_text, () => _line(field)),
      ],
      if (all.length > _fields.length)
        RowAction('Select all', Icons.select_all, (_) {
          _selected.addAll(all);
          _selecting = true;
          notifyListeners();
        }),
    ];
  }

  @override
  void clear() {
    if (_selected.isEmpty) return;
    _selected.clear();
    _selecting = false;
    notifyListeners();
  }
}

/// A titled group of fields that starts closed. Tapping a row selects it.
///
/// Fields that can be edited are edited where they are, and can be added.
class FieldSection extends StatefulWidget {
  const FieldSection({
    required this.title,
    required this.controller,
    required this.onSelected,
    this.enabled = true,
    this.action,
    super.key,
  });

  /// One of [FieldsController.sections].
  final String title;
  final FieldsController controller;

  /// Called with the row that was tapped.
  final void Function(BuildContext row) onSelected;

  /// Whether rows can be selected.
  final bool enabled;

  /// Shown next to the title.
  final Widget? action;

  @override
  State<FieldSection> createState() => _FieldSectionState();
}

class _FieldSectionState extends State<FieldSection> {
  var _open = false;

  @override
  Widget build(BuildContext context) {
    final FieldSection(:title, :controller, :onSelected, :action) = widget;
    final fields = controller.sections[title]!;
    final edit = controller.edit?.section == title ? controller.edit : null;
    final canEdit = controller.onEdited != null;
    final heading = SectionHeading(
      title,
      detail: '${fields.length}',
      isOpen: _open || edit != null,
      onTap: edit == null ? () => setState(() => _open = !_open) : null,
    );
    final isFree = widget.enabled && edit == null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (action == null)
          heading
        else
          Row(
            children: [
              Expanded(child: heading),
              // Large text wraps, so the title keeps some room.
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: MediaQuery.sizeOf(context).width * .45,
                ),
                child: action,
              ),
              const SizedBox(width: 16),
            ],
          ),
        if (_open && fields.isEmpty && !canEdit)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Text(
              'None recorded',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
        if (_open || edit != null) ...[
          for (final field in fields)
            if (edit != null && field == edit.fields.firstOrNull)
              _editCard(edit)
            else if (edit == null || !edit.fields.contains(field))
              IgnorePointer(
                ignoring: !isFree,
                child: Opacity(
                  opacity: isFree ? 1 : .5,
                  child: _FieldRow(
                    field: field,
                    columns: false,
                    selected: controller.isSelected(title, field),
                    onTap: (row) {
                      controller.tap(title, field);
                      onSelected(row);
                    },
                    onHold: (row) {
                      controller.hold(title, field);
                      onSelected(row);
                    },
                  ),
                ),
              ),
          if (edit != null && edit.fields.isEmpty)
            _editCard(edit)
          else if (canEdit)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                ),
                onPressed: isFree
                    ? () {
                        // It stays open when the new one is there.
                        _open = true;
                        controller.add(title);
                      }
                    : null,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add header'),
              ),
            ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }

  Widget _editCard(FieldEdit edit) => FieldEditCard(
    edit,
    onApply: widget.controller.applyEdit,
    onCancel: widget.controller.cancelEdit,
  );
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
              controller.tap(title, field);
              onSelected(row);
            },
            onHold: (row) {
              controller.hold(title, field);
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
                Expanded(
                  // The detail goes under a title that needs the whole width.
                  child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (detail case final detail?)
                        Text(
                          detail,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: muted,
                          ),
                        ),
                    ],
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
    required this.onHold,
  });

  final InspectorField field;
  final bool columns;
  final bool selected;
  final void Function(BuildContext row) onTap;
  final void Function(BuildContext row) onHold;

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
          onLongPress: () => onHold(context),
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
                          style: TextStyle(color: jsonKeyColor(scheme)),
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
