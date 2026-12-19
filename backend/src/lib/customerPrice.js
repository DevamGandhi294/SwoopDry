// How the customer price of an item is worked out (one price for the whole city):
//
//   laundry rate  = highest (or average) of the approved laundries' own rates for the item;
//                   a laundry that hasn't set a rate counts with the item's base rate
//   margin        = the item's own margin, else the default from settings.pricing
//                   ('pct' = % of the laundry rate, 'flat' = ₹ per piece)
//   customer price = laundry rate + margin, rounded UP to settings.pricing.roundTo (₹1, ₹5 ...)
//   fixed price   = if the admin set one, it wins over all of the above
//
// Orders go to the nearest free laundry, which is paid its own rate. With "highest"
// the margin is never negative, whichever laundry gets the order.

export const PRICE_BASES = ['highest', 'average', 'lowest'];

export function basisRate(rates, basis) {
  if (!rates.length) return null;
  if (basis === 'lowest') return Math.min(...rates);
  if (basis === 'average') return Math.round(rates.reduce((s, r) => s + r, 0) / rates.length);
  return Math.max(...rates);
}

export function marginFor(item, pricing) {
  const type = item.marginType ?? pricing.marginType ?? 'pct';
  const value = Number(item.marginValue ?? pricing.marginValue ?? 0);
  return { type, value };
}

export function roundUp(v, step) {
  const s = Math.max(1, Number(step) || 1);
  return Math.ceil(Math.round(v * 100) / 100 / s) * s;
}

/// item: { rate (base), marginType, marginValue, fixedPrice }
/// laundryRates: rates of each approved laundry for this item (own or base)
export function customerPrice(item, laundryRates, pricing) {
  const rates = laundryRates.length ? laundryRates : [item.rate];
  const base = basisRate(rates, pricing.priceBasis ?? 'highest');
  const m = marginFor(item, pricing);
  const computed = roundUp(base + (m.type === 'flat' ? m.value : (base * m.value) / 100), pricing.roundTo);
  return {
    price: item.fixedPrice ?? computed,
    computed,
    laundryRate: base,
    margin: m,
    minRate: Math.min(...rates),
    maxRate: Math.max(...rates),
    laundries: laundryRates.length,
  };
}
