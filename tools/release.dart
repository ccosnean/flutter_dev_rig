import 'dart:io';

const _productPath = 'lib/src/core/product.dart';
final _version = RegExp(r'^\d+\.\d+\.\d+(-[0-9A-Za-z.-]+)?$');

/// `dart run tools/release.dart 0.2.0` prepares the release commit and tag.
/// `dart run tools/release.dart --verify v0.2.0` checks a tag and prints its
/// release notes; the release workflow uses it.
void main(List<String> args) {
  if (args.length == 2 && args.first == '--verify') {
    _verify(args[1]);
  } else if (args.length == 1 && _version.hasMatch(args.first)) {
    _prepare(args.first);
  } else {
    _fail('Usage: dart run tools/release.dart <version> | --verify <tag>');
  }
}

void _prepare(String version) {
  if (_run('git', ['status', '--porcelain']).isNotEmpty) {
    _fail('Commit or stash your changes first.');
  }
  if (_run('git', ['branch', '--show-current']) != 'main') {
    _fail('Release from main.');
  }
  if (_run('git', ['tag', '--list', 'v$version']).isNotEmpty) {
    _fail('Tag v$version already exists.');
  }
  final changelog = File('CHANGELOG.md');
  final text = changelog.readAsStringSync();
  final notes = _section(text, 'Unreleased');
  if (notes == null || notes.isEmpty) {
    _fail('Describe the changes under "## Unreleased" in CHANGELOG.md.');
  }

  changelog.writeAsStringSync(
    text.replaceFirst('## Unreleased', '## $version'),
  );
  final pubspec = File('pubspec.yaml');
  pubspec.writeAsStringSync(
    pubspec.readAsStringSync().replaceFirst(
      RegExp(r'^version: .+$', multiLine: true),
      'version: $version',
    ),
  );

  final product = File(_productPath);
  product.writeAsStringSync(
    product.readAsStringSync().replaceFirst(
      RegExp("devRigVersion = '.+'"),
      "devRigVersion = '$version'",
    ),
  );

  // The example's lockfile records this package's version.
  _run('flutter', ['pub', 'get'], directory: 'example');
  _verify('v$version', printNotes: false);
  _run('git', ['commit', '-am', 'Release $version']);
  _run('git', ['tag', '-a', 'v$version', '-m', 'Dev Rig $version']);
  stdout.writeln(
    'Committed and tagged v$version. Publish it with:\n'
    '  git push --atomic origin main v$version',
  );
}

void _verify(String tag, {bool printNotes = true}) {
  final version = tag.startsWith('v') ? tag.substring(1) : '';
  if (!_version.hasMatch(version)) _fail('$tag is not a version tag.');
  final pubspec = File('pubspec.yaml').readAsStringSync();
  if (!pubspec.split('\n').contains('version: $version')) {
    _fail('pubspec.yaml does not match $version.');
  }
  if (!File(_productPath)
      .readAsStringSync()
      .contains("devRigVersion = '$version'")) {
    _fail('$_productPath does not match $version.');
  }
  final notes = _section(File('CHANGELOG.md').readAsStringSync(), version);
  if (notes == null || notes.isEmpty) _fail('CHANGELOG.md has no $version.');
  if (!printNotes) return;
  stdout.writeln(
    '$notes\n\n'
    '[flutter_dev_rig $version on pub.dev]'
    '(https://pub.dev/packages/flutter_dev_rig/versions/$version)',
  );
}

/// The body under `## <title>`, up to the next `## ` heading.
String? _section(String changelog, String title) {
  final body = <String>[];
  var found = false;
  for (final line in changelog.split('\n')) {
    if (line.startsWith('## ')) {
      if (found) break;
      found = line.substring(3).split(' ').first == title;
    } else if (found) {
      body.add(line);
    }
  }
  return found ? body.join('\n').trim() : null;
}

String _run(String command, List<String> args, {String? directory}) {
  final result = Process.runSync(command, args, workingDirectory: directory);
  if (result.exitCode != 0) {
    _fail('$command ${args.join(' ')} failed:\n${result.stderr}');
  }
  return (result.stdout as String).trim();
}

Never _fail(String message) {
  stderr.writeln(message);
  exit(1);
}
