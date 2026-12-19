import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../models/photo.dart';
import '../../models/vendor.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/photos.dart';

/// 15 · Report a problem. Creates a ticket in the admin panel.
/// [vendor] true = the vendor reports on an order (V · Orders history).
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.order, this.vendor = false});
  final Order order;
  final bool vendor;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  static const customerIssueTypes = [
    'Clothes missing',
    'Damaged',
    'Stain not removed',
    'Wrong item',
    'Vendor problem',
    'Delivery problem',
    'Late',
    'Other',
  ];
  List<String> get _types => widget.vendor ? vendorIssueTypes : customerIssueTypes;
  bool get _askItems =>
      !widget.vendor || _type == 'Clothes missing' || _type == 'Customer issue';
  String? _type;
  final Set<String> _items = {};
  final List<PhotoRef> _photos = [];
  final _desc = TextEditingController();

  @override
  void dispose() {
    _desc.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final api = context.read<Session>().api;
    final up = <PhotoRef>[];
    for (final p in _photos) {
      up.add(await api.uploadPhoto(p, purpose: 'ticket'));
    }
    final desc = [
      if (_items.isNotEmpty) 'Items: ${_items.join(', ')}.',
      _desc.text.trim(),
    ].join(' ');
    if (widget.vendor) {
      await api.reportVendorIssue(widget.order.id, type: _type!, description: desc, photos: up);
    } else {
      await api.reportProblem(widget.order.id,
          type: _type!, items: _items.toList(), photos: up, description: _desc.text.trim());
    }
    if (!mounted) return;
    toast(context, 'Sent. Our team replies on WhatsApp within 2 hours.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final o = widget.order;
    return Scaffold(
      appBar: AppBar(title: const Text('Report a problem')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
        SdCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Tracking ID ${o.trackingId}', style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(widget.vendor
                    ? '${o.pieces} pieces · ${o.customerName ?? 'Customer'}'
                    : '${o.pieces} items · ${o.laundryName ?? ''}',
                style: const TextStyle(color: SdColors.muted)),
          ]),
        ),
        const SectionTitle('What went wrong?'),
        PillChoice<String>(
          options: _types,
          isSelected: (t) => t == _type,
          onTap: (t) => setState(() => _type = t),
          label: (t) => t,
        ),
        if (_askItems) ...[
          SectionTitle(widget.vendor ? 'Which items? (optional)' : 'Which items?'),
          PillChoice<String>(
            options: o.lines.map((l) => l.name).toList(),
            isSelected: _items.contains,
            onTap: (t) => setState(() => _items.contains(t) ? _items.remove(t) : _items.add(t)),
            label: (t) => t,
          ),
        ],
        const SectionTitle('Photos (up to 4)'),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final p in _photos) PhotoThumb(p, height: 76, width: 76),
          if (_photos.length < 4)
            InkWell(
              onTap: () async {
                final p = await pickPhoto(context);
                if (p != null) setState(() => _photos.add(p));
              },
              child: Container(
                width: 76,
                height: 76,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: SdColors.border),
                ),
                child: const Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(Icons.add_a_photo_outlined, color: SdColors.teal),
                  Text('Add', style: TextStyle(fontSize: 12, color: SdColors.teal)),
                ]),
              ),
            ),
        ]),
        const FieldLabel('Describe it'),
        TextField(controller: _desc, maxLines: 4, onChanged: (_) => setState(() {})),
        const SizedBox(height: 12),
        Text(
          widget.vendor
              ? 'Your Swoopdry manager sees this with the order photos and replies on WhatsApp.'
              : 'You can report up to 48 hours after delivery. Our team replies on WhatsApp within 2 hours.',
          style: TextStyle(color: SdColors.muted, fontSize: 13),
        ),
      ]),
      bottomNavigationBar: BottomActions(children: [
        BusyButton(
          label: 'Send to support',
          onPressed: _type == null || _desc.text.trim().isEmpty ? null : _send,
        ),
      ]),
    );
  }
}
