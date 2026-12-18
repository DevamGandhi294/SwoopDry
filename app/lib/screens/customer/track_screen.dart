import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import '../../widgets/map_placeholder.dart';
import '../../widgets/photos.dart';
import '../../widgets/timeline.dart';
import 'order_detail_screen.dart';
import 'report_screen.dart';

/// 12 · Live tracking, 13 · At the laundry, 14 · Delivered & rating.
/// One screen that changes with the order status. Polls every 10 s
/// (swap for push / websocket later).
class TrackScreen extends StatefulWidget {
  const TrackScreen({super.key, required this.orderId, this.justBooked = false});
  final String orderId;
  final bool justBooked;

  @override
  State<TrackScreen> createState() => _TrackScreenState();
}

class _TrackScreenState extends State<TrackScreen> {
  late final Session _s = context.read<Session>();
  Order? _o;
  Object? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final o = await _s.api.getOrder(widget.orderId);
      if (mounted) setState(() => _o = o);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _cancel() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel this order?'),
        content: const Text('It is free until the rider picks up. The full amount goes back to your wallet.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Keep order')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Cancel order')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final o = await _s.api.cancelOrder(widget.orderId);
      await _s.refreshUser();
      if (mounted) setState(() => _o = o);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = _o;
    if (o == null) {
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child: _error != null
              ? Text('$_error')
              : const CircularProgressIndicator(color: SdColors.teal),
        ),
      );
    }
    final demo = _s.demo;
    final Widget body;
    if (o.status == OrderStatus.cancelled) {
      body = _cancelled(o);
    } else if (o.status == OrderStatus.delivered) {
      body = _DeliveredView(order: o, onChanged: _load);
    } else if (o.status.atLaundry) {
      body = _atLaundry(o);
    } else {
      body = _rider(o);
    }
    return Scaffold(
      appBar: AppBar(
        title: Text('Tracking ID · ${o.trackingId}'),
        actions: [
          IconButton(
            tooltip: 'Order details',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => OrderDetailScreen(orderId: o.id))),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        color: SdColors.teal,
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
          if (widget.justBooked && o.status.index <= OrderStatus.riderToPickup.index)
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: SdCard(
                color: SdColors.limeSoft,
                borderColor: null,
                child: Text('Paid ${rupees(o.total)}. Write Tracking ID ${o.trackingId} on your bag before the rider comes.',
                    style: const TextStyle(fontWeight: FontWeight.w600)),
              ),
            ),
          body,
          if (demo != null && o.status.isActive)
            DemoButton(
              label: 'move order to next step',
              onTap: () async {
                await demo.advanceOrder(o.id);
                await _load();
              },
            ),
        ]),
      ),
    );
  }

  // ---- 12 · rider on the way (pickup or delivery leg)
  Widget _rider(Order o) {
    final delivering = o.status == OrderStatus.outForDelivery;
    final r = o.rider;
    final title = switch (o.status) {
      OrderStatus.awaitingLaundry => 'Assigning a laundry',
      OrderStatus.pickedUp => 'On the way to the laundry',
      _ when r == null => 'Finding a rider',
      _ => 'Arriving in ${r.etaMinutes} min',
    };
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: MapPlaceholder(height: 190, showRider: r != null),
      ),
      const SizedBox(height: 16),
      Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            Text(delivering ? 'Rider bringing your clothes back' : o.status.activity,
                style: const TextStyle(color: SdColors.muted)),
          ]),
        ),
        o.speed == OrderSpeed.express ? Badge2.lime('Express') : Badge2('Standard'),
      ]),
      if (r != null) ...[
        const SizedBox(height: 14),
        SdCard(
          child: Row(children: [
            Initials(r.initials),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r.name} · ${r.provider}', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${r.vehicle} · ${r.rating.toStringAsFixed(1)} rating',
                    style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
              ]),
            ),
            IconButton.filled(
              style: IconButton.styleFrom(backgroundColor: SdColors.teal),
              tooltip: 'Call rider',
              onPressed: () => toast(context, 'Calling ${r.maskedPhone ?? 'rider'} (masked number)'),
              icon: const Icon(Icons.call, color: Colors.white),
            ),
          ]),
        ),
      ],
      if (!delivering && o.status.index <= OrderStatus.riderToPickup.index) ...[
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _codeBox('Tracking ID · on bag', o.trackingId)),
          const SizedBox(width: 12),
          Expanded(child: _codeBox('Pickup code', o.pickupCode)),
        ]),
      ],
      const SizedBox(height: 18),
      Timeline(steps: [
        TimelineStep('Paid & laundry assigned',
            subtitle: o.laundryName == null
                ? 'Assigning…'
                : '${o.laundryName}, ${o.laundryArea ?? ''} · ${o.laundryDistanceKm ?? ''} km',
            state: o.status == OrderStatus.awaitingLaundry ? StepState2.current : StepState2.done),
        if (!delivering) ...[
          TimelineStep('Rider picking up',
              subtitle: 'Hand over the bag, give the code',
              state: o.status == OrderStatus.riderToPickup
                  ? StepState2.current
                  : o.status.index > OrderStatus.riderToPickup.index
                      ? StepState2.done
                      : StepState2.todo),
          TimelineStep('At the laundry',
              state: o.status == OrderStatus.pickedUp ? StepState2.current : StepState2.todo),
        ] else ...[
          TimelineStep('Cleaned & packed', state: StepState2.done),
          TimelineStep('Out for delivery',
              subtitle: 'Promise: by ${timeOfDay(o.promisedBy)}', state: StepState2.current),
        ],
      ]),
      if (o.status.index <= OrderStatus.riderToPickup.index)
        Center(
          child: TextButton(
            onPressed: _cancel,
            style: TextButton.styleFrom(foregroundColor: SdColors.danger),
            child: const Text('Cancel order (free until pickup)'),
          ),
        ),
    ]);
  }

  Widget _codeBox(String label, String value) => SdCard(
        color: SdColors.teal,
        borderColor: null,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Overline(label, color: const Color(0xFFB9D6D3)),
          const SizedBox(height: 6),
          Text(value,
              style: const TextStyle(
                  color: SdColors.lime, fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 1)),
        ]),
      );

  // ---- 13 · at the laundry
  Widget _atLaundry(Order o) {
    final lc = o.laundryPieces;
    final matches = !o.countMismatch;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(o.status.label, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      Text(o.status.activity, style: const TextStyle(color: SdColors.muted)),
      const SizedBox(height: 14),
      SdCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Expanded(
                child: Text('Received at the laundry', style: TextStyle(fontWeight: FontWeight.w700))),
            matches ? Badge2('Count matches') : Badge2.warn("We're checking your count"),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: PhotoThumb(o.receivePhoto, height: 90, label: 'Opened box')),
            const SizedBox(width: 8),
            Expanded(
                child: PhotoThumb(o.customerPhotos.isEmpty ? null : o.customerPhotos.first,
                    height: 90, label: 'Your photo')),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            _stat('${o.pieces}', 'You counted'),
            _stat(lc == null ? '–' : '$lc', 'Laundry counted'),
            _stat(rupees(o.total), 'Paid, locked'),
          ]),
        ]),
      ),
      if (o.flags.isNotEmpty) ...[
        const SizedBox(height: 12),
        for (final f in o.flags)
          SdCard(
            color: SdColors.warnSoft,
            borderColor: null,
            margin: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              const Icon(Icons.flag_outlined, color: SdColors.warn),
              const SizedBox(width: 10),
              Expanded(
                child: Text('1 item flagged: ${f.type.toLowerCase()} on ${f.item}. It may not fully come out.'),
              ),
              if (f.photo != null)
                TextButton(
                  onPressed: () => showDialog<void>(
                      context: context,
                      builder: (_) => Dialog(child: PhotoThumb(f.photo, height: 320))),
                  child: const Text('See photo'),
                ),
            ]),
          ),
      ],
      const SizedBox(height: 16),
      Timeline(steps: orderTimeline(o)),
      OutlinedButton.icon(
        onPressed: () => toast(context, 'Opening support chat on WhatsApp'),
        icon: const Icon(Icons.chat_outlined),
        label: const Text('Chat with support'),
      ),
    ]);
  }

  Widget _stat(String v, String l) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(v, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          Text(l, style: const TextStyle(color: SdColors.muted, fontSize: 12)),
        ]),
      );

  Widget _cancelled(Order o) => Column(children: [
        const SizedBox(height: 40),
        const Icon(Icons.cancel_outlined, size: 56, color: SdColors.faint),
        const SizedBox(height: 12),
        const Text('Order cancelled', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Text('${rupees(o.total)} went back to your Swoopdry wallet.',
            style: const TextStyle(color: SdColors.muted)),
      ]);
}

