import 'dart:io';

/// Every published package. They always share one version.
const packages = [
  'dev_rig_core',
  'flutter_dev_rig',
  'dio_dev_rig',
  'network_dev_rig',
];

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
  for (final package in packages) {
    final file = File('packages/$package/CHANGELOG.md');
    file.writeAsStringSync(
      file.readAsStringSync().replaceFirst(
        '# Changelog\n',
        '# Changelog\n\n## $version\n\n$notes\n',
      ),
    );
  }
  for (final path in [
    for (final package in packages) 'packages/$package/pubspec.yaml',
    'example/showcase/pubspec.yaml',
    'README.md',
  ]) {
    final file = File(path);
    file.writeAsStringSync(_bump(file.readAsStringSync(), version));
  }

  _run('flutter', ['pub', 'get']);
  _verify('v$version', printNotes: false);
  _run('git', ['commit', '-am', 'Release $version']);
  _run('git', ['tag', '-a', 'v$version', '-m', 'Dev Rig $version']);
  stdout.writeln(
    'Committed and tagged v$version. Publish it with:\n'
    '  git push --atomic origin main v$version',
  );
}

String _bump(String text, String version) => text
    .replaceFirst(
      RegExp(r'^version: .+$', multiLine: true),
      'version: $version',
    )
    .replaceAllMapped(
      RegExp('^(  (?:${packages.join('|')}): )\\^.+\$', multiLine: true),
      (match) => '${match[1]}^$version',
    );

void _verify(String tag, {bool printNotes = true}) {
  final version = tag.startsWith('v') ? tag.substring(1) : '';
  if (!_version.hasMatch(version)) _fail('$tag is not a version tag.');
  for (final package in packages) {
    final pubspec = File('packages/$package/pubspec.yaml').readAsStringSync();
    if (_bump(pubspec, version) != pubspec) {
      _fail('packages/$package/pubspec.yaml does not match $version.');
    }
    final changelog = File('packages/$package/CHANGELOG.md').readAsStringSync();
    if (_section(changelog, version) == null) {
      _fail('packages/$package/CHANGELOG.md has no $version entry.');
    }
  }
  final notes = _section(File('CHANGELOG.md').readAsStringSync(), version);
  if (notes == null || notes.isEmpty) _fail('CHANGELOG.md has no $version.');
  if (!printNotes) return;
  stdout.writeln('$notes\n\n### Packages\n');
  for (final package in packages) {
    stdout.writeln(
      '- [$package $version](https://pub.dev/packages/$package/versions/$version)',
    );
  }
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

String _run(String command, List<String> args) {
  final result = Process.runSync(command, args);
  if (result.exitCode != 0) {
    _fail('$command ${args.join(' ')} failed:\n${result.stderr}');
  }
  return (result.stdout as String).trim();
}

Never _fail(String message) {
  stderr.writeln(message);
  exit(1);
}
