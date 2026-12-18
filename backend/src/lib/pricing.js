// Same rules as the app's lib/models/pricing.dart. The app shows its own
// estimate; this result is the one that is charged.

export function deliveryLine(ordersPlaced, p) {
  const n = ordersPlaced + 1;
  const inIntro = n <= p.introCount;
  const label = 'Pickup & delivery';
  switch (p.deliveryFeeMode) {
    case 'alwaysFree':
      return { label, amount: 0, note: 'Free' };
    case 'alwaysPaid':
      return { label, amount: p.deliveryFee, note: null };
    case 'paidFirstThenFree':
      return inIntro ? { label, amount: p.deliveryFee, note: null } : { label, amount: 0, note: 'Free' };
    case 'freeForFirstOrders':
    default:
      return inIntro
        ? { label, amount: 0, note: `Free · order ${n} of ${p.introCount}` }
        : { label, amount: p.deliveryFee, note: null };
  }
}

/// catalog: [{id,name,group,rate}], counts: {itemId: pieces}, pricing: settings.pricing
export function computeBill({ catalog, counts, speed, ordersPlaced, pricing }) {
  const p = { ...pricing, introCount: pricing.introOrderCount };
  const lines = [];
  let total = 0;
  let pieces = 0;
  let itemsTotal = 0;

  const groups = new Map();
  for (const it of catalog) {
    const c = counts[it.id] ?? 0;
    if (c <= 0) continue;
    const prev = groups.get(it.group) ?? [0, 0];
    groups.set(it.group, [prev[0] + c, prev[1] + c * it.rate]);
    pieces += c;
  }
  for (const [g, [n, amt]] of groups) {
    const label = g === 'Other' ? 'Other items' : g;
    lines.push({ label: `${label} · ${n} ${n === 1 ? 'piece' : 'pieces'}`, amount: amt, note: null });
    total += amt;
    itemsTotal += amt;
  }

  const serviceFee = pricing.serviceFee ?? null;
  lines.push({ label: 'Swoopdry service fee', amount: serviceFee, note: serviceFee == null ? 'TBD' : null });
  total += serviceFee ?? 0;

  if (speed === 'express') {
    lines.push({ label: 'Express', amount: pricing.expressFee, note: null });
    total += pricing.expressFee;
  }

  const d = deliveryLine(ordersPlaced, p);
  lines.push(d);
  total += d.amount ?? 0;

  return { lines, total, pieces, itemsTotal };
}
