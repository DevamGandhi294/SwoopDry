import '../config/app_config.dart';
import 'api.dart';

/// Opens the payment sheet. Phase 1: Razorpay (UPI, card) + Swoopdry wallet.
///
/// To go live: add the `razorpay_flutter` package, implement this interface
/// with it, and use the public key id the backend returns. The secret key
/// stays on the backend only.
abstract class PaymentGateway {
  Future<PaymentResult> pay(PaymentIntent intent,
      {required String method, required String phone, String? name});
}

class MockPaymentGateway implements PaymentGateway {
  @override
  Future<PaymentResult> pay(PaymentIntent intent,
      {required String method, required String phone, String? name}) async {
    await Future<void>.delayed(AppConfig.mockLatency * 2);
    return PaymentResult(
      success: true,
      method: method,
      paymentId: 'pay_mock_${DateTime.now().millisecondsSinceEpoch}',
      signature: 'mock',
    );
  }
}
