// Renders the admin pages to PNG with real fonts, using the demo data.
// Run:  flutter test tool/screenshots/screens_test.dart --update-goldens
// Output: tool/screenshots/out/*.png
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swoopdry_admin/data/mock_admin_api.dart';
import 'package:swoopdry_admin/data/session.dart';
import 'package:swoopdry_admin/screens/login_screen.dart';
import 'package:swoopdry_admin/screens/shell.dart';
import 'package:swoopdry_admin/theme/theme.dart';

Future<void> _loadFont(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}

Future<void> _shot(WidgetTester t, String name, Widget page, {Size size = const Size(1440, 1000)}) async {
  final dpr = double.tryParse(Platform.environment['SHOT_DPR'] ?? '') ?? 1.0;
  t.view.physicalSize = size * dpr;
  t.view.devicePixelRatio = dpr;
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({'sd_admin_token': 'demo', 'sd_admin_user': 'devv'});
  final session = AdminSession(MockAdminApi());
  await t.runAsync(session.restore);
  await t.pumpWidget(SessionScope(
    session: session,
    child: MaterialApp(theme: buildAdminTheme(), debugShowCheckedModeBanner: false, home: page),
  ));
  await t.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  for (var i = 0; i < 15; i++) {
    await t.pump(const Duration(milliseconds: 200));
  }
  await t.runAsync(() async {
    for (final e in find.byType(Image).evaluate()) {
      await precacheImage((e.widget as Image).image, e);
    }
  });
  await t.pump();
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
  await t.pumpWidget(const SizedBox());
}

void main() {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  setUpAll(() async {
    await _loadFont('Manrope', [for (final w in [400, 500, 600, 700, 800]) 'assets/fonts/Manrope-$w.ttf']);
    await _loadFont('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  });

  testWidgets('01 login', (t) => _shot(t, '01-login', const LoginScreen()));
  testWidgets('02 dashboard', (t) => _shot(t, '02-dashboard', const AdminShell()));
  testWidgets('03 orders', (t) => _shot(t, '03-orders', const AdminShell(initial: AdminPage.orders, initialFocus: 'SD-1041'), size: const Size(1600, 1500)));
  testWidgets('04 order needs laundry',
      (t) => _shot(t, '04-order-no-laundry', const AdminShell(initial: AdminPage.orders, initialFocus: 'SD-1043'), size: const Size(1600, 1200)));
  testWidgets('05 laundries', (t) => _shot(t, '05-laundries', const AdminShell(initial: AdminPage.laundries), size: const Size(1440, 1100)));
  testWidgets('06 prices', (t) => _shot(t, '06-prices', const AdminShell(initial: AdminPage.prices), size: const Size(1440, 1400)));
  testWidgets('07 settings', (t) => _shot(t, '07-settings', const AdminShell(initial: AdminPage.settings), size: const Size(1440, 1150)));
  testWidgets('08 tickets', (t) => _shot(t, '08-tickets', const AdminShell(initial: AdminPage.tickets)));
  testWidgets('09 phone', (t) => _shot(t, '09-dashboard-phone', const AdminShell(), size: const Size(400, 860)));
}
