import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'config/app_config.dart';
import 'data/api.dart';
import 'data/mock/mock_api.dart';
import 'data/payment.dart';
import 'data/remote/remote_api.dart';
import 'state/session.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  final SwoopdryApi api =
      AppConfig.useMockApi ? MockSwoopdryApi() : RemoteSwoopdryApi();
  // TODO(backend): replace with a Razorpay implementation when going live.
  final PaymentGateway payments = MockPaymentGateway();

  runApp(
    ChangeNotifierProvider(
      create: (_) => Session(api: api, payments: payments)..restore(),
      child: const SwoopdryApp(),
    ),
  );
}
