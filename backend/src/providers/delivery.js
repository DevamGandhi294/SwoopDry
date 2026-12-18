import crypto from 'node:crypto';
import { config } from '../config.js';

// DeliveryProvider:
//   book({ orderId, leg: 'pickup'|'return', from, to, speed }) ->
//     { provider, bookingId, rider: {name, vehicle, rating, provider, etaMinutes, maskedPhone} | null }
//   cancel(bookingId)
//
// from/to: { name, address, lat, lng, phone }
// Rider status changes (picked up, delivered) arrive later: from the
// provider's webhook once a real provider is wired in, or from the admin
// "advance" endpoint while on the mock.

const NAMES = ['Suresh M.', 'Akash P.', 'Vinod K.', 'Rahul S.'];

class MockDelivery {
  name = 'mock';
  async book({ orderId, leg, speed }) {
    const pick = (arr) => arr[crypto.randomInt(arr.length)];
    const provider = pick(['Porter', 'Borzo']);
    return {
      provider: 'mock',
      bookingId: `mock_${leg}_${orderId}`,
      rider: {
        name: pick(NAMES),
        vehicle: `Bike MH 02 AB ${1000 + crypto.randomInt(9000)}`,
        rating: 4.5 + crypto.randomInt(5) / 10,
        provider,
        etaMinutes: leg === 'return' ? 25 : speed === 'express' ? 12 : 45,
        maskedPhone: '+91 80 4000 0000',
      },
    };
  }
  async cancel() {}
}

/// Placeholders until Porter / Borzo business API keys arrive. Fill in their
/// book/cancel calls and add a webhook route that maps their statuses to
/// pickedUp / receivedAtLaundry / outForDelivery / delivered.
class NotConfiguredDelivery {
  constructor(name) {
    this.name = name;
  }
  async book() {
    throw new Error(`${this.name} delivery is not wired in yet`);
  }
  async cancel() {}
}

export function makeDelivery() {
  switch (config.delivery.provider) {
    case 'mock':
      return new MockDelivery();
    case 'porter':
    case 'borzo':
      return new NotConfiguredDelivery(config.delivery.provider);
    default:
      throw new Error(`Unknown DELIVERY_PROVIDER ${config.delivery.provider}`);
  }
}
