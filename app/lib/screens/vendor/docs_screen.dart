import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/photo.dart';
import '../../models/vendor.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/photos.dart';

/// Optional after sign-up: documents and payout account. Sending them early
/// speeds up approval; payouts need a bank account or UPI ID.
class VendorDocsScreen extends StatefulWidget {
  const VendorDocsScreen({super.key, required this.vendor});
  final VendorProfile vendor;

  @override
  State<VendorDocsScreen> createState() => _VendorDocsScreenState();
}

class _VendorDocsScreenState extends State<VendorDocsScreen> {
  late final VendorProfile v = widget.vendor;
  late final VendorDocs _docs = VendorDocs()
    ..shopPhoto = v.docs.shopPhoto
    ..machinesPhoto = v.docs.machinesPhoto
    ..ownerId = v.docs.ownerId
    ..licence = v.docs.licence
    ..gst = v.docs.gst;
  late final _holder = TextEditingController(text: v.accountHolder);
  late final _acct = TextEditingController(text: v.accountNumber);
  late final _ifsc = TextEditingController(text: v.ifsc);
  late final _upi = TextEditingController(text: v.upiId);

  static final _ifscRe = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');
  static final _upiRe = RegExp(r'^[\w.\-]{2,}@[a-zA-Z]{2,}$');

  @override
  void initState() {
    super.initState();
    for (final c in [_holder, _acct, _ifsc, _upi]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_holder, _acct, _ifsc, _upi]) {
      c.dispose();
    }
    super.dispose();
  }

  String? get _problem {
    final ifsc = _ifsc.text.trim().toUpperCase();
    if (ifsc.isNotEmpty && !_ifscRe.hasMatch(ifsc)) return 'IFSC looks like HDFC0001234';
    final upi = _upi.text.trim();
    if (upi.isNotEmpty && !_upiRe.hasMatch(upi)) return 'UPI ID looks like name@bank';
    return null;
  }

  Future<void> _save() async {
    final s = context.read<Session>();
    final api = s.api;
    Future<PhotoRef?> up(PhotoRef? p, String purpose) async =>
        p == null || p.url != null ? p : await api.uploadPhoto(p, purpose: purpose);
    _docs
      ..shopPhoto = await up(_docs.shopPhoto, 'vendor_shop')
      ..machinesPhoto = await up(_docs.machinesPhoto, 'vendor_machines')
      ..ownerId = await up(_docs.ownerId, 'vendor_owner_id')
      ..licence = await up(_docs.licence, 'vendor_licence')
      ..gst = await up(_docs.gst, 'vendor_gst');
    String? blank(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();
    final saved = await api.submitVendorApplication(VendorProfile(
      shopName: v.shopName,
      ownerName: v.ownerName,
      address: v.address,
      lat: v.lat,
      lng: v.lng,
      services: v.services,
      status: v.status,
      settings: v.settings,
      docs: _docs,
      accountHolder: blank(_holder),
      accountNumber: blank(_acct),
      ifsc: blank(_ifsc)?.toUpperCase(),
      upiId: blank(_upi),
    ));
    if (!mounted) return;
    s.setVendor(saved);
    toast(context, 'Saved. Thanks!');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Documents & bank')),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        const Text(
          'All optional for now. Sending them early speeds up approval, and payouts '
          'need a bank account or UPI ID.',
          style: TextStyle(color: SdColors.muted, height: 1.4),
        ),
        const SizedBox(height: 14),
        ListCard(children: [
          DocRow(
              title: 'Shop photo (outside)',
              hint: 'Name board visible',
              photo: _docs.shopPhoto,
              onChanged: (p) => setState(() => _docs.shopPhoto = p)),
          DocRow(
              title: 'Machines photo',
              hint: 'Washers, dryers, iron tables',
              photo: _docs.machinesPhoto,
              onChanged: (p) => setState(() => _docs.machinesPhoto = p)),
          DocRow(
              title: 'Owner ID',
              hint: 'Aadhaar or PAN',
              photo: _docs.ownerId,
              onChanged: (p) => setState(() => _docs.ownerId = p)),
          DocRow(
              title: 'Shop licence / Udyam',
              hint: 'Shop & Establishment or Udyam',
              photo: _docs.licence,
              onChanged: (p) => setState(() => _docs.licence = p)),
          DocRow(
              title: 'GST certificate',
              hint: 'If registered',
              photo: _docs.gst,
              onChanged: (p) => setState(() => _docs.gst = p)),
        ]),
        const SizedBox(height: 6),
        const Text('Files are stored privately. Only the Swoopdry team can see them.',
            style: TextStyle(color: SdColors.muted, fontSize: 12.5)),
        const SectionTitle('Payout account'),
        TextField(controller: _holder, decoration: const InputDecoration(hintText: 'Account holder name')),
        const SizedBox(height: 10),
        TextField(
            controller: _acct,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(hintText: 'Account number')),
        const SizedBox(height: 10),
        TextField(
            controller: _ifsc,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(hintText: 'IFSC')),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Center(child: Text('or', style: TextStyle(color: SdColors.muted))),
        ),
        TextField(controller: _upi, decoration: const InputDecoration(hintText: 'UPI ID for payouts')),
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(_problem!, style: const TextStyle(color: SdColors.danger)),
          ),
      ]),
      bottomNavigationBar: BottomActions(children: [
        BusyButton(label: 'Save', onPressed: _problem == null ? _save : null),
      ]),
    );
  }
}
