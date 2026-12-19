// Renders every screen to PNG with the real fonts, using the mock backend.
// Run:  flutter test tool/screenshots/screens_test.dart --update-goldens
// Output: tool/screenshots/out/*.png
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swoopdry/data/mock/mock_api.dart';
import 'package:swoopdry/data/mock/mock_seed.dart';
import 'package:swoopdry/data/payment.dart';
import 'package:swoopdry/models/order.dart';
import 'package:swoopdry/models/photo.dart';
import 'package:swoopdry/models/vendor.dart';
import 'package:swoopdry/screens/auth/otp_screen.dart';
import 'package:swoopdry/screens/auth/phone_screen.dart';
import 'package:swoopdry/screens/auth/role_screen.dart';
import 'package:swoopdry/screens/auth/splash_screen.dart';
import 'package:swoopdry/screens/booking/count_screen.dart';
import 'package:swoopdry/screens/booking/pay_screen.dart';
import 'package:swoopdry/screens/booking/photos_screen.dart';
import 'package:swoopdry/screens/booking/pickup_screen.dart';
import 'package:swoopdry/screens/customer/account_tab.dart';
import 'package:swoopdry/screens/customer/address_screen.dart';
import 'package:swoopdry/screens/customer/customer_shell.dart';
import 'package:swoopdry/screens/customer/details_screen.dart';
import 'package:swoopdry/screens/customer/order_detail_screen.dart';
import 'package:swoopdry/screens/customer/orders_tab.dart';
import 'package:swoopdry/screens/customer/report_screen.dart';
import 'package:swoopdry/screens/customer/track_screen.dart';
import 'package:swoopdry/screens/vendor/earnings_tab.dart';
import 'package:swoopdry/screens/vendor/pending_screen.dart';
import 'package:swoopdry/screens/vendor/process_screen.dart';
import 'package:swoopdry/screens/vendor/profile_tab.dart';
import 'package:swoopdry/screens/vendor/receive_screen.dart';
import 'package:swoopdry/screens/customer/saved_addresses_screen.dart';
import 'package:swoopdry/screens/vendor/rates_screen.dart';
import 'package:swoopdry/screens/vendor/settings_screen.dart';
import 'package:swoopdry/screens/vendor/vendor_home_tab.dart';
import 'package:swoopdry/screens/vendor/vendor_order_detail_screen.dart';
import 'package:swoopdry/screens/vendor/vendor_orders_tab.dart';
import 'package:swoopdry/screens/vendor/signup_screen.dart';
import 'package:swoopdry/screens/vendor/vendor_shell.dart';
import 'package:swoopdry/state/booking_draft.dart';
import 'package:swoopdry/state/session.dart';
import 'package:swoopdry/widgets/pin_map.dart';
import 'package:swoopdry/theme/theme.dart';

Future<void> _loadFont(String family, List<String> files) async {
  final l = FontLoader(family);
  for (final f in files) {
    l.addFont(Future.value(ByteData.sublistView(File(f).readAsBytesSync())));
  }
  await l.load();
}

Future<Session> _session(WidgetTester t, String? phone) async {
  // ignore: invalid_use_of_visible_for_testing_member
  SharedPreferences.setMockInitialValues({if (phone != null) 'sd_token': 'mock-$phone'});
  final s = Session(api: MockSwoopdryApi(), payments: MockPaymentGateway());
  await t.runAsync(s.restore);
  return s;
}

Future<void> _shot(WidgetTester t, String name, Session s, Widget page) async {
  await t.pumpWidget(ChangeNotifierProvider.value(
    value: s,
    child: MaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: page),
  ));
  for (var i = 0; i < 15; i++) {
    await t.pump(const Duration(milliseconds: 200));
  }
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/$name.png'));
  await t.pumpWidget(const SizedBox());
}

