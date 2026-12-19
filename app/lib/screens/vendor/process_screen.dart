import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../models/photo.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import '../../widgets/photos.dart';

/// V7 · Process & pack.
class ProcessScreen extends StatefulWidget {
  const ProcessScreen({super.key, required this.orderId});
  final String orderId;

  @override
  State<ProcessScreen> createState() => _ProcessScreenState();
}

class _ProcessScreenState extends State<ProcessScreen> {
  late final Session _s = context.read<Session>();
  Order? _o;
  Timer? _tick;
  int _packed = 0;
  PhotoRef? _packPhoto;

  static const _stages = [OrderStatus.washing, OrderStatus.drying, OrderStatus.ironing];

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 30), (_) => setState(() {}));
  }

  @override
  void dispose() {
    _tick?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final o = await _s.api.getOrder(widget.orderId);
    if (mounted) setState(() => _o = o);
  }

  Future<void> _stage(OrderStatus st) async {
    final o = await _s.api.setOrderStage(widget.orderId, st);
    if (mounted) setState(() => _o = o);
  }

  Future<void> _flag() async {
    final o = _o!;
    String type = 'Stain';
    String? item;
    PhotoRef? photo;
    final items = [
      for (final l in o.lines)
        for (var i = 1; i <= (l.laundryCount ?? l.count); i++) '${l.name} ($i of ${l.laundryCount ?? l.count})',
    ];
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: SdColors.bg,
      showDragHandle: true,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Padding(
          padding: EdgeInsets.fromLTRB(20, 0, 20, MediaQuery.of(c).viewInsets.bottom + 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Flag an item', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            const Text('The customer is told', style: TextStyle(color: SdColors.muted)),
            const SizedBox(height: 14),
            PillChoice<String>(
              options: flagTypes,
              isSelected: (t) => t == type,
              onTap: (t) => set(() => type = t),
              label: (t) => t,
            ),
            const FieldLabel('Item'),
            DropdownButtonFormField<String>(
              initialValue: item,
              isExpanded: true,
              items: [for (final i in items) DropdownMenuItem(value: i, child: Text(i))],
              onChanged: (v) => set(() => item = v),
            ),
            const SizedBox(height: 12),
            PhotoSlot(
              title: 'Photo of the ${type.toLowerCase()}',
              hint: 'Close-up',
              photo: photo,
              compact: true,
              onChanged: (p) => set(() => photo = p),
            ),
            const SizedBox(height: 14),
            BusyButton(
              label: 'Flag item',
              onPressed: item == null || photo == null
                  ? null
                  : () async {
                      final up = await _s.api.uploadPhoto(photo!, purpose: 'vendor_flag');
                      final updated = await _s.api.flagItem(o.id, ItemFlag(type: type, item: item!, photo: up));
                      if (c.mounted) Navigator.pop(c);
                      if (mounted) setState(() => _o = updated);
                    },
            ),
          ]),
        ),
      ),
    );
  }

  Future<void> _pack() async {
    final up = await _s.api.uploadPhoto(_packPhoto!, purpose: 'vendor_packed');
    await _s.api.packOrder(widget.orderId, packedCount: _packed, packingPhoto: up);
    if (!mounted) return;
    toast(context, 'Packed. Return ride is being booked.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final o = _o;
    if (o == null) {
      return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator(color: SdColors.teal)));
    }
    final received = o.laundryPieces ?? o.pieces;
    final left = o.promisedBy.difference(DateTime.now());
    final due = o.speed == OrderSpeed.express
        ? o.promisedBy.subtract(const Duration(minutes: 30))
        : o.promisedBy;
    final packedDone = o.status == OrderStatus.packed;

    return Scaffold(
      appBar: AppBar(title: Text('Tracking ID · ${o.trackingId}'), actions: [
        Padding(
          padding: const EdgeInsets.only(right: 16),
          child: Center(
              child: o.speed == OrderSpeed.express ? Badge2.lime('Express') : Badge2('Standard', bg: SdColors.aquaSoft)),
        ),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        if (o.countMismatch)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: SdCard(
              color: SdColors.warnSoft,
              borderColor: null,
              child: const Text('Count mismatch reported. Our team is checking; carry on with the order.'),
            ),
          ),
        SdCard(
          color: SdColors.teal,
          borderColor: null,
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Due back ${dayLabel(due) == 'Today' ? '' : '${dayLabel(due).toLowerCase()} '}by ${timeOfDay(due)}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                const Text('Return ride is booked when you mark it packed',
                    style: TextStyle(color: Color(0xFFB9D6D3), fontSize: 12.5)),
              ]),
            ),
            Text(
              left.isNegative
                  ? 'late'
                  : '${left.inHours}:${(left.inMinutes % 60).toString().padLeft(2, '0')}',
              style: const TextStyle(color: SdColors.lime, fontSize: 26, fontWeight: FontWeight.w800),
            ),
          ]),
        ),
        const SectionTitle('Stage'),
        Row(children: [
          for (var i = 0; i < _stages.length; i++) ...[
            if (i > 0) const SizedBox(width: 8),
            Expanded(child: _stageTile(o, _stages[i])),
          ],
        ]),
        const SizedBox(height: 8),
        const Text('Tap the next stage when you start it.', style: TextStyle(color: SdColors.muted, fontSize: 12.5)),
        const SectionTitle('Flags'),
        for (final f in o.flags)
          SdCard(
            margin: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              PhotoThumb(f.photo, height: 44, width: 44),
              const SizedBox(width: 12),
              Expanded(child: Text('${f.type} · ${f.item}', style: const TextStyle(fontWeight: FontWeight.w600))),
            ]),
          ),
        OutlinedButton.icon(
            onPressed: packedDone ? null : _flag,
            icon: const Icon(Icons.flag_outlined),
            label: const Text('Flag an item')),
        if (!packedDone) ...[
          const SectionTitle('Pack & seal'),
          SdCard(
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Pieces packed', style: TextStyle(fontWeight: FontWeight.w700)),
                  Text('must equal $received received',
                      style: TextStyle(
                          color: _packed == received ? SdColors.leaf : SdColors.muted, fontSize: 12.5)),
                ]),
              ),
              Counter(value: _packed, onChanged: (v) => setState(() => _packed = v)),
            ]),
          ),
          const SizedBox(height: 10),
          PhotoSlot(
            title: 'Packing photo',
            hint: 'Bag sealed, label visible',
            photo: _packPhoto,
            compact: true,
            onChanged: (p) => setState(() => _packPhoto = p),
          ),
        ] else ...[
          const SizedBox(height: 16),
          SdCard(
            color: SdColors.limeSoft,
            borderColor: null,
            child: Text(
                'Packed ${o.packedCount} pieces. ${o.rider == null ? 'Booking the return ride…' : 'Rider ${o.rider!.name} (${o.rider!.provider}) arriving in ${o.rider!.etaMinutes} min.'}'),
          ),
        ],
      ]),
      bottomNavigationBar: packedDone
          ? null
          : BottomActions(children: [
              BusyButton(
                label: 'Mark packed & ready',
                onPressed: o.status == OrderStatus.ironing && _packed == received && _packPhoto != null
                    ? _pack
                    : null,
              ),
              if (o.status != OrderStatus.ironing)
                const Text('Finish ironing first', style: TextStyle(color: SdColors.muted, fontSize: 12.5)),
            ]),
    );
  }

  Widget _stageTile(Order o, OrderStatus st) {
    final done = o.status.index > st.index;
    final now = o.status == st;
    final next = o.status.index == st.index - 1;
    final ts = o.timestamps[st.name];
    final label = switch (st) {
      OrderStatus.washing => 'Washing',
      OrderStatus.drying => 'Drying',
      _ => 'Ironing',
    };
    return SdCard(
      onTap: next ? () => _stage(st) : null,
      color: now ? SdColors.teal : (done ? SdColors.aquaSoft : Colors.white),
      borderColor: next ? SdColors.teal : (now ? null : SdColors.border),
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      child: Column(children: [
        Icon(done ? Icons.check_circle : (now ? Icons.autorenew : Icons.radio_button_unchecked),
            color: now ? SdColors.lime : SdColors.teal),
        const SizedBox(height: 6),
        Text(label,
            style: TextStyle(fontWeight: FontWeight.w700, color: now ? Colors.white : SdColors.text)),
        Text(now ? 'now' : (ts != null ? timeOfDay(ts) : (next ? 'tap to start' : '')),
            style: TextStyle(fontSize: 11.5, color: now ? SdColors.lime : SdColors.muted)),
      ]),
    );
  }
}
