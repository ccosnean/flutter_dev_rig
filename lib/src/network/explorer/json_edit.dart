import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../analysis/analysis.dart';
import '../design/inspector_style.dart';
import '../widgets/row_selection.dart';

/// Longer text makes typing slow, so it can only be replaced as a whole.
const maxEditableLength = 10000;

enum JsonEditType {
  text('Text'),
  number('Number'),
  yes('true'),
  no('false'),
  nothing('null'),

  /// The lines as they are, with their names.
  raw('Raw');

  const JsonEditType(this.label);

  final String label;

  bool get hasField => this == text || this == number || this == raw;
}

/// A change to a part of a JSON text that isn't applied yet.
///
/// A single value is edited by its type, without quotes or escapes. Anything
/// longer is edited as its lines.
class JsonEdit extends ChangeNotifier implements PendingEdit {
  JsonEdit(this._tree, this.part) {
    final value = _tree.nodes[part.first].value;
    isValue = part.first == part.last && (value is! Map && value is! List);
    if (isValue) {
      _type = switch (value) {
        String() => JsonEditType.text,
        num() => JsonEditType.number,
        true => JsonEditType.yes,
        false => JsonEditType.no,
        _ => JsonEditType.nothing,
      };
    }
    var initial = switch (value) {
      _ when !isValue => _tree.textOf(part),
      final String text => text,
      final num number => '$number',
      _ => '',
    };
    isTooLong = initial.length > maxEditableLength;
    if (isTooLong) initial = '';
    field = JsonEditingController(
      initial,
      isCode: () => _type == JsonEditType.raw,
    )..addListener(_onChanged);
    // Typing replaces a value, but not a whole block.
    field.selection = isValue
        ? TextSelection(baseOffset: 0, extentOffset: initial.length)
        : const TextSelection.collapsed(offset: 0);
  }

  final JsonTreeModel _tree;
  final JsonPart part;

  /// Whether this is about one text, number, boolean or null.
  late final bool isValue;

  /// Whether the field starts empty because the original is too long.
  late final bool isTooLong;
  late final JsonEditingController field;

  JsonEditType get valueType => _type;
  var _type = JsonEditType.raw;
  set valueType(JsonEditType type) {
    if (type == _type) return;
    if (type == JsonEditType.raw) {
      final value = _value;
      final name = _tree.nodeName(part.first);
      field.text = value == null
          ? '$name${jsonEncode(field.text)}'
          : '$name${jsonEncode(value.$1)}';
    } else if (_type == JsonEditType.raw && type.hasField) {
      // Only the value matters again, not the name.
      final value = _tree.nodes[part.first].value;
      field.text = value is String || value is num ? '$value' : '';
    }
    _type = type;
    _onChanged();
  }

  /// Where the change is, such as `$.user.name`.
  String get title => part.first == part.last
      ? _tree.nodes[part.first].path
      : _tree.nodes[part.parent!].path;

  /// The new value in a record, as it can be null. Null if it isn't valid.
  (Object?,)? get _value => switch (_type) {
    JsonEditType.text => (field.text,),
    JsonEditType.number => switch (_tryDecode(field.text)) {
      final num number => (number,),
      _ => null,
    },
    JsonEditType.yes => (true,),
    JsonEditType.no => (false,),
    JsonEditType.nothing => (null,),
    JsonEditType.raw => null,
  };

  static Object? _tryDecode(String text) {
    try {
      return jsonDecode(text);
    } on FormatException {
      return null;
    }
  }

  void _onChanged() {
    _checked = null;
    notifyListeners();
  }

  /// The result is the lines as a value, checked once per change.
  (Object?, String?)? _checked;

  (Object?, String?) get _raw => _checked ??= () {
    try {
      return (_tree.parsePart(part, field.text), null);
    } on JsonPartException catch (error) {
      return (null, error.message);
    }
  }();

