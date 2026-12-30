import 'dart:io';

import '../core/core.dart';

/// Where this app can save mocks. Null in widget tests, which would otherwise
/// share them, and if there is no known folder.
MockStorage? deviceMockStorage() {
  if (Platform.environment.containsKey('FLUTTER_TEST')) return null;
  final folder = _folder();
  return folder == null ? null : FileMockStorage(folder);
}

/// A folder that belongs to this app and isn't backed up.
///
/// Asking the platform for it would need a plugin and an asynchronous call. On
/// phones it's next to the temporary directory instead.
String? _folder() {
  final environment = Platform.environment;
  String? inside(String? parent, [String path = '']) => parent == null
      ? null
      : '$parent$path${Platform.pathSeparator}$_executable';
  return switch (Platform.operatingSystem) {
    'ios' => '${Directory.systemTemp.parent.path}/Library/Caches',
    'android' => '${Directory.systemTemp.parent.path}/no_backup',
    'macos' => inside(environment['HOME'], '/Library/Caches'),
    'windows' => inside(environment['LOCALAPPDATA']),
    'linux' =>
      inside(environment['XDG_CACHE_HOME']) ??
          inside(environment['HOME'], '/.cache'),
    _ => null,
  };
}

String get _executable => Platform.resolvedExecutable
    .split(Platform.pathSeparator)
    .last
    .replaceFirst(RegExp(r'\.exe$'), '');

/// Keeps the text in a file in [folder].
final class FileMockStorage implements MockStorage {
  FileMockStorage(this.folder);

  final String folder;

  File get _file => File('$folder${Platform.pathSeparator}dev_rig_mocks.json');

  @override
  String? read() => _file.existsSync() ? _file.readAsStringSync() : null;

  @override
  void write(String? text) {
    final file = _file;
    if (text == null) {
      if (file.existsSync()) file.deleteSync();
      return;
    }
    Directory(folder).createSync(recursive: true);
    // Renaming keeps the old file intact if the app stops halfway.
    File('${file.path}.new')
      ..writeAsStringSync(text, flush: true)
      ..renameSync(file.path);
  }
}
