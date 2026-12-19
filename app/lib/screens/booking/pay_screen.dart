import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/api.dart';
import '../../state/booking_draft.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import '../../widgets/order_widgets.dart';
import '../customer/track_screen.dart';
import 'booking_flow.dart';

/// 11 · Pay (online only, upfront). Price is locked once paid.
class PayScreen extends StatelessWidget {
  const PayScreen({super.key});

  Future<void> _pay(BuildContext context, BookingDraft d) async {
    final s = context.read<Session>();
    final nav = Navigator.of(context);
    final bill = d.bill;

    // 1. Upload both photos.
    final photos = [
      await s.api.uploadPhoto(d.clothesPhoto!, purpose: 'order_clothes'),
      await s.api.uploadPhoto(d.packedPhoto!, purpose: 'order_packed'),
    ];
    // 2. Create order (awaiting payment). Backend re-checks the total.
    final intent = await s.api.createOrder(OrderRequest(
      speed: d.speed,
      addressId: d.address!.id,
      counts: Map.of(d.counts)..removeWhere((_, v) => v == 0),
      photos: photos,
      slotId: d.slot?.id,
      riderNote: d.riderNote.trim().isEmpty ? null : d.riderNote.trim(),
      expectedTotal: bill.total,
    ));
    // 3. Payment sheet (Razorpay / wallet).
    final result = await s.payments.pay(intent,
        method: d.paymentMethod, phone: s.user!.phone, name: s.user!.name);
    // 4. Confirm. Payment failed -> no order is created.
    final order = await s.api.confirmPayment(intent, result);
    await s.refreshUser();
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => TrackScreen(orderId: order.id, justBooked: true)),
      (r) => r.isFirst,
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = context.watch<BookingDraft>();
    final wallet = context.select<Session, int>((s) => s.user?.walletBalance ?? 0);
    final bill = d.bill;

    Widget method(String id, IconData icon, String title, String sub, {bool enabled = true}) {
      final sel = d.paymentMethod == id;
      return SdCard(
        margin: const EdgeInsets.only(bottom: 10),
        onTap: enabled ? () => d.setPayment(id) : null,
        borderColor: sel ? SdColors.teal : SdColors.border,
        child: Row(children: [
          IconTile(icon, bg: enabled ? SdColors.aquaSoft : SdColors.bg,
              fg: enabled ? SdColors.teal : SdColors.faint),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title,
                  style: TextStyle(
                      fontWeight: FontWeight.w700,
                      color: enabled ? SdColors.text : SdColors.faint)),
              Text(sub, style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
            ]),
          ),
          Icon(sel ? Icons.radio_button_checked : Icons.radio_button_off,
              color: sel ? SdColors.teal : SdColors.faint),
        ]),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('New order')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          const StepHeader(step: 4, title: 'Pay'),
          BillView(bill: bill),
          const SectionTitle('Pay with'),
          method('upi', Icons.qr_code_2, 'UPI', 'GPay, PhonePe, Paytm, any UPI app'),
          method('card', Icons.credit_card, 'Card', 'Debit or credit'),
          method('wallet', Icons.account_balance_wallet_outlined, 'Swoopdry wallet',
              'Balance ${rupees(wallet)}',
              enabled: wallet >= bill.total),
          const SizedBox(height: 6),
          const Text(
            "Your price is locked when you pay. If the laundry counts differently, "
            "our team sorts it out with you. You're never charged extra without asking.",
            style: TextStyle(color: SdColors.muted, fontSize: 13, height: 1.45),
          ),
        ],
      ),
      bottomNavigationBar: BottomActions(children: [
        BusyButton(
          label: 'Pay ${rupees(bill.total)} & book pickup',
          onPressed: () => _pay(context, d),
        ),
      ]),
    );
  }
}