  bool get _isEmpty => _type == JsonEditType.raw && field.text.trim().isEmpty;

  /// Why it can't be applied. An empty field isn't worth explaining.
  String? get error => switch (_type) {
    _ when _isEmpty => null,
    JsonEditType.raw => _raw.$2,
    JsonEditType.number when _value == null => 'Not a number.',
    _ => null,
  };

  @override
  bool get canApply => !_isEmpty && error == null;

  /// They take several taps on a phone keyboard.
  @override
  List<(String, String)> get symbols => _type == JsonEditType.raw
      ? const [('"', '"'), (': ', ''), (',', ''), ('{', '}'), ('[', ']')]
      : const [];

  @override
  void type(String before, String after) => field.surround(before, after);

  /// The whole JSON text with the change. Only if [canApply].
  String get result => _type == JsonEditType.raw
      ? _tree.replacePart(part, _raw.$1)
      : _tree.replace(part.first, _value!.$1);

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }
}

/// Colors JSON like the lines around the field.
class JsonEditingController extends TextEditingController {
  JsonEditingController(String text, {required this.isCode})
    : super(text: text);

  /// Whether the text is JSON, and not the content of a text value.
  final bool Function() isCode;

  static final _token = RegExp(
    r'("(?:\\.|[^"\\\n])*")(\s*:)?|-?\d[\d.eE+-]*|\btrue\b|\bfalse\b|\bnull\b',
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    required bool withComposing,
    TextStyle? style,
  }) {
    if (!isCode()) return TextSpan(text: text, style: style);
    final scheme = Theme.of(context).colorScheme;
    final spans = <TextSpan>[];
    var from = 0;
    for (final match in _token.allMatches(text)) {
      if (match.start > from) {
        spans.add(TextSpan(text: text.substring(from, match.start)));
      }
      final Object? value = switch (match[0]!) {
        'true' || 'false' => true,
        'null' => null,
        final token when token.startsWith('"') => token,
        _ => 0,
      };
      spans.add(
        TextSpan(
          text: match[0],
          style: TextStyle(
            color: match[2] == null
                ? jsonValueColor(scheme, value)
                : jsonKeyColor(scheme),
          ),
        ),
      );
      from = match.end;
    }
    spans.add(TextSpan(text: text.substring(from)));
    return TextSpan(style: style, children: spans);
  }

  /// Types [before] and [after] around the selection.
  void surround(String before, [String after = '']) {
    final range = selection.isValid
        ? selection
        : TextSelection.collapsed(offset: text.length);
    final inside = range.textInside(text);
    value = TextEditingValue(
      text:
          '${range.textBefore(text)}$before$inside$after'
          '${range.textAfter(text)}',
      selection: TextSelection.collapsed(
        offset: range.start + before.length + inside.length,
      ),
    );
  }
}

/// Starts new lines below the start of the last one, and deeper in a bracket.
final jsonIndentation = TextInputFormatter.withFunction((before, after) {
  final cursor = after.selection.baseOffset;
  final typedLine =
      before.selection.isValid &&
      after.selection.isCollapsed &&
      cursor == before.selection.start + 1 &&
      after.text.length ==
          before.text.length -
              (before.selection.end - before.selection.start) +
              1 &&
      after.text[cursor - 1] == '\n';
  if (!typedLine) return after;
  final line = after.text.substring(0, cursor - 1).split('\n').last;
  final margin = RegExp('^ *').stringMatch(line)!;
  final opens =
      line.trimRight().endsWith('{') || line.trimRight().endsWith('[');
  final rest = after.text.substring(cursor);
  final closes = rest.startsWith('}') || rest.startsWith(']');
  final indent = opens ? '$margin  ' : margin;
  return TextEditingValue(
    text:
        '${after.text.substring(0, cursor)}$indent'
        '${opens && closes ? '\n$margin' : ''}$rest',
    selection: TextSelection.collapsed(offset: cursor + indent.length),
  );
});
