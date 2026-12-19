import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../data/admin_api.dart';
import '../data/models.dart';
import '../data/session.dart';
import '../theme/colors.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'shell.dart';

class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key, required this.nav, this.focusOrderId});
  final AdminNav nav;

  /// An order id, or `status:<status>` to open the list filtered.
  final String? focusOrderId;

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  final _search = TextEditingController();
  String _status = 'active'; // all | active | attention | <status>
  String _speed = 'all';
  bool _todayOnly = false;
  String? _selected;
  final _listKey = GlobalKey<AsyncViewState<_OrdersData>>();

  @override
  void initState() {
    super.initState();
    final f = widget.focusOrderId;
    if (f != null && f.startsWith('status:')) {
      _status = f.substring(7);
    } else if (f != null) {
      _selected = f;
      _status = 'all';
    }
  }

  Future<_OrdersData> _load() async {
    final api = context.api;
    final r = await Future.wait([api.orders(), api.vendors(status: 'approved')]);
    return _OrdersData(r[0] as List<AdminOrder>, r[1] as List<Vendor>);
  }

  bool _match(AdminOrder o) {
    switch (_status) {
      case 'all':
        break;
      case 'active':
        if (!o.active) return false;
      case 'attention':
        if (!o.needsAction) return false;
      default:
        if (o.status != _status) return false;
    }
    if (_speed != 'all' && o.speed != _speed) return false;
    if (_todayOnly && (o.createdAt == null || !sameDay(o.createdAt!, DateTime.now()))) return false;
    final q = _search.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      final hay = [o.id, o.customerName, o.customerPhone, o.laundryName, o.areaName].whereType<String>().join(' ').toLowerCase();
      final digits = q.replaceAll(RegExp(r'\D'), '');
      if (!hay.contains(q) && !(digits.length >= 4 && (o.customerPhone ?? '').contains(digits))) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<_OrdersData>(
      key: _listKey,
      load: _load,
      refreshEvery: AdminConfig.refreshEvery,
      builder: (context, d, reload) {
        final list = d.orders.where(_match).toList();
        final wide = MediaQuery.sizeOf(context).width >= 1280;
        final table = _table(list, wide);
        final sel = _selected;
        Widget? detail;
        if (sel != null) {
          detail = OrderDetailPanel(
            key: ValueKey(sel),
            orderId: sel,
            vendors: d.vendors,
            onChanged: reload,
            onClose: () => setState(() => _selected = null),
          );
        }
        return PageScroll(
          children: [
            PageHeader(
              'Orders',
              subtitle: '${list.length} shown · ${d.orders.where((o) => o.active).length} in progress',
              actions: [OutlinedButton.icon(onPressed: reload, icon: const Icon(Icons.refresh, size: 18), label: const Text('Refresh'))],
            ),
            if (wide && detail != null)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(flex: 3, child: table),
                  const SizedBox(width: 18),
                  Expanded(flex: 2, child: detail),
                ],
              )
            else if (detail != null) ...[
              detail,
            ] else
              table,
          ],
        );
      },
    );
  }

  Widget _filters() {
    Widget drop<T>(String label, T value, Map<T, String> items, void Function(T) onChanged) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        border: Border.all(color: SdColors.border),
        borderRadius: BorderRadius.circular(99),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          borderRadius: BorderRadius.circular(12),
          style: const TextStyle(fontFamily: 'Manrope', fontSize: 13.5, fontWeight: FontWeight.w600, color: SdColors.text),
          items: [for (final e in items.entries) DropdownMenuItem(value: e.key, child: Text('$label: ${e.value}'))],
          onChanged: (v) => v == null ? null : setState(() => onChanged(v)),
        ),
      ),
    );
    return Wrap(
      spacing: 10,
      runSpacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 260,
          child: TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(hintText: 'Search ID, name, phone', prefixIcon: Icon(Icons.search, size: 20)),
          ),
        ),
        drop<String>('Status', _status, {
          'active': 'in progress',
          'attention': 'needs attention',
          'all': 'all',
          for (final s in orderStatuses) s: statusLabel(s),
        }, (v) => _status = v),
        drop<String>('Speed', _speed, {'all': 'all', 'express': 'Express', 'standard': 'Standard'}, (v) => _speed = v),
        FilterChip(
          label: const Text('Today'),
          selected: _todayOnly,
          onSelected: (v) => setState(() => _todayOnly = v),
          selectedColor: SdColors.teal,
          checkmarkColor: Colors.white,
          labelStyle: TextStyle(color: _todayOnly ? Colors.white : SdColors.text, fontWeight: FontWeight.w700),
          shape: const StadiumBorder(side: BorderSide(color: SdColors.border)),
        ),
      ],
    );
  }

  Widget _table(List<AdminOrder> list, bool wide) {
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _filters(),
          const SizedBox(height: 12),
          if (list.isEmpty)
            const EmptyNote('No orders match these filters.')
          else ...[
            const _OrderRow.header(),
            for (final o in list) _OrderRow(o, selected: o.id == _selected, onTap: () => setState(() => _selected = o.id)),
          ],
        ],
      ),
    );
  }
}

