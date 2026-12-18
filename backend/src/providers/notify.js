// Alerts to laundries and the Swoopdry team. Logs only for now; Firebase
// Cloud Messaging push comes later (send to each vendor's device tokens).

export const notify = {
  /// No laundry could take an order: tell every approved laundry and the admin.
  async noLaundryForOrder(order, vendors) {
    console.warn(
      `[notify] ${order.id}: no laundry is online/free. Alerting ${vendors.length} approved laundries; admin should call them.`,
    );
    for (const v of vendors) console.log(`[notify] -> ${v.profile?.shopName ?? v.id} (${v.phone ?? 'no phone'})`);
  },
};