/// Full timeline with times, used on tracking and order detail.
List<TimelineStep> orderTimeline(Order o) {
  StepState2 st(OrderStatus from, [OrderStatus? to]) {
    final i = o.status.index;
    if (i > (to ?? from).index) return StepState2.done;
    if (i >= from.index) return StepState2.current;
    return StepState2.todo;
  }

  String? at(String k) => o.timestamps[k] == null ? null : timeOfDay(o.timestamps[k]!);
  final processing = st(OrderStatus.washing, OrderStatus.ironing);
  return [
    TimelineStep('Picked up', subtitle: at('pickedUp'), state: st(OrderStatus.pickedUp)),
    TimelineStep('Received & counted',
        subtitle: at('receivedAtLaundry'), state: st(OrderStatus.receivedAtLaundry)),
    TimelineStep('Washing & ironing',
        subtitle: processing == StepState2.current
            ? '${o.status.activity} · ready by ~${timeOfDay(o.promisedBy.subtract(const Duration(minutes: 30)))}'
            : null,
        state: processing),
    TimelineStep('Packed & sealed', subtitle: at('packed'), state: st(OrderStatus.packed)),
    TimelineStep('Out for delivery', state: st(OrderStatus.outForDelivery)),
    TimelineStep('Delivered',
        subtitle: o.status == OrderStatus.delivered
            ? at('delivered')
            : 'Promise: by ${timeOfDay(o.promisedBy)}',
        state: o.status == OrderStatus.delivered ? StepState2.done : StepState2.todo),
  ];
}

