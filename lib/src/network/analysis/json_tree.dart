import 'dart:convert';

/// JSONPath uses JSON-quoted bracket notation for non-identifier property names.
String appendJsonPath(String parent, Object key) => key is int
    ? '$parent[$key]'
    : RegExp(r'^[a-zA-Z_][a-zA-Z0-9_]*$').hasMatch(key as String)
    ? '$parent.$key'
    : '$parent[${jsonEncode(key)}]';
String appendJsonPointer(String parent, Object key) =>
    '$parent/${'$key'.replaceAll('~', '~0').replaceAll('/', '~1')}';

final class JsonNode {
  JsonNode({
    required this.index,
    required this.key,
    required this.value,
    required this.depth,
    required this.path,
    required this.pointer,
    this.parent,
  });
  final int index;
  final String key;
  final Object? value;
  final int depth;
  final String path;
  final String pointer;
  final int? parent;
  final List<int> children = [];
  bool get isContainer => value is Map || value is List;
  String get summary => value is Map
      ? '{${(value as Map<String, Object?>).length} fields}'
      : value is List
      ? '[${(value as List<Object?>).length} items]'
      : jsonEncode(value);
}

/// One pretty-printed line, including closing braces/brackets for open nodes.
final class JsonLine {
  const JsonLine({
    required this.node,
    required this.prefix,
    required this.value,
    required this.suffix,
    this.closing = false,
  });
  final JsonNode node;
  final String prefix;
  final String value;
  final String suffix;
  final bool closing;
  String get text => '$prefix$value$suffix';
}

/// Neighbors in an object or array, from node [first] to node [last] with
/// everything in them. Without a [parent], both are the whole document.
final class JsonPart {
  const JsonPart(this.parent, this.first, this.last);

  final int? parent;
  final int first;
  final int last;
}

/// Says why a text can't replace a [JsonPart].
final class JsonPartException implements Exception {
  const JsonPartException(this.message);

  final String message;
}

/// Bounded parsed index; widgets build only visible rows. Input follows the caller's capture policy.
final class JsonTreeModel {
  JsonTreeModel(String text, {int maxNodes = 50000, int maxDepth = 64}) {
    if (text.length > 1024 * 1024 || utf8.encode(text).length > 1024 * 1024) {
      throw const FormatException('JSON exceeds the 1 MiB explorer limit.');
    }
    final data = jsonDecode(text);
    void visit(
      Object? value,
      String key,
      String path,
      String pointer,
      int depth,
      int? parent,
    ) {
      if (nodes.length >= maxNodes || depth > maxDepth) {
        throw const FormatException(
          'JSON exceeds the explorer node or depth limit.',
        );
      }
      final node = JsonNode(
        index: nodes.length,
        key: key,
        value: value,
        depth: depth,
        path: path,
        pointer: pointer,
        parent: parent,
      );
      nodes.add(node);
      if (parent != null) nodes[parent].children.add(node.index);
      if (value is Map<String, Object?>) {
        for (final entry in value.entries) {
          visit(
            entry.value,
            entry.key,
            appendJsonPath(path, entry.key),
            appendJsonPointer(pointer, entry.key),
            depth + 1,
            node.index,
          );
        }
      } else if (value is List<Object?>) {
        for (var i = 0; i < value.length; i++) {
          visit(
            value[i],
            '$i',
            appendJsonPath(path, i),
            appendJsonPointer(pointer, i),
            depth + 1,
            node.index,
          );
        }
      }
    }

    visit(data, r'$', r'$', '', 0, null);
    expanded.add(0);
  }

  final List<JsonNode> nodes = [];
  final Set<int> expanded = {};

  /// The lines on screen: [expanded] containers are open, others are one line.
  List<JsonLine> get lines => _linesOf(0, expanded.contains);

  /// Every line under node [index], open or not.
  List<JsonLine> subtreeLines(int index) => _linesOf(index, (_) => true);

  List<JsonLine> _linesOf(int root, bool Function(int) isOpen) {
    final result = <JsonLine>[];
    void visit(int index) {
      final node = nodes[index];
      final parent = node.parent == null ? null : nodes[node.parent!];
      final prefix = parent?.value is Map ? '${jsonEncode(node.key)}: ' : '';
      final comma = parent != null && parent.children.last != index ? ',' : '';
      if (node.isContainer && node.children.isNotEmpty) {
        final object = node.value is Map;
        final open = object ? '{' : '[';
        final close = object ? '}' : ']';
        if (isOpen(index)) {
          result.add(
            JsonLine(node: node, prefix: prefix, value: open, suffix: ''),
          );
          for (final child in node.children) {
            visit(child);
          }
          result.add(
            JsonLine(
              node: node,
              prefix: '',
              value: close,
              suffix: comma,
              closing: true,
            ),
          );
        } else {
          result.add(
            JsonLine(
              node: node,
              prefix: prefix,
              value:
                  '$open … ${node.children.length} ${object ? 'fields' : 'items'} $close',
              suffix: comma,
            ),
          );
        }
      } else {
        result.add(
          JsonLine(
            node: node,
            prefix: prefix,
            value: jsonEncode(node.value),
            suffix: comma,
          ),
        );
      }
    }

    visit(root);
    return result;
  }

  List<int> get visible {
    final result = <int>[];
    void add(int index) {
      result.add(index);
      if (expanded.contains(index)) {
        for (final child in nodes[index].children) {
          add(child);
        }
      }
    }

    add(0);
    return result;
  }

