import 'dart:ffi';
import 'dart:io';

/// What the operating system says about itself and this process.
Map<String, String> platformFacts() => {
  'System': switch (Platform.operatingSystem) {
    'ios' => 'iOS',
    'macos' => 'macOS',
    'android' => 'Android',
    'windows' => 'Windows',
    'linux' => 'Linux',
    final other => other,
  },
  'System version': Platform.operatingSystemVersion,
  'Architecture': Abi.current().toString().split('_').last,
  'Processors': '${Platform.numberOfProcessors}',
  'Memory':
      '${_mebibytes(ProcessInfo.currentRss)} used, '
      '${_mebibytes(ProcessInfo.maxRss)} at most',
};

/// The Dart runtime with its build date and platform.
String? get dartRuntime => Platform.version;

String _mebibytes(int bytes) => '${(bytes / (1024 * 1024)).round()} MiB';
