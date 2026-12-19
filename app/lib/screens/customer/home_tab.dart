import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../models/address.dart';
import '../../models/catalog.dart';
import '../../models/order.dart';
import '../../models/pricing.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import '../../widgets/login_prompt.dart';
import '../../widgets/timeline.dart';
import '../booking/booking_flow.dart';
import 'address_screen.dart';
import 'track_screen.dart';

class _HomeData {
  _HomeData(this.status, this.rates, this.active);
  final ServiceStatus status;
  final List<ServiceRate> rates;
  final Order? active;
}

/// 07 · Home. Works for guests too (no login, no address).
///
/// Top to bottom: who/where, the ongoing order (highlighted), two clear
/// "Book" buttons for Express and Standard, then the per-piece rates.
class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.onOpenOrders});
  final VoidCallback onOpenOrders;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final addr = s.selectedAddress;
    return FutureView<_HomeData>(
      key: ValueKey('${s.user?.id}-${addr?.id}'),
      load: () async {
        final status = await loadServiceStatus(s, addr?.id);
        final rates = await s.api.getServiceRates();
        Order? active;
        if (s.user != null) {
          final orders = await s.api.getMyOrders();
          active = orders.where((o) => o.status.isActive).firstOrNull;
        }
        return _HomeData(status, rates, active);
      },
      builder: (context, d, reload) => RefreshIndicator(
        color: SdColors.teal,
        onRefresh: () async => reload(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            _header(context, s, addr),
            if (d.active != null) ...[
              const SizedBox(height: 18),
              _ongoing(context, d.active!, reload),
            ],
            const SectionTitle('Book a pickup'),
            _bookCard(
              context,
              icon: Icons.bolt_rounded,
              title: 'Express',
              lines: d.status.expressAvailable
                  ? 'Rider in ~${d.status.expressPickupMinutes} min · back in ~${d.status.expressReturnHours} hours'
                  : 'Closed now · opens at ${d.status.nextExpressAt}',
              note: '+${rupees(AppConfig.expressFee)} Express fee',
              button: 'Book Express',
              dark: true,
              enabled: d.status.expressAvailable,
              onTap: () => _start(context, OrderSpeed.express, reload),
            ),
            const SizedBox(height: 12),
            _bookCard(
              context,
              icon: Icons.event_available_outlined,
              title: 'Standard',
              lines: 'Pick a pickup slot · back in 24–48 hours',
              note: 'No extra fee',
              button: 'Book Standard',
              dark: false,
              enabled: true,
              onTap: () => _start(context, OrderSpeed.standard, reload),
            ),
            _freeDeliveryNote(s),
            SectionTitle('Rates',
                trailing: const Text('per piece',
                    style: TextStyle(color: SdColors.muted, fontSize: 12.5))),
            for (final r in d.rates) _rateRow(r),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, Session s, Address? addr) {
    if (s.user == null) {
      return Row(children: [
        const SdLogo(size: 40),
        const SizedBox(width: 10),
        const Expanded(
          child: Text('swoopdry',
              style: TextStyle(fontWeight: FontWeight.w800, fontSize: 22, color: SdColors.teal)),
        ),
        OutlinedButton(
          style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
          onPressed: () => openLogin(context),
          child: const Text('Log in'),
        ),
      ]);
    }
    return Row(children: [
      Expanded(
        child: InkWell(
          onTap: () => addr == null
              ? Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const AddressScreen()))
              : _pickAddress(context, s),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Overline(addr == null ? 'Pickup from' : 'Pickup from · ${addr.labelText}'),
            const SizedBox(height: 4),
            Row(children: [
              Flexible(
                child: Text(addr?.building ?? 'Add pickup address',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 17,
                        color: addr == null ? SdColors.teal : SdColors.night)),
              ),
              Icon(addr == null ? Icons.add : Icons.keyboard_arrow_down,
                  color: addr == null ? SdColors.teal : SdColors.night),
            ]),
          ]),
        ),
      ),
      Initials(s.user?.initials ?? 'S'),
    ]);
  }

  Future<void> _start(BuildContext context, OrderSpeed speed, VoidCallback reload) async {
    await startBooking(context, speed);
    reload();
  }

  /// Big, obviously tappable booking card with a real button inside.
  Widget _bookCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String lines,
    required String note,
    required String button,
    required bool dark,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    final bg = !enabled
        ? const Color(0xFFDCE4E2)
        : dark
            ? SdColors.teal
            : Colors.white;
    final fg = !enabled ? SdColors.muted : (dark ? Colors.white : SdColors.night);
    final sub = !enabled ? SdColors.muted : (dark ? const Color(0xFFB9D6D3) : SdColors.muted);
    return SdCard(
      color: bg,
      borderColor: dark || !enabled ? null : SdColors.border,
      onTap: enabled ? onTap : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          IconTile(icon,
              bg: !enabled ? Colors.white : (dark ? SdColors.lime : SdColors.aquaSoft),
              fg: !enabled ? SdColors.faint : (dark ? SdColors.night : SdColors.teal)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(color: fg, fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 2),
              Text(lines, style: TextStyle(color: sub, fontSize: 13)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
            child: Text(note,
                style: TextStyle(
                    color: dark && enabled ? SdColors.lime : sub,
                    fontWeight: FontWeight.w700,
                    fontSize: 13)),
          ),
          FilledButton.icon(
            onPressed: enabled ? onTap : null,
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              backgroundColor: dark ? SdColors.lime : SdColors.teal,
              foregroundColor: dark ? SdColors.night : Colors.white,
            ),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward_rounded, size: 20),
            label: Text(button),
          ),
        ]),
      ]),
    );
  }

  /// Highlighted card for an order in progress.
  Widget _ongoing(BuildContext context, Order o, VoidCallback reload) {
    Future<void> open() async {
      await Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => TrackScreen(orderId: o.id)));
      reload();
    }

    final eta = o.rider != null &&
            (o.status == OrderStatus.riderToPickup || o.status == OrderStatus.outForDelivery)
        ? 'Rider ${o.rider!.etaMinutes} min away'
        : 'Back by ${timeOfDay(o.promisedBy)}';
    return Container(
      decoration: BoxDecoration(
        color: SdColors.night,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: SdColors.lime, width: 2),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Badge2.lime('ONGOING ORDER'),
          const Spacer(),
          Text(o.id,
              style: const TextStyle(color: Color(0xFFB9D6D3), fontWeight: FontWeight.w700)),
        ]),
        const SizedBox(height: 12),
        Text(o.status.label,
            style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text('${o.status.activity} · $eta',
            style: const TextStyle(color: Color(0xFFB9D6D3), fontSize: 13)),
        const SizedBox(height: 14),
        SegmentBar(total: 6, done: o.status.step, onDark: true),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: open,
          style: FilledButton.styleFrom(
            backgroundColor: SdColors.lime,
            foregroundColor: SdColors.night,
            minimumSize: const Size.fromHeight(46),
          ),
          icon: const Icon(Icons.location_searching_rounded, size: 20),
          label: const Text('Track order'),
        ),
      ]),
    );
  }

  Widget _freeDeliveryNote(Session s) {
    final left = Pricing.freeDeliveriesLeft(s.user?.ordersPlaced ?? 0);
    if (left == null || left == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: SdCard(
        color: SdColors.limeSoft,
        borderColor: null,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(children: [
          const Icon(Icons.local_shipping_outlined, color: SdColors.teal, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              s.user == null
                  ? 'Free pickup & delivery on your first ${AppConfig.introOrderCount} orders'
                  : 'Free pickup & delivery: $left of ${AppConfig.introOrderCount} left',
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _rateRow(ServiceRate r) {
    final (icon, bg, fg) = switch (r.kind) {
      'fold' => (Icons.dry_cleaning_outlined, SdColors.limeSoft, SdColors.teal),
      'iron' => (Icons.iron_outlined, SdColors.violetSoft, SdColors.violet),
      'shoe' => (Icons.ice_skating_outlined, SdColors.warnSoft, SdColors.warn),
      _ => (Icons.local_laundry_service_outlined, SdColors.aquaSoft, SdColors.teal),
    };
    return SdCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Row(children: [
        IconTile(icon, bg: bg, fg: fg),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(r.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            Text(r.subtitle, style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
          ]),
        ),
        Text(r.priceText, style: const TextStyle(fontWeight: FontWeight.w700)),
      ]),
    );
  }

  Future<void> _pickAddress(BuildContext context, Session s) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final a in s.addresses)
            ListTile(
              leading: Icon(
                  a.id == s.selectedAddress?.id ? Icons.radio_button_checked : Icons.radio_button_off,
                  color: SdColors.teal),
              title: Text('${a.labelText} · ${a.building}'),
              subtitle: Text(a.area),
              onTap: () {
                s.selectAddress(a);
                Navigator.pop(c);
              },
            ),
          ListTile(
            leading: const Icon(Icons.add, color: SdColors.teal),
            title: const Text('Add new address',
                style: TextStyle(color: SdColors.teal, fontWeight: FontWeight.w700)),
            onTap: () {
              Navigator.pop(c);
              Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const AddressScreen()));
            },
          ),
        ]),
      ),
    );
  }
}