  void toggle(int index) {
    if (!expanded.remove(index)) expanded.add(index);
  }

  void reveal(int index) {
    var parent = nodes[index].parent;
    while (parent != null) {
      expanded.add(parent);
      parent = nodes[parent].parent;
    }
  }

  List<int> search(String term) {
    if (term.trim().isEmpty) return [];
    final needle = term.toLowerCase();
    return nodes
        .where(
          (node) =>
              node.key.toLowerCase().contains(needle) ||
              !node.isContainer && node.summary.toLowerCase().contains(needle),
        )
        .take(500)
        .map((node) => node.index)
        .toList();
  }

  /// Returns false when expansion was capped; individual branches still work.
  bool expandAll({int maxContainers = 1000}) {
    final containers = nodes.where((node) => node.isContainer).toList();
    expanded.addAll(containers.take(maxContainers).map((node) => node.index));
    return containers.length <= maxContainers;
  }

  /// The document with [value] in place of node [index].
  String replace(int index, Object? value) {
    var node = nodes[index];
    var result = value;
    while (node.parent != null) {
      final container = nodes[node.parent!];
      result = switch (container.value) {
        final List<Object?> list => [...list]..[int.parse(node.key)] = result,
        final map => {...map! as Map<String, Object?>, node.key: result},
      };
      node = container;
    }
    return jsonEncode(result);
  }

  /// The smallest part with the nodes from [first] to [last], which is what can
  /// be replaced without breaking the rest.
  JsonPart partAround(int first, int last) {
    final around = <int>{};
    for (int? at = last; at != null; at = nodes[at].parent) {
      around.add(at);
    }
    var parent = nodes[first].parent;
    while (parent != null && !around.contains(parent)) {
      parent = nodes[parent].parent;
    }
    if (parent == null) return const JsonPart(null, 0, 0);
    int childWith(int node) {
      var child = node;
      while (nodes[child].parent != parent) {
        child = nodes[child].parent!;
      }
      return child;
    }

    return JsonPart(parent, childWith(first), childWith(last));
  }

  Iterable<int> _childrenOf(JsonPart part) => part.parent == null
      ? [0]
      : nodes[part.parent!].children.where(
          (child) => child >= part.first && child <= part.last,
        );

  /// How node [index] starts in an object, such as `"name": `.
  String nodeName(int index) => switch (nodes[index].parent) {
    final parent? when nodes[parent].value is Map =>
      '${jsonEncode(nodes[index].key)}: ',
    _ => '',
  };

  /// The lines of [part], without the indentation and the last comma.
  String textOf(JsonPart part) => [
    for (final child in _childrenOf(part))
      '${nodeName(child)}${copyValue(child)}',
  ].join(',\n');

  /// Reads [text] as something that can replace [part]: a map or list of its new
  /// members, or the new document.
  Object? parsePart(JsonPart part, String text) {
    final container = part.parent == null ? null : nodes[part.parent!];
    final isMap = container?.value is Map;
    final (open, close) = container == null
        ? ('', '')
        : isMap
        ? ('{', '}')
        : ('[', ']');
    // A comma after the last line is easy to leave there.
    final trimmed = text.trimRight();
    final members = container != null && trimmed.endsWith(',')
        ? trimmed.substring(0, trimmed.length - 1)
        : text;
    final Object? value;
    try {
      value = jsonDecode('$open$members$close');
    } on FormatException catch (error) {
      final offset = error.offset;
      if (offset == null || !text.trim().contains('\n')) {
        throw const JsonPartException(
          'Not valid JSON. Names and text need quotes.',
        );
      }
      final before = text.substring(
        0,
        (offset - open.length).clamp(0, text.length),
      );
      final line = '\n'.allMatches(before).length + 1;
      throw JsonPartException('Not valid JSON near line $line.');
    }
    if (container != null && isMap) {
      final others = {
        for (final child in container.children)
          if (child < part.first || child > part.last) nodes[child].key,
      };
      for (final key in (value! as Map<String, Object?>).keys) {
        if (others.contains(key)) {
          throw JsonPartException('There is already a ${jsonEncode(key)}.');
        }
      }
    }
    return value;
  }

  /// The document with what [parsePart] returned in place of [part].
  String replacePart(JsonPart part, Object? value) {
    if (part.parent == null) return jsonEncode(value);
    final container = nodes[part.parent!];
    final before = container.children.where((child) => child < part.first);
    final after = container.children.where((child) => child > part.last);
    return replace(
      container.index,
      value is Map<String, Object?>
          ? {
              for (final child in before) nodes[child].key: nodes[child].value,
              ...value,
              for (final child in after) nodes[child].key: nodes[child].value,
            }
          : [
              for (final child in before) nodes[child].value,
              ...value! as List<Object?>,
              for (final child in after) nodes[child].value,
            ],
    );
  }

  /// The document without [removed] and what is in them. The root stays.
  String removeAll(Set<int> removed) {
    Object? visit(int index) {
      final node = nodes[index];
      final kept = node.children.where((child) => !removed.contains(child));
      return switch (node.value) {
        Map() => {for (final child in kept) nodes[child].key: visit(child)},
        List() => [for (final child in kept) visit(child)],
        final value => value,
      };
    }

    return jsonEncode(visit(0));
  }

  String copyValue(int index) =>
      const JsonEncoder.withIndent('  ').convert(nodes[index].value);
}