/// 14 · Delivered & rating.
class _DeliveredView extends StatefulWidget {
  const _DeliveredView({required this.order, required this.onChanged});
  final Order order;
  final Future<void> Function() onChanged;

  @override
  State<_DeliveredView> createState() => _DeliveredViewState();
}

class _DeliveredViewState extends State<_DeliveredView> {
  static const _tags = ['Well ironed', 'On time', 'Smells fresh', 'Neat folding'];
  int _stars = 0;
  final Set<String> _picked = {};
  final _comment = TextEditingController();
  bool _confirmed = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    final api = context.read<Session>().api;
    final packed = o.packedCount ?? o.laundryPieces ?? o.pieces;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        const Text('Delivered', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
        const Spacer(),
        if (o.timestamps['delivered'] != null)
          Text(timeOfDay(o.timestamps['delivered']!), style: const TextStyle(color: SdColors.muted)),
      ]),
      const SizedBox(height: 12),
      PhotoThumb(o.packingPhoto, height: 160, label: "Laundry's packing photo (sealed bag)"),
      const SizedBox(height: 14),
      SdCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Check your clothes', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
          const SizedBox(height: 4),
          Text('The laundry packed $packed items. Open the box and confirm.',
              style: const TextStyle(color: SdColors.muted)),
          const SizedBox(height: 12),
          if (_confirmed)
            Badge2('Thanks, confirmed')
          else
            Column(children: [
              BusyButton(
                label: 'All $packed are here',
                onPressed: () async {
                  await api.confirmAllItems(o.id);
                  setState(() => _confirmed = true);
                },
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => ReportScreen(order: o))),
                child: const Text("Something's wrong"),
              ),
            ]),
        ]),
      ),
      const SectionTitle('How was it?'),
      if (o.rating != null)
        Text('You rated this order ${o.rating} / 5. Thank you!',
            style: const TextStyle(color: SdColors.muted))
      else ...[
        Row(children: [
          for (var i = 1; i <= 5; i++)
            IconButton(
              onPressed: () => setState(() => _stars = i),
              icon: Icon(i <= _stars ? Icons.star_rounded : Icons.star_outline_rounded,
                  size: 36, color: i <= _stars ? const Color(0xFFF2B01E) : SdColors.faint),
            ),
        ]),
        PillChoice<String>(
          options: _tags,
          isSelected: _picked.contains,
          onTap: (t) => setState(() => _picked.contains(t) ? _picked.remove(t) : _picked.add(t)),
          label: (t) => t,
        ),
        const FieldLabel('Anything else? (optional)'),
        TextField(controller: _comment, maxLines: 2),
        const SizedBox(height: 14),
        BusyButton(
          label: 'Submit rating',
          onPressed: _stars == 0
              ? null
              : () async {
                  await api.rateOrder(o.id,
                      stars: _stars, tags: _picked.toList(), comment: _comment.text);
                  if (!context.mounted) return;
                  toast(context,
                      _stars <= 2 ? "Sorry about that. Our team will reach out on WhatsApp." : 'Thanks for rating!');
                  await widget.onChanged();
                },
        ),
      ],
    ]);
  }
}
