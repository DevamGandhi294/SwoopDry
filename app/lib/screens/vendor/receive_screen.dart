import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../models/photo.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/photos.dart';

/// V6 · Receive & verify. The laundry counts each type against the
/// customer's count. A mismatch is reported with a photo; admin resolves it
/// and the customer's price never changes.
class ReceiveScreen extends StatefulWidget {
  const ReceiveScreen({super.key, required this.order});
  final Order order;

  @override
  State<ReceiveScreen> createState() => _ReceiveScreenState();
}

class _ReceiveScreenState extends State<ReceiveScreen> {
  late final Map<String, int> _counts = {for (final l in widget.order.lines) l.itemId: 0};
  PhotoRef? _opened;
  bool _labelOk = false;

  Order get o => widget.order;
  int get _mine => _counts.values.fold(0, (a, b) => a + b);
  bool get _matches => o.lines.every((l) => _counts[l.itemId] == l.count);

  Future<void> _scanLabel() async {
    // Customer writes the Tracking ID on the bag; no QR in phase 1.
    final ctrl = TextEditingController();
    final id = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Tracking ID on the bag'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(hintText: 'SD-24817'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, ctrl.text.trim().toUpperCase()), child: const Text('Check')),
        ],
      ),
    );
    if (id == null || !mounted) return;
    final ok = id == o.id || id == o.id.replaceAll('SD-', '');
    setState(() => _labelOk = ok);
    toast(context, ok ? 'Tracking ID matches ${o.id}' : 'This bag is not ${o.id}. Check with the rider.');
  }

  Future<void> _confirm({String? note}) async {
    final api = context.read<Session>().api;
    final photo = await api.uploadPhoto(_opened!, purpose: 'vendor_received');
    await api.receiveOrder(o.id, counts: _counts, openedPhoto: photo, mismatchNote: note);
    if (!mounted) return;
    toast(context, note == null ? 'Received. Start washing when ready.' : 'Reported. Our team will sort it out.');
    Navigator.pop(context);
  }

  Future<void> _report() async {
    final ctrl = TextEditingController();
    final note = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Report count mismatch'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Customer counted ${o.pieces}, you counted $_mine. Both counts and photos are kept.'),
          const SizedBox(height: 12),
          TextField(controller: ctrl, maxLines: 3, decoration: const InputDecoration(hintText: 'What is different?')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Report')),
        ],
      ),
    );
    if (note == null || !mounted) return;
    await _confirm(note: note.isEmpty ? 'Count mismatch' : note);
  }

  @override
  Widget build(BuildContext context) {
    const head = TextStyle(color: SdColors.muted, fontSize: 11.5, fontWeight: FontWeight.w700, letterSpacing: 0.6);
    return Scaffold(
      appBar: AppBar(title: Text('Receive · ${o.trackingId}')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        OutlinedButton.icon(
          onPressed: _scanLabel,
          icon: Icon(_labelOk ? Icons.check_circle : Icons.tag),
          label: Text(_labelOk ? 'Tracking ID checked' : 'Check Tracking ID on the bag'),
        ),
        const SizedBox(height: 14),
        SdCard(
          child: Column(children: [
            const Row(children: [
              Expanded(child: Text('ITEM', style: head)),
              SizedBox(width: 50, child: Text('CUST.', style: head, textAlign: TextAlign.center)),
              SizedBox(width: 110, child: Text('YOU COUNT', style: head, textAlign: TextAlign.center)),
            ]),
            const SizedBox(height: 6),
            for (final l in o.lines)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Expanded(child: Text(l.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                  SizedBox(
                      width: 50,
                      child: Text('${l.count}',
                          textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700))),
                  SizedBox(
                    width: 110,
                    child: Counter(
                        value: _counts[l.itemId]!,
                        onChanged: (v) => setState(() => _counts[l.itemId] = v)),
                  ),
                ]),
              ),
            const Divider(),
            const SizedBox(height: 6),
            Row(children: [
              const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.w800))),
              Text('$_mine / ${o.pieces}', style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(width: 10),
              _matches ? Badge2('match') : Badge2.warn('not matching'),
            ]),
          ]),
        ),
        const SectionTitle('Opened box photo'),
        PhotoSlot(
          title: 'Opened box',
          hint: 'All clothes visible, required',
          photo: _opened,
          compact: true,
          onChanged: (p) => setState(() => _opened = p),
        ),
        const SectionTitle("Customer's 2 photos"),
        Row(children: [
          for (var i = 0; i < o.customerPhotos.length && i < 2; i++) ...[
            if (i > 0) const SizedBox(width: 10),
            Expanded(
                child: PhotoThumb(o.customerPhotos[i], height: 100, label: i == 0 ? 'All clothes' : 'Packed box')),
          ],
        ]),
        if (o.riderNote != null) ...[
          const SizedBox(height: 12),
          Text('Customer note: ${o.riderNote}', style: const TextStyle(color: SdColors.muted)),
        ],
      ]),
      bottomNavigationBar: BottomActions(children: [
        BusyButton(
          label: 'Confirm received',
          onPressed: _matches && _opened != null ? () => _confirm() : null,
        ),
        TextButton(
          onPressed: _opened == null || _matches ? null : _report,
          style: TextButton.styleFrom(foregroundColor: SdColors.warn),
          child: const Text("Count doesn't match: report"),
        ),
      ]),
    );
  }
}
