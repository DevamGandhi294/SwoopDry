import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/session.dart';
import '../theme/colors.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'shell.dart';

const _tabs = {'pending': 'Waiting approval', 'approved': 'Live', 'rejected': 'Rejected', 'draft': 'Not submitted'};
const _dayNames = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class LaundriesScreen extends StatefulWidget {
  const LaundriesScreen({super.key, required this.nav, this.focusVendorId});
  final AdminNav nav;
  final String? focusVendorId;

  @override
  State<LaundriesScreen> createState() => _LaundriesScreenState();
}

class _LaundriesScreenState extends State<LaundriesScreen> {
  String? _tab;
  late String? _selected = widget.focusVendorId;
  bool _busy = false;
  final _key = GlobalKey<AsyncViewState<List<Vendor>>>();

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Vendor>>(
      key: _key,
      load: () => context.api.vendors(),
      builder: (context, all, reload) {
        final counts = {for (final t in _tabs.keys) t: all.where((v) => v.status == t).length};
        final focus = all.where((v) => v.id == _selected).firstOrNull;
        final tab = _tab ?? focus?.status ?? (counts['pending']! > 0 ? 'pending' : 'approved');
        final list = all.where((v) => v.status == tab).toList();
        final sel = focus ?? (list.isEmpty ? null : list.first);
        final wide = MediaQuery.sizeOf(context).width >= 1180;

        final listPanel = Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final t in _tabs.keys)
                    if (t != 'draft' || counts[t]! > 0)
                      ChoiceChip(
                        label: Text('${_tabs[t]} ${counts[t]}'),
                        selected: tab == t,
                        showCheckmark: false,
                        selectedColor: SdColors.teal,
                        labelStyle: TextStyle(color: tab == t ? Colors.white : SdColors.text, fontWeight: FontWeight.w700),
                        shape: const StadiumBorder(side: BorderSide(color: SdColors.border)),
                        onSelected: (_) => setState(() {
                          _tab = t;
                          _selected = null;
                        }),
                      ),
                ],
              ),
              const SizedBox(height: 12),
              if (list.isEmpty) EmptyNote(tab == 'pending' ? 'No laundry is waiting for approval.' : 'None here.'),
              for (final v in list) _VendorTile(v, selected: v.id == sel?.id, onTap: () => setState(() => _selected = v.id)),
            ],
          ),
        );
        final detail = sel == null ? null : _detail(sel, reload);

        return PageScroll(
          children: [
            PageHeader(
              'Laundries',
              subtitle: 'Approve new partners and check live ones',
              actions: [OutlinedButton.icon(onPressed: reload, icon: const Icon(Icons.refresh, size: 18), label: const Text('Refresh'))],
            ),
            if (wide)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 380, child: listPanel),
                  const SizedBox(width: 18),
                  Expanded(child: detail ?? const SizedBox()),
                ],
              )
            else ...[
              listPanel,
              if (detail != null) ...[const SizedBox(height: 18), detail],
            ],
          ],
        );
      },
    );
  }

  Future<void> _approve(Vendor v, Future<void> Function() reload) async {
    double? lat = v.lat, lng = v.lng;
    if (lat == null || lng == null) {
      final r = await askText(
        context,
        title: 'Shop location needed',
        hint: 'lat, lng (for example 19.1176, 72.9060)',
        ok: 'Use this location',
      );
      if (r == null) return;
      final parts = r.split(',').map((s) => double.tryParse(s.trim())).toList();
      if (parts.length != 2 || parts.contains(null)) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Write it as: lat, lng')));
        return;
      }
      lat = parts[0];
      lng = parts[1];
    } else {
      if (!mounted) return;
      final ok = await confirm(
        context,
        title: 'Approve ${v.shopName}?',
        body: 'The laundry goes live. It gets orders when it is punched in, open, and under its daily capacity.',
        ok: 'Approve & go live',
      );
      if (!ok) return;
    }
    if (!mounted) return;
    setState(() => _busy = true);
    final r = await runAction(
      context,
      () => context.api.approve(v.id, lat: v.lat == null ? lat : null, lng: v.lng == null ? lng : null),
      success: '${v.shopName} is live',
    );
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r != null) _tab = 'approved';
    });
    if (r != null) await reload();
  }

  Future<void> _reject(Vendor v, Future<void> Function() reload) async {
    final reason = await askText(
      context,
      title: 'Reject ${v.shopName}?',
      hint: 'Reason the laundry will see, e.g. "Outside our area for now"',
      ok: 'Reject',
      initial: v.rejectReason ?? '',
    );
    if (reason == null || !mounted) return;
    setState(() => _busy = true);
    final r = await runAction(context, () => context.api.reject(v.id, reason), success: '${v.shopName} rejected');
    if (!mounted) return;
    setState(() => _busy = false);
    if (r != null) await reload();
  }

  Widget _detail(Vendor v, Future<void> Function() reload) {
    final hours = [
      for (var d = 1; d <= 7; d++)
        '${_dayNames[d - 1]}: ${v.hoursFor(d) == null ? 'Closed' : '${hhmm(v.hoursFor(d)!['open'] as String?)} – ${hhmm(v.hoursFor(d)!['close'] as String?)}'}',
    ];
    final payout = [
      if (v.upiId != null) 'UPI ${v.upiId}',
      if (v.accountNumber != null)
        'A/c ${v.accountNumber}${v.ifsc == null ? '' : ' · ${v.ifsc}'}${v.accountHolder == null ? '' : ' · ${v.accountHolder}'}',
    ];
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  v.shopName,
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: SdColors.night),
                ),
              ),
              _statusPill(v),
            ],
          ),
          const SizedBox(height: 4),
          Text([v.ownerName, phone(v.phone)].whereType<String>().join(' · '), style: const TextStyle(color: SdColors.muted)),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (v.status != 'approved')
                FilledButton.icon(
                  onPressed: _busy ? null : () => _approve(v, reload),
                  icon: const Icon(Icons.check, size: 18),
                  label: const Text('Approve & go live'),
                ),
              if (v.status != 'rejected')
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: SdColors.danger,
                    side: const BorderSide(color: SdColors.dangerSoft, width: 1.2),
                  ),
                  onPressed: _busy ? null : () => _reject(v, reload),
                  child: Text(v.status == 'approved' ? 'Remove from live' : 'Reject'),
                ),
            ],
          ),
          if (v.status == 'rejected' && v.rejectReason != null) ...[
            const SizedBox(height: 12),
            Text('Reject reason: ${v.rejectReason}', style: const TextStyle(color: SdColors.danger)),
          ],
          const SectionLabel('Shop'),
          KV('Address', v.address),
          KV('Location', v.lat == null ? 'Not set (needed to get orders)' : '${v.lat!.toStringAsFixed(5)}, ${v.lng!.toStringAsFixed(5)}'),
          KV('Services', v.services.isEmpty ? null : v.services.join(', ')),
          KV('Submitted', when(v.submittedAt)),
          const SectionLabel('Operations'),
          KV('Right now', v.punchedIn ? 'Punched in (online)' : 'Punched out (offline)'),
          KV('Capacity today', '${v.capacityPieces} pieces'),
          KV('Express', v.express ? '${v.expressSlots} per day' : 'Off'),
          KV('Auto-accept', v.autoAccept ? 'On' : 'Off (accepts by hand)'),
          KV('Radius', '${v.radiusKm.toStringAsFixed(v.radiusKm % 1 == 0 ? 0 : 1)} km'),
          KV('Hours', hours.join('\n')),
          const SectionLabel('Payout'),
          KV('Account', payout.isEmpty ? 'Not added yet' : payout.join('\n')),
          if (v.rateCard.isNotEmpty) ...[
            const SectionLabel('Laundry\'s own rates'),
            for (final e in v.rateCard.entries) KV(e.key, '₹${e.value}'),
          ],
          if (v.docPhotos.isNotEmpty) ...[
            const SectionLabel('Documents & photos'),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: [for (final d in v.docPhotos) PhotoThumb(d.value, size: 110, label: _docLabel(d.key))],
            ),
          ],
        ],
      ),
    );
  }

  static String _docLabel(String k) => switch (k) {
    'shopPhoto' => 'Shop photo',
    'machinesPhoto' => 'Machines',
    'ownerId' => 'Owner ID',
    'licence' => 'Licence',
    'gst' => 'GST',
    _ => k,
  };
}

Widget _statusPill(Vendor v) => switch (v.status) {
  'approved' => v.punchedIn ? Pill.ok('Live · online') : Pill.grey('Live · offline'),
  'pending' => Pill.warn('Waiting approval'),
  'rejected' => Pill.danger('Rejected'),
  _ => Pill.grey('Not submitted'),
};

class _VendorTile extends StatelessWidget {
  const _VendorTile(this.v, {required this.selected, required this.onTap});
  final Vendor v;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: selected ? SdColors.teal : SdColors.border, width: selected ? 1.5 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: SdColors.aquaSoft, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.storefront_outlined, color: SdColors.teal, size: 20),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        v.shopName,
                        style: const TextStyle(fontWeight: FontWeight.w700, color: SdColors.night),
                      ),
                      Text(
                        '${v.area.isEmpty ? 'No area' : v.area} · ${ago(v.submittedAt)}',
                        style: const TextStyle(color: SdColors.muted, fontSize: 13),
                      ),
                    ],
                  ),
                ),
                if (v.status == 'approved') (v.punchedIn ? Pill.ok('Online') : Pill.grey('Offline')),
                if (v.status == 'pending' && v.lat == null) Pill.warn('No location'),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
