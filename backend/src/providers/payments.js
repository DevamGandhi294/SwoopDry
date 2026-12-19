import crypto from 'node:crypto';
import { config } from '../config.js';

// PaymentProvider:
//   createOrder({ orderId, amount }) -> { gatewayOrderId, keyId }
//   verify({ gatewayOrderId, paymentId, signature }) -> boolean

/// Every payment succeeds. Matches the app's MockPaymentGateway (signature "mock").
class MockPayments {
  name = 'mock';
  async createOrder({ orderId }) {
    return { gatewayOrderId: `order_mock_${orderId}`, keyId: 'mock' };
  }
  async verify({ gatewayOrderId, signature }) {
    return gatewayOrderId.startsWith('order_mock_') && signature === 'mock';
  }
}

/// Razorpay Orders API + checkout signature check.
class RazorpayPayments {
  name = 'razorpay';
  get auth() {
    const { razorpayKeyId: id, razorpayKeySecret: secret } = config.payments;
    return 'Basic ' + Buffer.from(`${id}:${secret}`).toString('base64');
  }
  async createOrder({ orderId, amount }) {
    const res = await fetch('https://api.razorpay.com/v1/orders', {
      method: 'POST',
      headers: { Authorization: this.auth, 'Content-Type': 'application/json' },
      body: JSON.stringify({ amount: amount * 100, currency: 'INR', receipt: orderId }),
    });
    if (!res.ok) throw new Error(`Razorpay order failed (${res.status}): ${(await res.text()).slice(0, 300)}`);
    const j = await res.json();
    return { gatewayOrderId: j.id, keyId: config.payments.razorpayKeyId };
  }
  async verify({ gatewayOrderId, paymentId, signature }) {
    if (!paymentId || !signature) return false;
    const expected = crypto
      .createHmac('sha256', config.payments.razorpayKeySecret)
      .update(`${gatewayOrderId}|${paymentId}`)
      .digest('hex');
    const a = Buffer.from(expected);
    const b = Buffer.from(String(signature));
    return a.length === b.length && crypto.timingSafeEqual(a, b);
  }
}

export function makePayments() {
  switch (config.payments.provider) {
    case 'razorpay':
      if (!config.payments.razorpayKeyId || !config.payments.razorpayKeySecret) {
        throw new Error('PAYMENT_PROVIDER=razorpay needs RAZORPAY_KEY_ID and RAZORPAY_KEY_SECRET');
      }
      return new RazorpayPayments();
    case 'mock':
      return new MockPayments();
    default:
      throw new Error(`Unknown PAYMENT_PROVIDER ${config.payments.provider}`);
  }
}
