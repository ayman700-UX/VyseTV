// Liquid Glass is not for TVs (the user, 2026-12-19: "NO TV, none of them"): with the setting on,
// as it arrives from the account's other devices, a TV draws what it always did and offers no
// switch. A file of its own: being a TV is settled once for a whole run.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vyse_tv/core/liquid.dart';
import 'package:vyse_tv/core/look.dart';
import 'package:vyse_tv/core/platform/platform_detector.dart';
import 'package:vyse_tv/data/app_settings.dart';
import 'package:vyse_tv/widgets/liquid.dart';

import 'bed/phase8_pages.dart';
import 'harness.dart';

void main() {
  setUpAll(() async {
    await Bed.boot(as: TargetPlatform.android);
    await TvDetectionService.getInstance(forceTv: true);
  });

  testWidgets('a TV has none of it, whatever the setting says', (t) async {
    AppSettings.liquidGlass.set(true);
    addTearDown(() => AppSettings.liquidGlass.set(false));
    expect(Liquid.on, isFalse);
    expect(Look.box(color: Colors.white).runtimeType, BoxDecoration);
    await openSettings(t, 'Appearance');
    await Bed.settle(t, rounds: 3);
    expect(find.text('Look', skipOffstage: false), findsWidgets, reason: 'the list of parts');
    expect(find.text('Liquid Glass', skipOffstage: false), findsNothing, reason: 'nor its settings');
    await openSettings(t, 'Appearance', part: 'Look');
    await Bed.settle(t, rounds: 3);
    expect(find.text('Style'), findsWidgets, reason: 'the part is open');
    expect(find.text('Liquid Glass'), findsNothing);
    expect(find.byType(LiquidPane), findsNothing);
    expect(find.byType(LiquidSwitch), findsNothing);
  }, variant: OnScreens([Screens.tv]));
}
