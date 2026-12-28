import 'dart:io';

/// A small repository guard, not a dependency on a monorepo build system.
void main() {
  final errors = <String>[];
  final forbidden = <String, Set<String>>{
    'dev_rig_core': {
      'flutter',
      'dio',
      'dio_dev_rig',
      'flutter_dev_rig',
      'network_dev_rig',
    },
    'dio_dev_rig': {'flutter', 'flutter_dev_rig', 'network_dev_rig'},
    'flutter_dev_rig': {'dio', 'dio_dev_rig', 'network_dev_rig'},
    'network_dev_rig': {'dio', 'dio_dev_rig'},
  };
  // Command-line tools import analysis.dart, so it can't pull in Flutter.
  const flutterFree = [
    'packages/network_dev_rig/lib/analysis.dart',
    'packages/network_dev_rig/lib/src/analysis/',
  ];
  final imports = RegExp(r'''(?:import|export)\s+['"]([^'"]+)['"]''');
  for (final package in forbidden.keys) {
    final pubspec = File('packages/$package/pubspec.yaml').readAsStringSync();
    for (final dependency in forbidden[package]!) {
      if (RegExp('^  $dependency:', multiLine: true).hasMatch(pubspec)) {
        errors.add('$package must not depend on $dependency');
      }
    }
    for (final file in Directory(
      'packages/$package/lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      for (final match in imports.allMatches(file.readAsStringSync())) {
        final uri = match.group(1)!;
        if (uri == 'dart:io') errors.add('${file.path}: unconditional dart:io');
        if (!uri.startsWith('package:')) continue;
        final parts = uri.substring('package:'.length).split('/');
        if (forbidden[package]!.contains(parts.first)) {
          errors.add('${file.path}: forbidden import $uri');
        }
        if (flutterFree.any(file.path.startsWith) &&
            const {'flutter', 'flutter_dev_rig'}.contains(parts.first)) {
          errors.add('${file.path}: must stay free of Flutter, imports $uri');
        }
        if (parts.first != package && parts.length > 1 && parts[1] == 'src') {
          errors.add('${file.path}: cross-package implementation import $uri');
        }
      }
    }
  }
  if (errors.isNotEmpty) {
    stderr.writeln(errors.join('\n'));
    exitCode = 1;
  } else {
    stdout.writeln('Package boundaries are valid.');
  }
}
