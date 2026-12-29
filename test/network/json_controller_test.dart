import 'dart:convert';

import 'package:flutter_dev_rig/src/network/explorer/json_controller.dart';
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

  test('taps add and remove rows', () {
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
}