class _OrdersData {
  _OrdersData(this.orders, this.vendors);
  final List<AdminOrder> orders;
  final List<Vendor> vendors;
}

class _OrderRow extends StatelessWidget {
  const _OrderRow(this.o, {required this.selected, required this.onTap});
  const _OrderRow.header() : o = null, selected = false, onTap = null;
  final AdminOrder? o;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    const h = TextStyle(fontSize: 11.5, letterSpacing: 0.6, fontWeight: FontWeight.w700, color: SdColors.muted);
    const t = TextStyle(fontSize: 14, color: SdColors.text);
    final o = this.o;
    Widget cell(int flex, Widget child) => Expanded(
      flex: flex,
      child: Padding(padding: const EdgeInsets.only(right: 8), child: child),
    );
    final row = Row(
      children: [
        SizedBox(
          width: 96,
          child: o == null
              ? const Text('ORDER', style: h)
              : Row(
                  children: [
                    Flexible(
                      child: Text(
                        o.id,
                        style: t.copyWith(fontWeight: FontWeight.w700),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (o.express) ...[const SizedBox(width: 4), const Icon(Icons.bolt, size: 16, color: SdColors.leaf)],
                  ],
                ),
        ),
        cell(4, o == null ? const Text('CUSTOMER', style: h) : Text(o.customerName ?? '—', style: t, overflow: TextOverflow.ellipsis)),
        cell(
          4,
          o == null
              ? const Text('LAUNDRY', style: h)
              : Text(
                  o.laundryName ?? '—',
                  style: t.copyWith(color: o.laundryName == null ? SdColors.faint : null),
                  overflow: TextOverflow.ellipsis,
                ),
        ),
        cell(2, o == null ? const Text('PCS', style: h) : Text('${o.pieces}', style: t)),
        cell(3, o == null ? const Text('AMOUNT', style: h) : Text(rupees(o.total), style: t)),
        cell(
          3,
          o == null
              ? const Text('PLACED', style: h)
              : Text(
                  when(o.createdAt).replaceFirst('Today, ', ''),
                  style: t.copyWith(color: SdColors.muted, fontSize: 13),
                  overflow: TextOverflow.ellipsis,
                ),
        ),
        cell(
          4,
          o == null
              ? const Text('STATUS', style: h)
              : Align(
                  alignment: Alignment.centerLeft,
                  child: o.needsAttention != null
                      ? Pill.danger(o.alertTitle!)
                      : o.countMismatch && o.active
                      ? Pill.warn('Count mismatch')
                      : Pill.status(o.status),
                ),
        ),
      ],
    );
    return Material(
      color: selected ? SdColors.aquaSoft : Colors.transparent,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: SdColors.border)),
          ),
          child: row,
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ detail

class OrderDetailPanel extends StatefulWidget {
  const OrderDetailPanel({super.key, required this.orderId, required this.vendors, required this.onChanged, required this.onClose});
  final String orderId;
  final List<Vendor> vendors;
  final Future<void> Function() onChanged;
  final VoidCallback onClose;

