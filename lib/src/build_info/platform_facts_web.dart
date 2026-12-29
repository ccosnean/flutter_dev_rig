import 'dart:js_interop';

@JS('navigator.userAgent')
external String get _userAgent;

@JS('navigator.hardwareConcurrency')
external int? get _processors;

/// What the browser says about itself and this page.
Map<String, String> platformFacts() => {
  'System': 'Web',
  'Browser': _userAgent,
  'Processors': '${_processors ?? ''}',
  'Served from': Uri.base.origin,
};

/// Browsers have no Dart runtime of their own.
String? get dartRuntime => null;
