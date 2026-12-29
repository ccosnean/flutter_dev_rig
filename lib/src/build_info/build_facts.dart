import 'dart:ui' show ImageFilter;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:package_info_plus/package_info_plus.dart';

import '../core/product.dart';
import 'platform_facts_io.dart'
    if (dart.library.js_interop) 'platform_facts_web.dart';

/// Labels and values. Facts that a platform doesn't report have no value.
typedef Facts = Map<String, String>;

/// 'Debug', 'Profile' or 'Release'.
const buildMode = kReleaseMode
    ? 'Release'
    : kProfileMode
    ? 'Profile'
    : 'Debug';

Facts appFacts(PackageInfo app) => {
  'Name': app.appName,
  'Version': app.version,
  'Build number': app.buildNumber,
  'Identifier': app.packageName,
  'Flavor': appFlavor ?? '',
  'Installed by': installerLabel(app.installerStore),
  'Installed': _time(app.installTime),
  'Updated': _time(app.updateTime),
  'Signing certificate': app.buildSignature,
};

/// Names the installers that apps usually have, next to the reported value.
String installerLabel(String? id) => switch (id) {
  null || '' => '',
  'com.android.vending' => 'Google Play ($id)',
  'com.android.shell' => 'adb ($id)',
  'com.google.android.packageinstaller' => 'APK file ($id)',
  'com.apple' => 'App Store ($id)',
  // Apps run from Xcode have the same kind of receipt as TestFlight ones.
  'com.apple.testflight' => 'TestFlight or Xcode ($id)',
  'com.apple.simulator' => 'Simulator ($id)',
  _ => id,
};

Facts buildFacts() {
  var assertions = false;
  assert(assertions = true);
  return {
    'Mode': buildMode,
    'Compiler': kIsWasm
        ? 'dart2wasm'
        : kIsWeb
        ? (kDebugMode ? 'dartdevc' : 'dart2js')
        : (kDebugMode ? 'JIT, with hot reload' : 'AOT'),
    'Assertions': assertions ? 'On' : 'Off',
    'Renderer': kIsWeb
        ? (const bool.fromEnvironment('FLUTTER_WEB_USE_SKWASM')
              ? 'Skwasm'
              : 'CanvasKit')
        : (ImageFilter.isShaderFilterSupported ? 'Impeller' : 'Skia'),
    'Flutter': [
      ?FlutterVersion.version,
      if (FlutterVersion.channel case final channel?) '($channel)',
    ].join(' '),
    'Framework': FlutterVersion.frameworkRevision ?? '',
    'Engine': FlutterVersion.engineRevision ?? '',
    'Flutter source': FlutterVersion.gitUrl ?? '',
    'Dart': dartRuntime ?? FlutterVersion.dartVersion ?? '',
    devRigName: devRigVersion,
  };
}

Facts deviceFacts(BuildContext context) {
  final dispatcher = View.of(context).platformDispatcher;
  final now = DateTime.now();
  return {
    ...platformFacts(),
    'Languages': dispatcher.locales
        .map((locale) => locale.toLanguageTag())
        .join(', '),
    'Time zone': '${now.timeZoneName} (${utcOffset(now.timeZoneOffset)})',
    'Clock': dispatcher.alwaysUse24HourFormat ? '24-hour' : '12-hour',
  };
}

String utcOffset(Duration offset) {
  final minutes = offset.inMinutes.abs();
  String pad(int value) => '$value'.padLeft(2, '0');
  return 'UTC${offset.isNegative ? '-' : '+'}'
      '${pad(minutes ~/ 60)}:${pad(minutes % 60)}';
}

Facts screenFacts(BuildContext context) {
  final view = View.of(context);
  final media = MediaQuery.of(context);
  final insets = media.viewPadding;
  String number(double value) =>
      value.toStringAsFixed(2).replaceFirst(RegExp(r'\.?0+$'), '');
  String size(Size value) => '${number(value.width)} × ${number(value.height)}';
  return {
    'Window': size(media.size),
    'Window pixels': size(view.physicalSize),
    'Screen pixels': size(view.display.size),
    'Pixel ratio': number(media.devicePixelRatio),
    'Refresh rate': view.display.refreshRate > 0
        ? '${view.display.refreshRate.round()} Hz'
        : '',
    'Safe area': [
      if (insets.top > 0) 'top ${number(insets.top)}',
      if (insets.bottom > 0) 'bottom ${number(insets.bottom)}',
      if (insets.left > 0) 'left ${number(insets.left)}',
      if (insets.right > 0) 'right ${number(insets.right)}',
    ].join(', '),
    'Theme': media.platformBrightness == Brightness.dark ? 'Dark' : 'Light',
    'Text size': '${number(media.textScaler.scale(100))}%',
    'Accessibility': [
      if (media.accessibleNavigation) 'screen reader',
      if (media.boldText) 'bold text',
      if (media.highContrast) 'high contrast',
      if (media.disableAnimations) 'reduced motion',
      if (media.invertColors) 'inverted colors',
      if (media.onOffSwitchLabels) 'switch labels',
    ].join(', '),
  };
}

/// Third-party code and assets in the app, from the files Flutter bundles.
Future<Facts> bundleFacts() async {
  String list(Iterable<String> names) {
    final sorted = names.toSet().toList()..sort();
    return sorted.isEmpty ? '' : '${sorted.length}: ${sorted.join(', ')}';
  }

  Future<String> load(Future<String> Function() read) async {
    try {
      return await read();
    } on Object {
      return ''; // Not every build has these files.
    }
  }

  final (libraries, assets) = await (
    load(
      () async => list([
        await for (final entry in LicenseRegistry.licenses) ...entry.packages,
      ]),
    ),
    load(
      () async => list(
        (await AssetManifest.loadFromAssetBundle(rootBundle)).listAssets(),
      ),
    ),
  ).wait;
  return {'Libraries': libraries, 'Assets': assets};
}

String _time(DateTime? time) =>
    time?.toLocal().toString().split('.').first ?? '';