  @override
  State<OrderDetailPanel> createState() => _OrderDetailPanelState();
}

class _OrderDetailPanelState extends State<OrderDetailPanel> {
  final _key = GlobalKey<AsyncViewState<OrderDetail>>();
  bool _busy = false;

  Future<void> _act(Future<Object?> Function() call, String done) async {
    setState(() => _busy = true);
    final r = await runAction(context, call, success: done);
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) {
      await _key.currentState?.reload(quiet: true);
      await widget.onChanged();
    }
  }

  Future<void> _assign(AdminOrder o) async {
    final approved = widget.vendors;
    if (approved.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No approved laundry to assign.')));
      return;
    }
    final picked = await showDialog<Vendor>(
      context: context,
      builder: (c) => SimpleDialog(
        title: Text('Assign ${o.id} to', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 19)),
        children: [
          for (final v in approved)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(c, v),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(v.shopName, style: const TextStyle(fontWeight: FontWeight.w700)),
                        Text('${v.area} · ${phone(v.phone)}', style: const TextStyle(color: SdColors.muted, fontSize: 13)),
                      ],
                    ),
                  ),
                  v.punchedIn ? Pill.ok('Online') : Pill.grey('Offline'),
                ],
              ),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final ok = await confirm(
      context,
      title: 'Assign to ${picked.shopName}?',
      body: picked.autoAccept
          ? 'This laundry auto-accepts, so a pickup ride is booked right away.'
          : 'The laundry has to accept it in the app.',
      ok: 'Assign',
    );
    if (ok) await _act(() => context.api.assign(o.id, picked.id), 'Assigned to ${picked.shopName}');
  }

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: AsyncView<OrderDetail>(key: _key, load: () => context.api.order(widget.orderId), builder: (context, d, _) => _body(d)),
    );
  }

  Widget _body(OrderDetail d) {
    final o = d.order;
    final vendor = widget.vendors.where((v) => v.id == o.vendorId).firstOrNull;
    final attention = o.needsAttention;
    final rideLeg = attention != null && attention.startsWith('ride_booking_failed')
        ? (attention.contains('(return)') ? 'return' : 'pickup')
        : null;

    final actions = <Widget>[
      if (o.status == 'awaitingLaundry')
        FilledButton.icon(
          onPressed: _busy ? null : () => _assign(o),
          icon: const Icon(Icons.storefront, size: 18),
          label: const Text('Assign laundry'),
        ),
      if (rideLeg != null)
        FilledButton.icon(
          onPressed: _busy ? null : () => _act(() => context.api.rebook(o.id, rideLeg), 'New $rideLeg ride requested'),
          icon: const Icon(Icons.two_wheeler, size: 18),
          label: Text('Rebook $rideLeg ride'),
        ),
      if (o.status == 'riderToPickup')
        OutlinedButton(onPressed: _busy ? null : () => _rider(o, 'pickedUp', 'picked up'), child: const Text('Mark picked up')),
      if (o.status == 'packed')
        OutlinedButton(
          onPressed: _busy ? null : () => _rider(o, 'outForDelivery', 'out for delivery'),
          child: const Text('Mark out for delivery'),
        ),
      if (o.status == 'packed' || o.status == 'outForDelivery')
        OutlinedButton(onPressed: _busy ? null : () => _rider(o, 'delivered', 'delivered'), child: const Text('Mark delivered')),
      if (o.active && o.status != 'awaitingLaundry')
        TextButton(
          onPressed: _busy
              ? null
              : () async {
                  if (await confirm(
                    context,
                    title: 'Move ${o.id} to the next step?',
                    body: 'For testing with the mock delivery provider. Real orders move on by themselves when the rider or laundry updates them.',
                    ok: 'Next step',
                  )) {
                    if (mounted) await _act(() => context.api.advance(o.id), 'Moved to the next step');
                  }
                },
          child: const Text('Next step (testing)'),
        ),
    ];

    final custPieces = o.pieces;
    final labPieces = o.laundryPieces;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                o.id,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: SdColors.night),
              ),
            ),
            if (o.express) Pill.express() else Pill.grey('Standard'),
            const SizedBox(width: 8),
            Pill.status(o.status),
            IconButton(
              tooltip: 'Close',
              onPressed: widget.onClose,
              icon: const Icon(Icons.close, color: SdColors.muted),
            ),
          ],
        ),
        if (attention != null || o.countMismatch || o.hasIssue) ...[
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: attention != null ? SdColors.dangerSoft : SdColors.warnSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (attention != null)
                  Text(
                    _attentionText(attention),
                    style: const TextStyle(color: SdColors.danger, fontWeight: FontWeight.w700),
                  ),
                if (o.countMismatch)
                  Text(
                    'Count mismatch: customer said $custPieces, laundry counted ${labPieces ?? '?'}. The price does not change.',
                    style: const TextStyle(color: SdColors.warn, fontWeight: FontWeight.w700),
                  ),
                if (o.hasIssue)
                  const Text(
                    'The customer reported an issue (see tickets below).',
                    style: TextStyle(color: SdColors.warn, fontWeight: FontWeight.w700),
                  ),
              ],
            ),
          ),
        ],
        if (actions.isNotEmpty) ...[const SizedBox(height: 14), Wrap(spacing: 8, runSpacing: 8, children: actions)],
        const SectionLabel('Customer'),
        KV('Name', o.customerName),
        KV('Phone', phone(o.customerPhone)),
        KV('Address', o.addressLine.isEmpty ? null : o.addressLine),
        if ((o.address['landmark'] as String?)?.isNotEmpty ?? false) KV('Landmark', o.address['landmark'] as String),
        if (o.riderNote != null && o.riderNote!.isNotEmpty) KV('Note for rider', o.riderNote),
        const SectionLabel('Order'),
        KV('Placed', when(o.createdAt)),
        KV('Pickup', o.slotLabel),
        KV('Promised by', when(o.promisedBy)),
        KV('Laundry', o.laundryName == null ? 'Not assigned' : '${o.laundryName}${vendor == null ? '' : ' · ${phone(vendor.phone)}'}'),
        if (o.rider != null)
          KV(
            'Rider',
            [
              o.rider!['name'],
              o.rider!['phone'] == null ? null : phone('${o.rider!['phone']}'),
              o.rider!['provider'],
            ].whereType<String>().join(' · '),
          ),
        KV('Pickup code', o.pickupCode),
        if (o.rating != null) KV('Rating', '${'★' * o.rating!}${'☆' * (5 - o.rating!)}'),
        const SectionLabel('Items'),
        _ItemsTable(o),
        const SectionLabel('Bill'),
        for (final l in o.billLines)
          KV(
            '${l['label']}',
            l['amount'] == null
                ? (l['note'] as String? ?? '—')
                : '${rupees(l['amount'] as num)}${l['note'] == null ? '' : ' · ${l['note']}'}',
            labelWidth: 220,
          ),
        KV('Total paid', '${rupees(o.total)}${o.paymentMethod == null ? '' : ' · ${o.paymentMethod}'}', labelWidth: 220),
        if (o.vendorPayout != null) KV('Laundry gets', rupees(o.vendorPayout), labelWidth: 220),
        if (o.invoiceNo != null) KV('Invoice', o.invoiceNo, labelWidth: 220),
        const SectionLabel('Proof photos'),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final (i, p) in o.customerPhotos.indexed) PhotoThumb(p, label: 'Customer ${i + 1}'),
            if (o.receivePhoto != null) PhotoThumb(o.receivePhoto, label: 'At laundry'),
            if (o.packingPhoto != null) PhotoThumb(o.packingPhoto, label: 'Packed${o.packedCount == null ? '' : ' · ${o.packedCount}'}'),
            for (final f in o.flags) PhotoThumb(f['photo'] as String?, label: '${f['type'] ?? 'Flag'}: ${f['item'] ?? ''}'),
            if (o.customerPhotos.isEmpty && o.receivePhoto == null && o.packingPhoto == null && o.flags.isEmpty)
              const Text('No photos yet', style: TextStyle(color: SdColors.muted)),
          ],
        ),
        const SectionLabel('Timeline'),
        for (final e in (o.timestamps.entries.toList()..sort((a, b) => a.value.compareTo(b.value))))
          KV(e.key == 'placed' ? 'Placed' : statusLabel(e.key), when(e.value), labelWidth: 160),
        if (d.payments.isNotEmpty || d.deliveries.isNotEmpty) ...[
          const SectionLabel('Payments & rides'),
          for (final p in d.payments)
            KV(
              'Payment',
              '${rupees(p['amount'] as num?)} · ${p['method'] ?? p['provider']} · ${p['status']}${p['error'] == null ? '' : ' · ${p['error']}'}',
            ),
          for (final r in d.deliveries)
            KV(
              '${r['leg'] == 'return' ? 'Return' : 'Pickup'} ride',
              '${r['provider']} · ${r['status']}${r['booking_id'] == null ? '' : ' · ${r['booking_id']}'}${(r['data'] as Map?)?['fare'] == null ? '' : ' · ₹${(r['data'] as Map)['fare']}'}',
            ),
        ],
        if (d.tickets.isNotEmpty) ...[
          const SectionLabel('Tickets'),
          for (final t in d.tickets)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  t.open ? Pill.warn('Open') : Pill.grey('Closed'),
                  const SizedBox(width: 10),
                  Expanded(child: Text('${t.typeLabel}${t.items.isEmpty ? '' : ' (${t.items.join(', ')})'}: ${t.description ?? ''}')),
                ],
              ),
            ),
        ],
        if (d.rawStatus != null && d.rawStatus != o.status) KV('Raw status', d.rawStatus),
      ],
    );
  }

  Future<void> _rider(AdminOrder o, String status, String label) async {
    if (await confirm(
      context,
      title: 'Mark ${o.id} as $label?',
      body: 'Use this when the delivery app did not update the order by itself.',
      ok: 'Mark $label',
    )) {
      if (mounted) await _act(() => context.api.riderStatus(o.id, status), 'Marked $label');
    }
  }

  String _attentionText(String a) {
    if (a.startsWith('no_laundry')) return 'No laundry was free for this order. Call the laundries, then assign one here.';
    if (a.startsWith('ride_booking_failed')) return 'Rider booking failed: ${a.replaceFirst(RegExp(r'^ride_booking_failed\s*'), '')}';
    return a;
  }
}

class _ItemsTable extends StatelessWidget {
  const _ItemsTable(this.o);
  final AdminOrder o;

  @override
  Widget build(BuildContext context) {
    const h = TextStyle(fontSize: 11.5, letterSpacing: 0.6, fontWeight: FontWeight.w700, color: SdColors.muted);
    Widget row(List<Widget> c) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Expanded(flex: 5, child: c[0]),
          Expanded(flex: 2, child: c[1]),
          Expanded(flex: 2, child: c[2]),
          Expanded(flex: 2, child: c[3]),
        ],
      ),
    );
    return Column(
      children: [
        row(const [Text('ITEM', style: h), Text('RATE', style: h), Text('CUSTOMER', style: h), Text('LAUNDRY', style: h)]),
        for (final l in o.lines)
          row([
            Text('${l['name']}'),
            Text(rupees(l['rate'] as num?)),
            Text('${l['count']}'),
            Text(
              l['laundryCount'] == null ? '—' : '${l['laundryCount']}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: l['laundryCount'] != null && l['laundryCount'] != l['count'] ? SdColors.danger : SdColors.text,
              ),
            ),
          ]),
      ],
    );
  }
}
