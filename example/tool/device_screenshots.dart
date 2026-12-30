import 'dart:async';
import 'dart:io';

import 'package:dev_rig_showcase/main.dart' as example;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Walks through the example app on a device and prints a line whenever the
/// screen is worth a picture. `tools/take_screenshots.sh` takes them, and says so
/// with a file, which a simulator can see.
void main() {
  // The app is visible behind Dev Rig.
  WidgetsApp.debugAllowBannerOverride = false;
  example.main();
  unawaited(_walk(LiveWidgetController(WidgetsBinding.instance)));
}

Future<void> _walk(LiveWidgetController app) async {
  Future<void> settle([int milliseconds = 700]) =>
      Future<void>.delayed(Duration(milliseconds: milliseconds));

  Future<void> tap(Finder finder) async {
    // A new simulator can be slow at first.
    for (var i = 0; i < 50 && finder.hitTestable().evaluate().isEmpty; i++) {
      await settle(200);
      final list = find.byType(CustomScrollView).hitTestable();
      // By then it's further down the page.
      if (i >= 10 && list.evaluate().isNotEmpty) {
        await app.drag(list.last, const Offset(0, -100));
      }
    }
    await app.tap(finder.hitTestable().last);
    await settle();
  }

  Future<void> picture(String name) async {
    // Scrollbars and ripples fade out first.
    await settle(1500);
    // The script reads this from the log.
    // ignore: avoid_print
    print('PICTURE $name');
    final taken = File('${const String.fromEnvironment('PICTURES')}/$name.png');
    for (var i = 0; !taken.existsSync(); i++) {
      if (i == 300) throw StateError('Nobody took $name.');
      await settle(100);
    }
  }

  Finder row(String text) => find.textContaining(text, findRichText: true);

  Future<void> open(String path) async {
    final list = find.byType(CustomScrollView).hitTestable().last;
    for (
      var i = 0;
      i < 20 && find.text(path).hitTestable().evaluate().isEmpty;
      i++
    ) {
      await app.drag(list, const Offset(0, -150));
      await settle(100);
    }
    await app.drag(list, const Offset(0, -150));
    await settle();
    await tap(find.text(path));
  }

  try {
    await WidgetsBinding.instance.endOfFrame;
    await settle(2000);
    await tap(find.text('Play demo'));
    await settle(22000);
    for (var i = 0; i < 5; i++) {
      await app.tapAt(const Offset(200, 700));
      await settle(80);
    }
    await settle();
    await tap(find.text('Network'));
    await picture('network');
    await tap(find.byTooltip('Filters'));
    await picture('filters');
    Navigator.of(app.element(find.text('Reset'))).pop();
    await settle();

    await open('/v1/products/sku_1042');
    await tap(row('"viewed_timestamp"'));
    await picture('dates');
    await tap(find.byTooltip('Clear selection'));
    // The current tab scrolls to the top.
    await tap(find.text('Response'));
    await tap(find.byTooltip('Mock the response'));
    await tap(find.text('Headers'));
    await tap(row('content-type: '));
    await picture('mock');
    await tap(find.byTooltip('Clear selection'));
    await tap(find.byTooltip('Back'));
    await tap(find.text('Request'));
    await tap(find.text('Headers'));
    await tap(row('authorization: '));
    await picture('headers');
    await tap(find.text('Decode JWT'));
    await picture('jwt');
    await tap(find.byTooltip('Close'));
    await tap(find.byTooltip('Clear selection'));
    await tap(row('cookie: '));
    await tap(find.text('Decode'));
    await picture('cookies');
    await tap(find.byTooltip('Close'));
    await tap(find.byTooltip('Back'));
    await tap(find.byTooltip('Back'));

    await tap(find.text('Build info'));
    await picture('build-info');
    final device = find.text('Device');
    for (var i = 0; i < 20 && device.evaluate().isEmpty; i++) {
      await app.drag(
        find.byType(CustomScrollView).hitTestable().last,
        const Offset(0, -150),
      );
      await settle(100);
    }
    await Scrollable.ensureVisible(device.evaluate().last, alignment: .01);
    await picture('build-info-device');
    // ignore: avoid_print
    print('PICTURES DONE');
  } on Object catch (error, stack) {
    // ignore: avoid_print
    print('PICTURES FAILED $error\n$stack');
  }
}
