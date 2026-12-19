import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../models/vendor.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import 'vendor_order_card.dart';

/// V · Vendor Home: Punch in / Punch out, today's numbers, new orders.
class VendorHomeTab extends StatefulWidget {
  const VendorHomeTab({super.key, this.onSeeAllOrders});
  final VoidCallback? onSeeAllOrders;

  @override
  State<VendorHomeTab> createState() => _VendorHomeTabState();
}

class _VendorHomeTabState extends State<VendorHomeTab> {
  late final Session _s = context.read<Session>();
  VendorStats? _stats;
  List<Order>? _orders;
  Object? _error;
  Timer? _poll;

  @override
  void initState() {
    super.initState();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final st = await _s.api.getVendorStats();
      final o = await _s.api.getVendorOrders();
      if (!mounted) return;
      // Backend may have punched us out at closing time.
      final v = _s.vendor!;
      if (v.settings.punchedIn != st.punchedIn) {
        v.settings.punchedIn = st.punchedIn;
        _s.setVendor(v);
      }
      setState(() {
        _stats = st;
        _orders = o;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _punch(bool on) async {
    if (!on) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Punch out?'),
          content: const Text(
              "You won't get new orders until you punch in again. Orders you already have stay with you."),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Stay online')),
            TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Punch out')),
          ],
        ),
      );
      if (ok != true) return;
    }
    final settings = await _s.api.setPunchedIn(on);
    final v = _s.vendor!..settings = settings;
    _s.setVendor(v);
    if (mounted) toast(context, on ? "You're online. New orders will come in." : "You're offline.");
    await _load();
  }

  Future<void> _changeToday(VendorStats st) async {
    final ctrl = TextEditingController(text: '${st.todayCapacity}');
    final pieces = await showDialog<int>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text("Today's capacity"),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('Pieces you can take today. Your usual is ${_s.vendor!.settings.capacityPieces}. '
              'Tomorrow goes back to your usual.'),
          const SizedBox(height: 12),
          TextField(
            controller: ctrl,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
            decoration: const InputDecoration(suffixText: 'pieces'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, int.tryParse(ctrl.text)), child: const Text('Save')),
        ],
      ),
    );
    if (pieces == null) return;
    try {
      final settings = await _s.api.setTodayCapacity(pieces);
      _s.setVendor(_s.vendor!..settings = settings);
      await _load();
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = context.watch<Session>().vendor!;
    final st = _stats;
    final orders = _orders;
    if (st == null || orders == null) {
      return Center(
          child: _error != null ? Text('$_error') : const CircularProgressIndicator(color: SdColors.teal));
    }
    final newOrders = orders.where(vendorIncoming).toList();
    return RefreshIndicator(
      color: SdColors.teal,
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), children: [
        Row(children: [
          const SdLogo(size: 40),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v.shopName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              Text(_hoursLine(v.settings, st), style: const TextStyle(color: SdColors.muted, fontSize: 13)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        _punchCard(v.settings, st),
        const SizedBox(height: 16),
        Row(children: [
          _stat('${st.completedToday}', 'Done today'),
          const SizedBox(width: 10),
          _stat('${st.completedWeek}', 'This week'),
          const SizedBox(width: 10),
          _stat('${st.completedTotal}', 'All time'),
        ]),
        const SizedBox(height: 12),
        _loadCard(st),
        SectionTitle(
          'New orders',
          trailing: widget.onSeeAllOrders == null
              ? null
              : TextButton(onPressed: widget.onSeeAllOrders, child: const Text('All orders')),
        ),
        if (newOrders.isEmpty)
          SdCard(
            child: Text(
              st.punchedIn ? 'No new orders yet. They show up here as soon as a customer books.' : 'Punch in to get new orders.',
              style: const TextStyle(color: SdColors.muted),
            ),
          ),
        for (final o in newOrders) VendorOrderCard(order: o, onChanged: _load),
        const SizedBox(height: 4),
        Text(
          v.settings.autoAccept
              ? 'Auto-accept is on: new orders land here directly, like a KOT. Change it in Profile > Shop settings.'
              : 'Auto-accept is off: accept each order and give a ready-by time. Express is always within 4 hours.',
          style: const TextStyle(color: SdColors.muted, fontSize: 12.5, height: 1.4),
        ),
      ]),
    );
  }

  String _hoursLine(VendorSettings s, VendorStats st) {
    if (st.opensAt == null) return 'Closed today · ${s.nextOpenText(DateTime.now()) ?? ''}';
    return 'Today ${hhmmText(st.opensAt!)} – ${hhmmText(st.closesAt!)}';
  }

  Widget _punchCard(VendorSettings s, VendorStats st) {
    final on = st.punchedIn;
    final now = DateTime.now();
    final String title;
    final String sub;
    if (on) {
      title = "You're online";
      sub = st.closesAt == null
          ? 'Taking new orders'
          : 'Taking new orders · auto punch-out at ${hhmmText(st.closesAt!)}';
    } else if (st.openNow) {
      title = "You're offline";
      sub = 'Your shop opened at ${hhmmText(st.opensAt!)}. Punch in so customers can book.';
    } else {
      title = "You're offline";
      sub = st.opensAt != null && now.hour * 60 + now.minute < DayHours(st.opensAt!, st.closesAt!).openMin
          ? 'Opens at ${hhmmText(st.opensAt!)}. You can punch in early.'
          : 'Closed for today. ${s.nextOpenText(now) ?? ''}';
    }
    return SdCard(
      color: on ? SdColors.night : Colors.white,
      borderColor: on ? null : (st.openNow ? SdColors.warn : SdColors.border),
      padding: const EdgeInsets.all(18),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 12,
            height: 12,
            decoration: BoxDecoration(shape: BoxShape.circle, color: on ? SdColors.lime : SdColors.faint),
          ),
          const SizedBox(width: 10),
          Text(title,
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: on ? Colors.white : SdColors.text)),
        ]),
        const SizedBox(height: 6),
        Text(sub,
            style: TextStyle(
                color: on ? const Color(0xFFB9D6D3) : (st.openNow ? SdColors.warn : SdColors.muted), fontSize: 13.5)),
        const SizedBox(height: 16),
        SizedBox(
          height: 60,
          child: on
              ? OutlinedButton.icon(
                  onPressed: () => _punch(false),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.white,
                    side: const BorderSide(color: Colors.white54, width: 1.5),
                    textStyle: const TextStyle(fontFamily: 'Manrope', fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  icon: const Icon(Icons.logout),
                  label: const Text('Punch out'),
                )
              : FilledButton.icon(
                  onPressed: () => _punchIn(),
                  style: FilledButton.styleFrom(
                    backgroundColor: SdColors.teal,
                    textStyle: const TextStyle(fontFamily: 'Manrope', fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                  icon: const Icon(Icons.login),
                  label: const Text('Punch in'),
                ),
        ),
      ]),
    );
  }

  Future<void> _punchIn() async {
    try {
      await _punch(true);
    } catch (e) {
      if (mounted) showError(context, e);
    }
  }

  Widget _stat(String value, String label) => Expanded(
        child: SdCard(
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
          child: Column(children: [
            Text(value, style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            Text(label, style: const TextStyle(color: SdColors.muted, fontSize: 12)),
          ]),
        ),
      );

  Widget _loadCard(VendorStats st) {
    final frac = st.todayCapacity == 0 ? 1.0 : (st.piecesToday / st.todayCapacity).clamp(0.0, 1.0);
    final full = st.piecesToday >= st.todayCapacity;
    return SdCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Text("Today's load", style: TextStyle(fontWeight: FontWeight.w700)),
          const Spacer(),
          TextButton(
            onPressed: () => _changeToday(st),
            style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(0, 32)),
            child: const Text('Change today'),
          ),
        ]),
        Text.rich(TextSpan(children: [
          TextSpan(
              text: '${st.piecesToday}',
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: SdColors.night)),
          TextSpan(
              text: ' / ${st.todayCapacity} pieces',
              style: const TextStyle(fontSize: 15, color: SdColors.muted, fontWeight: FontWeight.w600)),
        ])),
        const SizedBox(height: 8),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: LinearProgressIndicator(
            value: frac,
            minHeight: 10,
            backgroundColor: SdColors.bg,
            color: full ? SdColors.warn : SdColors.aqua,
          ),
        ),
        const SizedBox(height: 10),
        Row(children: [
          const Icon(Icons.bolt, size: 18, color: SdColors.teal),
          const SizedBox(width: 4),
          Text('Express ${st.expressToday} / ${st.expressLimit} today',
              style: const TextStyle(fontWeight: FontWeight.w600)),
          const Spacer(),
          if (full) Badge2.warn('Full: no new orders'),
        ]),
        const SizedBox(height: 6),
        const Text('Only Swoopdry uses this to send you orders. Customers never see it.',
            style: TextStyle(color: SdColors.muted, fontSize: 12)),
      ]),
    );
  }
}
