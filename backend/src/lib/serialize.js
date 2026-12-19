import { normalizeSettings } from './vendorHours.js';

// Turn DB rows into the JSON shapes the Flutter app parses
// (app/lib/models/*.dart and app/lib/data/remote/json_parsers.dart).

export function userJson(u, ordersPlaced = 0) {
  return {
    id: u.id,
    phone: u.phone,
    role: u.role,
    name: u.name,
    email: u.email,
    referralCode: u.referral_code,
    myReferralCode: u.my_referral_code,
    ordersPlaced,
    walletBalance: u.wallet_balance,
    whatsappUpdates: u.whatsapp_updates,
    pushUpdates: u.push_updates,
  };
}

export function payoutText(p) {
  if ((p.accountNumber ?? '').length >= 4) return `A/c ••${p.accountNumber.slice(-4)}`;
  if (p.upiId) return p.upiId;
  return 'Not added';
}

/// "Shop 4, Powai Plaza, Hiranandani Gardens, Powai 400076" -> "Powai"
export function areaOf(address) {
  const parts = String(address ?? '')
    .split(',')
    .map((s) => s.replace(/\b\d{6}\b/, '').trim())
    .filter(Boolean);
  return parts.at(-1) ?? null;
}

export function vendorJson(v) {
  const p = v.profile;
  return {
    id: v.id,
    shopName: p.shopName,
    ownerName: p.ownerName,
    address: p.address,
    lat: v.lat,
    lng: v.lng,
    services: p.services ?? [],
    status: v.status,
    settings: normalizeSettings(v.settings),
    accountHolder: p.accountHolder ?? null,
    // Only the last 4 digits ever leave the server.
    accountNumber: p.accountNumber ? `XXXXXX${String(p.accountNumber).slice(-4)}` : null,
    ifsc: p.ifsc ?? null,
    upiId: p.upiId ?? null,
    submittedAt: v.submitted_at,
    rejectReason: v.reject_reason,
    rating: p.rating ?? 0,
    ratingCount: p.ratingCount ?? 0,
    onTimePct: p.onTimePct ?? 0,
    countIssuePct: p.countIssuePct ?? 0,
    reworkPct: p.reworkPct ?? 0,
    rateCard: p.rateCard ?? {},
    staffPhones: p.staffPhones ?? [],
  };
}

function shortName(name) {
  const parts = String(name ?? '').trim().split(/\s+/).filter(Boolean);
  if (parts.length === 0) return null;
  if (parts.length === 1) return parts[0];
  return `${parts[0]} ${parts.at(-1)[0]}.`;
}

/// view: 'customer' | 'vendor' | 'admin'
export function orderJson(o, view = 'customer') {
  const d = o.data;
  const out = {
    id: o.id,
    speed: o.speed,
    status: o.status,
    lines: d.lines,
    address: d.address,
    createdAt: o.created_at,
    promisedBy: o.promised_by,
    total: o.total,
    bill: d.bill,
    pickupCode: d.pickupCode,
    slotLabel: d.slotLabel ?? null,
    riderNote: d.riderNote ?? null,
    laundryName: d.laundry?.name ?? null,
    laundryArea: d.laundry?.area ?? null,
    laundryDistanceKm: d.laundry?.distanceKm ?? null,
    rider: d.rider ?? null,
    customerPhotos: d.customerPhotos ?? [],
    receivePhoto: d.receivePhoto ?? null,
    packingPhoto: d.packingPhoto ?? null,
    packedCount: d.packedCount ?? null,
    flags: d.flags ?? [],
    timestamps: d.timestamps ?? {},
    countMismatch: d.countMismatch ?? false,
    paymentMethod: d.paymentMethod ?? null,
    invoiceNo: d.invoiceNo ?? null,
    rating: d.rating?.stars ?? null,
    hasIssue: d.hasIssue ?? false,
  };
  if (view !== 'customer') {
    out.customerName = view === 'admin' ? d.customerName ?? null : shortName(d.customerName);
    out.vendorPayout = d.vendorPayout ?? null;
  }
  if (view === 'vendor') {
    // The laundry doesn't need the customer's pickup code or payment details.
    out.pickupCode = '';
    delete out.paymentMethod;
  }
  if (view === 'admin') {
    out.customerId = o.customer_id;
    out.customerPhone = d.customerPhone ?? null;
    out.vendorId = o.vendor_id;
    out.needsAttention = d.needsAttention ?? null;
    out.ratingDetail = d.rating ?? null;
  }
  return out;
}