void main() {
  final flutterRoot = Platform.environment['FLUTTER_ROOT'] ?? '/opt/flutter';
  setUpAll(() async {
    Session.splashMin = Duration.zero;
    PinMap.showTiles = false;
    VendorSignupScreen.autoLocate = false;
    await _loadFont('Manrope', [for (final w in [400, 500, 600, 700, 800]) 'assets/fonts/Manrope-$w.ttf']);
    await _loadFont('MaterialIcons', ['$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
  });

  void sized(WidgetTester t) {
    t.view.physicalSize = const Size(400 * 2, 860 * 2);
    t.view.devicePixelRatio = 2;
  }

  testWidgets('sign in', (t) async {
    sized(t);
    final s = await _session(t, null);
    await _shot(t, '01-splash', s, const SplashScreen());
    await _shot(t, '02-phone', s, const PhoneScreen());
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s,
        child: MaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: const PhoneScreen())));
    await t.pump(const Duration(milliseconds: 300));
    await t.ensureVisible(find.text('Run a laundry? Vendor sign-in'));
    await t.tap(find.text('Run a laundry? Vendor sign-in'));
    await t.pump(const Duration(milliseconds: 300));
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/02c-partner-login.png'));
    s.continueAsGuest();
    await _shot(t, '07a-home-guest', s, const CustomerShell());
    await _shot(t, '02b-login-to-book', s, const PhoneScreen(checkout: true));
    await _shot(t, '03-otp', s, const OtpScreen(phone: '9820012345', whatsappUpdates: true));
    await _shot(t, '04-role', s, const RoleScreen());
  });

  testWidgets('customer', (t) async {
    sized(t);
    final s = await _session(t, '9820012345');
    final api = s.api as MockSwoopdryApi;
    await _shot(t, '05-details', s, const DetailsScreen(editing: true));
    await _shot(t, '06-address', s, const AddressScreen());

    // 06b: search Thane and pick it.
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: const AddressScreen())));
    await t.enterText(find.byType(TextField).first, 'thane');
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    await t.tap(find.textContaining('Thane West'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/06b-not-serviceable.png'));

    // 06c: a served place shows the 4-field address form.
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: s, child: MaterialApp(theme: buildTheme(), debugShowCheckedModeBanner: false, home: const AddressScreen())));
    await t.enterText(find.byType(TextField).first, 'powai');
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    await t.tap(find.textContaining('Powai').last);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 200));
    }
    await expectLater(find.byType(MaterialApp), matchesGoldenFile('out/06c-address-form.png'));

    await _shot(t, '07-home', s, const CustomerShell());

    final status = await t.runAsync(() => api.getServiceStatus('a_home'));
    final draft = BookingDraft(
      speed: OrderSpeed.express,
      address: s.selectedAddress!,
      catalog: mockCatalog,
      status: status!,
      ordersPlaced: 0,
      counts: {'shirt': 6, 'tshirt': 4, 'pant': 3, 'under': 8, 'sheet': 1},
    );
    Widget wrap(Widget w) => ChangeNotifierProvider.value(value: draft, child: w);
    await _shot(t, '08-count', s, wrap(const CountScreen()));
    draft.setPhotos(clothes: const PhotoRef(url: 'mock://1'), packed: const PhotoRef(url: 'mock://2'));
    await _shot(t, '09-photos', s, wrap(const PhotosScreen()));
    await _shot(t, '10-pickup-express', s, wrap(const PickupScreen()));
    draft.setSpeed(OrderSpeed.standard);
    await _shot(t, '10b-pickup-standard', s, wrap(const PickupScreen()));
    draft.setSpeed(OrderSpeed.express);
    await _shot(t, '11-pay', s, wrap(const PayScreen()));

    await _shot(t, '12-track-pickup', s, const TrackScreen(orderId: 'SD-24822', justBooked: true));
    await t.runAsync(() => api.advanceOrder('SD-24817'));
    await t.runAsync(() => api.advanceOrder('SD-24817'));
    await t.runAsync(() => api.advanceOrder('SD-24817'));
    await _shot(t, '13-at-laundry', s, const TrackScreen(orderId: 'SD-24817'));
    final o = api.orders['SD-24533']!..rating = null;
    await _shot(t, '14-delivered', s, TrackScreen(orderId: o.id));
    await _shot(t, '15-report', s, ReportScreen(order: o));
    await _shot(t, '16-orders', s, const Scaffold(body: SafeArea(child: OrdersTab())));
    await _shot(t, '17-order-detail', s, const OrderDetailScreen(orderId: 'SD-24533'));
    await _shot(t, '18-account', s, const Scaffold(body: SafeArea(child: AccountTab())));
    await _shot(t, '18b-saved-addresses', s, const SavedAddressesScreen());
    await _shot(t, '18c-edit-address', s, AddressScreen(existing: s.addresses.first));
  });

  testWidgets('laundry', (t) async {
    sized(t);
    final fresh = await _session(t, null);
    await _shot(t, 'V1-signup', fresh, const VendorSignupScreen());

    final s = await _session(t, '9930055210');
    final api = s.api as MockSwoopdryApi;
    await _shot(t, 'V5-home', s, const VendorShell());
    await _shot(t, 'V5b-orders', s, const Scaffold(body: SafeArea(child: VendorOrdersTab())));
    await _shot(t, 'V5c-history', s, const Scaffold(body: SafeArea(child: VendorOrdersTab(initialTab: 3))));
    final past = (s.api as MockSwoopdryApi).orders['SD-24780']!;
    await _shot(t, 'V5d-history-detail', s, VendorOrderDetailScreen(order: past));
    await _shot(t, 'V5e-vendor-report', s, ReportScreen(order: past, vendor: true));
    await t.runAsync(() => api.verifyOtp('9930055210', api.demoOtp));
    final order = await t.runAsync(() => api.getOrder('SD-24817'));
    await _shot(t, 'V6-receive', s, ReceiveScreen(order: order!));
    await _shot(t, 'V7-process', s, const ProcessScreen(orderId: 'SD-24801'));
    await _shot(t, 'V8-earnings', s, const Scaffold(body: SafeArea(child: EarningsTab())));
    await _shot(t, 'V4-settings', s, const SettingsScreen());
    await _shot(t, 'V4b-rates', s, const RatesScreen());
    s.vendor!.settings.punchedIn = false;
    await _shot(t, 'V5f-home-offline', s, const Scaffold(body: SafeArea(child: VendorHomeTab())));
    await _shot(t, 'V9b-shop-details', s, VendorSignupScreen(existing: s.vendor));
    await _shot(t, 'V9-profile', s, const Scaffold(body: SafeArea(child: ProfileTab())));
    s.vendor!.status = VendorStatus.pending;
    s.vendor!.submittedAt = DateTime(2026, 12, 17, 18, 20);
    await _shot(t, 'V3-pending', s, const VendorPendingScreen());
  });
}
