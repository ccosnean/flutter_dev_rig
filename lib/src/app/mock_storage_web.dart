import 'dart:js_interop';

import '../core/core.dart';

@JS('localStorage')
external _LocalStorage get _localStorage;

extension type _LocalStorage(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
  external void removeItem(String key);
}

/// Keeps mocks in the browser, for this origin.
MockStorage? deviceMockStorage() => const _BrowserMockStorage();

final class _BrowserMockStorage implements MockStorage {
  const _BrowserMockStorage();

  static const _key = 'dev_rig.mocks';

  @override
  String? read() => _localStorage.getItem(_key);

  @override
  void write(String? text) => text == null
      ? _localStorage.removeItem(_key)
      : _localStorage.setItem(_key, text);
}
