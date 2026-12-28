import 'dart:io';

/// Keeps the layers inside lib/ apart, so command-line scripts work without
/// Flutter and unused features stay easy for the compiler to drop.
void main() {
  // Path prefix -> packages and layers it must not import.
  const forbidden = {
    'lib/headless.dart': ['package:flutter/', 'lib/src/app/'],
    'lib/src/core/': [
      'package:flutter/',
      'package:dio/',
      'lib/src/app/',
      'lib/src/dio/',
      'lib/src/network/',
    ],
    'lib/src/dio/': ['package:flutter/', 'lib/src/app/', 'lib/src/network/'],
    'lib/src/app/': ['package:dio/', 'lib/src/dio/', 'lib/src/network/'],
    'lib/src/network/': ['package:dio/', 'lib/src/dio/'],
    'lib/src/network/analysis/': [
      'package:flutter/',
      'lib/src/app/',
      'lib/src/network/explorer/',
      'lib/src/network/screens/',
      'lib/src/network/widgets/',
      'lib/src/network/design/',
    ],
  };
  const self = 'package:flutter_dev_rig/';
  final errors = <String>[];
  final directive = RegExp(
    r'''^(?:import|export)\s+['"]([^'"]+)['"]''',
    multiLine: true,
  );
  for (final file in Directory(
    'lib',
  ).listSync(recursive: true).whereType<File>()) {
    if (!file.path.endsWith('.dart')) continue;
    for (final match in directive.allMatches(file.readAsStringSync())) {
      final uri = match.group(1)!;
      if (uri == 'dart:io') errors.add('${file.path}: unconditional dart:io');
      final target = uri.startsWith(self)
          ? 'lib/${uri.substring(self.length)}'
          : uri.contains(':')
          ? uri
          : Uri.parse(file.path).resolve(uri).path;
      forbidden.forEach((layer, banned) {
        if (file.path.startsWith(layer) && banned.any(target.startsWith)) {
          errors.add('${file.path}: must not import $uri');
        }
      });
    }
  }
  if (errors.isNotEmpty) {
    stderr.writeln(errors.join('\n'));
    exitCode = 1;
  } else {
    stdout.writeln('Layer boundaries are valid.');
  }
}
