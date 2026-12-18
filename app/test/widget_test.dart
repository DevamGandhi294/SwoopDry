import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:swoopdry/app.dart';
import 'package:swoopdry/data/mock/mock_api.dart';
import 'package:swoopdry/data/payment.dart';
import 'package:swoopdry/state/session.dart';

void main() {
  testWidgets('signed-out user lands on the WhatsApp number screen', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => Session(api: MockSwoopdryApi(), payments: MockPaymentGateway())..restore(),
      child: const SwoopdryApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('Enter your WhatsApp number'), findsOneWidget);

    // Button stays disabled until a valid 10-digit number.
    await tester.enterText(find.byType(TextField), '5123456789');
    await tester.pump();
    expect(find.textContaining('start with 6, 7, 8 or 9'), findsOneWidget);
  });

  testWidgets('saved customer login opens the home screen', (tester) async {
    SharedPreferences.setMockInitialValues({'sd_token': 'mock-9820012345'});
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => Session(api: MockSwoopdryApi(), payments: MockPaymentGateway())..restore(),
      child: const SwoopdryApp(),
    ));
    await tester.pumpAndSettle();
    expect(find.text('B-1204, Eden Tower'), findsOneWidget);
    expect(find.text('ONGOING ORDER'), findsOneWidget);
    expect(find.text('Track order'), findsOneWidget);
    expect(find.text('Book Express'), findsOneWidget);
    expect(find.text('Book Standard'), findsOneWidget);
  });

  testWidgets('Skip opens Home as a guest with prices and booking buttons', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => Session(api: MockSwoopdryApi(), payments: MockPaymentGateway())..restore(),
      child: const SwoopdryApp(),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Skip'));
    await tester.pumpAndSettle();
    expect(find.text('Log in'), findsOneWidget);
    expect(find.text('Book Standard'), findsOneWidget);
    expect(find.text('Rates'), findsOneWidget);
    expect(find.text('ONGOING ORDER'), findsNothing);
  });

  testWidgets('Vendor sign-in link switches the login screen to vendors', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => Session(api: MockSwoopdryApi(), payments: MockPaymentGateway())..restore(),
      child: const SwoopdryApp(),
    ));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Run a laundry? Vendor sign-in'));
    await tester.tap(find.text('Run a laundry? Vendor sign-in'));
    await tester.pumpAndSettle();
    expect(find.text('Vendor sign-in'), findsOneWidget);
    expect(find.text('Skip'), findsNothing);
  });

  testWidgets('vendor opens on Home with Punch button, load and new orders', (tester) async {
    SharedPreferences.setMockInitialValues({'sd_token': 'mock-9930055210'});
    await tester.pumpWidget(ChangeNotifierProvider(
      create: (_) => Session(api: MockSwoopdryApi(), payments: MockPaymentGateway())..restore(),
      child: const SwoopdryApp(),
    ));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 200));
    }
    expect(find.text('Clean Wave Laundry'), findsOneWidget);
    expect(find.byWidgetPredicate((w) => w is Text && (w.data == 'Punch in' || w.data == 'Punch out')),
        findsOneWidget);
    expect(find.text("Today's load"), findsOneWidget);
    expect(find.text('Income'), findsOneWidget); // bottom bar
    await tester.pumpWidget(const SizedBox());
  });
}
