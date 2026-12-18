import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../models/address.dart';
import '../../models/catalog.dart';
import '../../models/order.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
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

/// 07 · Home.
class HomeTab extends StatelessWidget {
  const HomeTab({super.key, required this.onOpenOrders});
  final VoidCallback onOpenOrders;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final addr = s.selectedAddress!;
    return FutureView<_HomeData>(
      key: ValueKey(addr.id),
      load: () async {
        final r = await Future.wait([
          s.api.getServiceStatus(addr.id),
          s.api.getServiceRates(),
          s.api.getMyOrders(),
        ]);
        final orders = r[2] as List<Order>;
        return _HomeData(r[0] as ServiceStatus, r[1] as List<ServiceRate>,
            orders.where((o) => o.status.isActive).firstOrNull);
      },
      builder: (context, d, reload) => RefreshIndicator(
        color: SdColors.teal,
        onRefresh: () async => reload(),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          children: [
            _header(context, s, addr),
            const SizedBox(height: 18),
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: _expressCard(context, d.status, reload)),
                const SizedBox(width: 12),
                Expanded(child: _standardCard(context, reload)),
              ]),
            ),
            if (d.active != null) ...[
              const SizedBox(height: 14),
              _activeStrip(context, d.active!, reload),
            ],
            SectionTitle('Services',
                trailing: const Text('Laundry rates, per piece',
                    style: TextStyle(color: SdColors.muted, fontSize: 12.5))),
            for (final r in d.rates) _rateRow(r),
          ],
        ),
      ),
    );
  }

  Widget _header(BuildContext context, Session s, Address addr) => Row(children: [
        Expanded(
          child: InkWell(
            onTap: () => _pickAddress(context, s),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Overline('Pickup from · ${addr.labelText}'),
              const SizedBox(height: 4),
              Row(children: [
                Flexible(
                  child: Text(addr.building,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                ),
                const Icon(Icons.keyboard_arrow_down),
              ]),
            ]),
          ),
        ),
        Initials(s.user?.initials ?? 'S'),
      ]);

  Future<void> _start(BuildContext context, OrderSpeed speed, VoidCallback reload) async {
    await startBooking(context, speed);
    reload();
  }

  Widget _expressCard(BuildContext context, ServiceStatus st, VoidCallback reload) {
    final on = st.expressAvailable;
    return SdCard(
      color: on ? SdColors.teal : const Color(0xFFDCE4E2),
      borderColor: null,
      onTap: on ? () => _start(context, OrderSpeed.express, reload) : null,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        on ? Badge2.lime('EXPRESS') : Badge2.muted('EXPRESS'),
        const SizedBox(height: 12),
        Text('Back in\n~${st.expressReturnHours} hours',
            style: TextStyle(
                color: on ? Colors.white : SdColors.muted,
                fontSize: 20,
                height: 1.2,
                fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        Text(
          on
              ? 'Pickup in ~${st.expressPickupMinutes} min · +${rupees(AppConfig.expressFee)}'
              : 'Next express at ${st.nextExpressAt}',
          style: TextStyle(
              color: on ? const Color(0xFFB9D6D3) : SdColors.muted, fontSize: 12.5),
        ),
      ]),
    );
  }

  Widget _standardCard(BuildContext context, VoidCallback reload) => SdCard(
        onTap: () => _start(context, OrderSpeed.standard, reload),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Badge2('STANDARD', bg: SdColors.aquaSoft),
          const SizedBox(height: 12),
          const Text('Back in\n24–48 h',
              style: TextStyle(fontSize: 20, height: 1.2, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          const Text('Pick a slot · no extra fee',
              style: TextStyle(color: SdColors.muted, fontSize: 12.5)),
        ]),
      );

  Widget _activeStrip(BuildContext context, Order o, VoidCallback reload) => SdCard(
        borderColor: SdColors.aqua,
        onTap: () async {
          await Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => TrackScreen(orderId: o.id)));
          reload();
        },
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text('Order ${o.id}', style: const TextStyle(fontWeight: FontWeight.w700)),
            const Spacer(),
            Badge2(o.status.label),
          ]),
          const SizedBox(height: 12),
          SegmentBar(total: 6, done: o.status.step),
          const SizedBox(height: 10),
          Text('${o.status.activity} · back by ${timeOfDay(o.promisedBy)}',
              style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
        ]),
      );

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
