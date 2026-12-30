import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_dev_rig/src/network/explorer/json_controller.dart';
import 'package:flutter_dev_rig/src/network/explorer/json_edit.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const data = {
    'user': {
      'name': 'Ada',
      'roles': ['admin', 'editor'],
    },
    'count': 2,
    'empty': <Object?>[],
  };
  late JsonController json;
  setUp(() => json = JsonController(jsonEncode(data)));
  tearDown(() => json.dispose());

  int position(String text) =>
      json.lines.indexWhere((line) => line.text.trimLeft().startsWith(text));
  void tap(String text) => json.select(json.lines[position(text)], add: true);
  List<String> selected() => [
    for (final line in json.lines)
      if (json.isSelected(line)) line.text.trim(),
  ];

  test('selecting an object selects everything in it', () {
    tap('"user"');
    expect(selected(), [
      '"user": {',
      '"name": "Ada",',
      '"roles": [',
      '"admin",',
      '"editor"',
      ']',
      '},',
    ]);
    expect(json.title, r'$.user');
    expect(json.actions.take(2).map((a) => a.label), [
      'Copy object',
      'Copy line',
    ]);
    expect(jsonDecode(json.actions[0].text!()), data['user']);
    expect(json.actions[1].text!(), '"user": {');
  });

  test('the closing bracket selects the same object', () {
    tap(']');
    expect(json.title, r'$.user.roles');
  });

  test('text is copied without quotes, and a line with its key', () {
    tap('"name"');
    expect(json.actions[0].text!(), 'Ada');
    expect(json.actions[1].text!(), '"name": "Ada"');
  });

  test('a tap replaces the selection, and a second one clears it', () {
    void only(String text) =>
        json.select(json.lines[position(text)], add: json.isSelecting);
    only('"name"');
    only('"count"');
    expect(selected(), ['"count": 2,']);
    only('"user"');
    expect(json.title, r'$.user');
    only('"admin"');
    expect(selected(), ['"admin",']);
    only('"admin"');
    expect(json.isEmpty, isTrue);
  });

  test('holding a row lets taps add others until nothing is selected', () {
    void only(String text) =>
        json.select(json.lines[position(text)], add: json.isSelecting);
    json
      ..startRange(position('"roles"'), add: true)
      ..endRange();
    // Without dragging it's the whole array, as for a tap.
    expect(json.title, r'$.user.roles');
    expect(json.detail, 'Tap more rows to add them');
    only('"count"');
    expect(json.title, '5 lines selected');
    only('"count"');
    only('"roles"');
    expect(json.isEmpty, isTrue);
    expect(json.isSelecting, isFalse);
    only('"name"');
    only('"count"');
    expect(selected(), ['"count": 2,']);
  });

  test('added taps select and remove rows', () {
    tap('"name"');
    tap('"count"');
    expect(selected(), ['"name": "Ada",', '"count": 2,']);
    expect(json.title, '2 lines selected');
    // Shared indentation and the last comma are dropped.
    expect(json.actions.single.text!(), '  "name": "Ada",\n"count": 2');
    tap('"name"');
    expect(selected(), ['"count": 2,']);
    tap('"count"');
    expect(json.isEmpty, isTrue);
  });

  test('a tap inside a selected object narrows the selection to it', () {
    tap('"user"');
    tap('"admin"');
    expect(selected(), ['"admin",']);
  });

  test('selecting an object absorbs the rows picked in it', () {
    tap('"admin"');
    tap('"user"');
    expect(json.title, r'$.user');
    tap('"user"');
    expect(json.isEmpty, isTrue);
  });

  test('a range takes the exact lines, in either direction', () {
    json
      ..startRange(position('"roles"'), add: false)
      ..extendRange(position('"name"'))
      ..extendRange(position('"admin"'))
      ..endRange();
    expect(selected(), ['"roles": [', '"admin",']);
    expect(json.actions.single.label, 'Copy 2 lines');
    expect(json.actions.single.text!(), '"roles": [\n  "admin"');
  });

  test('a range over one whole object counts as that object', () {
    json
      ..startRange(position('"roles"'), add: false)
      ..extendRange(position(']'))
      ..endRange();
    expect(json.title, r'$.user.roles');
    expect(json.actions.first.label, 'Copy array');
  });

  test('a collapsed object in a range brings its content', () {
    json
      ..toggle(json.lines[position('"user"')].node.index)
      ..startRange(position('"user"'), add: false)
      ..extendRange(position('"count"'))
      ..endRange();
    expect(json.actions.single.label, 'Copy 8 lines');
    expect(
      jsonDecode('{${json.actions.single.text!()}}'),
      {...data}..remove('empty'),
    );
  });

  test('a new range keeps the rows already selected', () {
    tap('"count"');
    json
      ..startRange(position('"admin"'), add: true)
      ..extendRange(position('"editor"'))
      ..endRange();
    expect(selected(), ['"admin",', '"editor"', '"count": 2,']);
  });

  test('selection survives collapsing and expanding', () {
    tap('"name"');
    json.collapseAll();
    expect(json.title, r'$.user.name');
    json.expandAll();
    expect(selected(), ['"name": "Ada",']);
  });

  test('search reveals matches in collapsed objects and steps through', () {
    final revealed = <int>[];
    json
      ..onReveal = revealed.add
      ..collapseAll()
      ..find('ad');
    expect(json.matches, hasLength(2)); // Ada and admin.
    expect(json.lines[revealed.single].text, contains('Ada'));
    json.nextMatch(1);
    expect(json.lines[revealed.last].text, contains('admin'));
    json.nextMatch(1);
    expect(json.matchIndex, 0);
  });

  test('other text has no lines and copies as it is', () {
    final text = JsonController('<html>');
    addTearDown(text.dispose);
    expect(text.tree, isNull);
    expect(text.isEmpty, isTrue);
  });

  test('editing keeps the rest, and what is collapsed', () {
    final json = JsonController('{"a":{"b":[1,2,3]},"c":{"d":null}}');
    addTearDown(json.dispose);
    final tree = json.tree!;
    int at(String pointer) =>
        tree.nodes.indexWhere((node) => node.pointer == pointer);
    expect(tree.replace(at('/a/b/1'), {'x': 1}), contains('[1,{"x":1},3]'));
    expect(tree.replace(0, 'all'), '"all"');
    expect(tree.removeAll({at('/a/b/0')}), '{"a":{"b":[2,3]},"c":{"d":null}}');
    expect(tree.removeAll({at('/a')}), '{"c":{"d":null}}');
    // The original is untouched.
    expect(json.lines, hasLength(12));

    json.toggle(at('/a'));
    final edited = JsonController(tree.replace(at('/c/d'), true))
      ..continueFrom(json);
    addTearDown(edited.dispose);
    expect(edited.lines.map((line) => line.text), [
      '{',
      '"a": { … 1 fields },',
      '"c": {',
      '"d": true',
      '}',
      '}',
    ]);
  });

  group('editing', () {
    late JsonController json;
    String? result;
    setUp(() {
      result = null;
      json = JsonController(
        jsonEncode(data),
        onEdited: (text) => result = text,
      );
    });
    tearDown(() => json.dispose());

    int at(String text) =>
        json.lines.indexWhere((line) => line.text.trimLeft().startsWith(text));
    void edit(String from, [String? to]) {
      json
        ..clear()
        ..startRange(at(from), add: true)
        ..extendRange(at(to ?? from))
        ..endRange()
        ..startEdit();
    }

    Object? apply() {
      expect(json.edit!.canApply, isTrue, reason: json.edit!.error);
      json.applyEdit();
      return jsonDecode(result!);
    }

    test('a value is changed by its type, without quotes', () {
      edit('"name"');
      final change = json.edit!;
      expect((change.valueType, change.field.text), (JsonEditType.text, 'Ada'));
      change.field.text = 'Say "hi"\n\\o/';
      expect((apply()! as Map)['user']['name'], 'Say "hi"\n\\o/');
      change
        ..valueType = JsonEditType.number
        ..field.text = '1.';
      expect((change.canApply, change.error), (false, 'Not a number.'));
      change.field.text = '-1.5';
      expect((apply()! as Map)['user']['name'], -1.5);
      change.valueType = JsonEditType.nothing;
      expect((apply()! as Map)['user'], containsPair('name', null));
      change
        ..valueType = JsonEditType.text
        ..field.text = 'x'
        ..valueType = JsonEditType.raw;
      expect(change.field.text, '"name": "x"');
      change.field.text = '"first": "Ada",\n"last": [1],';
      expect((apply()! as Map)['user'], {
        'first': 'Ada',
        'last': [1],
        'roles': ['admin', 'editor'],
      });
    });

    test('a block is edited with its name, and keeps its place', () {
      edit('"roles"');
      expect(json.edit!.isValue, isFalse);
      expect(json.edit!.field.text, '"roles": [\n  "admin",\n  "editor"\n]');
      json.edit!.field.text = '"tags": []';
      expect((apply()! as Map)['user'], {'name': 'Ada', 'tags': <Object?>[]});
      expect((jsonDecode(result!) as Map).keys, ['user', 'count', 'empty']);
    });

    test('several lines are edited together', () {
      edit('"admin"', '"editor"');
      expect(json.edit!.field.text, '"admin",\n"editor"');
      expect(json.editedLines, (at('"admin"'), at('"editor"')));
      json.edit!.field.text = '"a",\n"b",\n"c"';
      expect((apply()! as Map)['user']['roles'], ['a', 'b', 'c']);
    });

    test('half an object is edited as a whole, and says so', () {
      json
        ..startRange(at('"admin"'), add: true)
        ..extendRange(at('"count"'))
        ..endRange();
      expect(json.actions.map((action) => action.label), [
        'Edit 8 lines',
        'Copy 5 lines',
      ]);
      json.startEdit();
      expect(json.edit!.field.text, startsWith('"user": {'));
      expect(json.edit!.field.text, endsWith('"count": 2'));
    });

    test('mistakes are located', () {
      edit('"name"', '"roles"');
      final change = json.edit!;
      change.field.text = '"name": "Ada",\n"roles": [\n  admin\n]';
      expect(change.error, 'Not valid JSON near line 3.');
      // This would end the object around it.
      change.field.text = '"a": 1}, {"b": 2';
      expect(change.canApply, isFalse);
      change.field.text = ' ';
      expect((change.canApply, change.error), (false, null));

      edit('"count"');
      json.edit!
        ..valueType = JsonEditType.raw
        ..field.text = '"user": 1';
      expect(json.edit!.error, 'There is already a "user".');
    });

    test('several rows are removed at once', () {
      json
        ..startRange(at('"admin"'), add: true)
        ..endRange()
        ..select(json.lines[at('"count"')], add: true);
      final remove = json.actions.last;
      expect(remove.label, 'Remove');
    });

    test('new lines continue the indentation', () {
      TextEditingValue type(String before, String after) {
        final text = '$before$after';
        return jsonIndentation.formatEditUpdate(
          TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: before.length),
          ),
          TextEditingValue(
            text: '$before\n$after',
            selection: TextSelection.collapsed(offset: before.length + 1),
          ),
        );
      }

      expect(type('  "a": 1,', '').text, '  "a": 1,\n  ');
      final inside = type('  "a": {', '}');
      expect(inside.text, '  "a": {\n    \n  }');
      expect(inside.selection.start, 13);
    });
  });
}
