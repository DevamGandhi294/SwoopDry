import crypto from 'node:crypto';
import { config } from '../config.js';

// OtpSender: { name, generateCode(), send(phone, code, channel) }

/// Test mode: the code is always DEV_OTP_CODE and nothing is sent.
/// Anyone who knows the code can sign in as any number, so switch to a real
/// provider before real customers use the app.
class DevOtpSender {
  name = 'dev';
  generateCode() {
    return config.otp.devCode;
  }
  async send(phone, code, channel) {
    console.log(`[otp:dev] ${channel} code for ${phone.slice(0, 2)}******${phone.slice(-2)} is the dev code`);
  }
}

/// Meta WhatsApp Cloud API, with an approved "authentication" template that
/// has one body parameter (the code) and a copy-code button.
class WhatsAppOtpSender {
  name = 'whatsapp';
  generateCode() {
    return String(crypto.randomInt(0, 1_000_000)).padStart(6, '0');
  }
  async send(phone, code, channel) {
    const w = config.otp.whatsapp;
    if (channel === 'sms') {
      // No SMS provider chosen yet; fall back to WhatsApp.
      console.warn('[otp] SMS requested but no SMS provider configured, sending on WhatsApp');
    }
    const res = await fetch(`https://graph.facebook.com/v21.0/${w.phoneNumberId}/messages`, {
      method: 'POST',
      headers: { Authorization: `Bearer ${w.token}`, 'Content-Type': 'application/json' },
      body: JSON.stringify({
        messaging_product: 'whatsapp',
        to: `91${phone}`,
        type: 'template',
        template: {
          name: w.template,
          language: { code: w.language },
          components: [
            { type: 'body', parameters: [{ type: 'text', text: code }] },
            { type: 'button', sub_type: 'url', index: '0', parameters: [{ type: 'text', text: code }] },
          ],
        },
      }),
    });
    if (!res.ok) {
      const body = await res.text();
      throw new Error(`WhatsApp send failed (${res.status}): ${body.slice(0, 300)}`);
    }
  }
}

export function makeOtpSender() {
  switch (config.otp.provider) {
    case 'whatsapp':
      if (!config.otp.whatsapp.token || !config.otp.whatsapp.phoneNumberId) {
        throw new Error('OTP_PROVIDER=whatsapp needs WHATSAPP_TOKEN and WHATSAPP_PHONE_NUMBER_ID');
      }
      return new WhatsAppOtpSender();
    case 'dev':
      return new DevOtpSender();
    default:
      throw new Error(`Unknown OTP_PROVIDER ${config.otp.provider}`);
  }
}
