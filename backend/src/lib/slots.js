// Times are in India time (config.js sets TZ=Asia/Kolkata).

function hourText(h) {
  const h12 = h % 12 === 0 ? 12 : h % 12;
  return { n: h12, ampm: h < 12 ? 'AM' : 'PM' };
}

/// "10–12 PM", "10 AM–12 PM", "6–8 PM"
export function rangeLabel(startH, endH) {
  const a = hourText(startH);
  const b = hourText(endH);
  return a.ampm === b.ampm ? `${a.n}–${b.n} ${b.ampm}` : `${a.n} ${a.ampm}–${b.n} ${b.ampm}`;
}

export function hourLabel(h) {
  const t = hourText(h);
  return `${t.n} ${t.ampm}`;
}

/// Standard pickup slots for today and tomorrow. Slots starting within the
/// next hour are shown as full; slots that already started are left out.
export function buildSlots(now, service) {
  const out = [];
  const len = service.slotLengthHours;
  for (const [offset, dayLabel] of [[0, 'Today'], [1, 'Tomorrow']]) {
    const day = new Date(now.getFullYear(), now.getMonth(), now.getDate() + offset);
    for (const h of service.slotHours) {
      const start = new Date(day.getFullYear(), day.getMonth(), day.getDate(), h);
      const end = new Date(start.getTime() + len * 3600_000);
      if (start <= now) continue;
      const full = start.getTime() < now.getTime() + 3600_000;
      const ymd = `${day.getFullYear()}${String(day.getMonth() + 1).padStart(2, '0')}${String(day.getDate()).padStart(2, '0')}`;
      out.push({
        id: `${ymd}-${h}`,
        label: `${dayLabel} ${rangeLabel(h, h + len)}`,
        start: start.toISOString(),
        end: end.toISOString(),
        full,
      });
    }
  }
  return out;
}

export function expressOpenNow(now, service) {
  const h = now.getHours();
  return h >= service.expressOpenHour && h < service.expressCloseHour;
}

/// Indian financial year label for invoices, e.g. "26-27".
export function financialYear(d) {
  const y = d.getMonth() >= 3 ? d.getFullYear() : d.getFullYear() - 1;
  return `${String(y % 100).padStart(2, '0')}-${String((y + 1) % 100).padStart(2, '0')}`;
}
