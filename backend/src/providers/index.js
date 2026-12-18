import { makeDelivery } from './delivery.js';
import { makeOtpSender } from './otp.js';
import { makePayments } from './payments.js';

/// Built once at start-up from .env. Tests can replace members.
export const providers = {
  otp: makeOtpSender(),
  payments: makePayments(),
  delivery: makeDelivery(),
};
