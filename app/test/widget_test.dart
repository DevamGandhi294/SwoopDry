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
    expect(find.text('Services'), findsOneWidget);
    expect(find.text('Order SD-24817'), findsOneWidget);
  });
}
