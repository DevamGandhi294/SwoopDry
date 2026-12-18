import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/photo.dart';
import '../../models/vendor.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/photos.dart';
import 'settings_form.dart';

/// V1–V2 (+ capacity step) · Partner sign-up in 3 steps.
/// Also used for "Edit my details" / "Fix and resubmit" ([existing]).
class VendorSignupScreen extends StatefulWidget {
  const VendorSignupScreen({super.key, this.existing});
  final VendorProfile? existing;

  @override
  State<VendorSignupScreen> createState() => _VendorSignupScreenState();
}

class _VendorSignupScreenState extends State<VendorSignupScreen> {
  late final Session _s = context.read<Session>();
  late final VendorProfile? _e = widget.existing;
  int _step = 0;
  late final _shop = TextEditingController(text: _e?.shopName);
  late final _owner = TextEditingController(text: _e?.ownerName ?? _s.user?.name);
  late final _address = TextEditingController(text: _e?.address);
  late final Set<String> _services = {...?_e?.services};
  bool _pinSet = false;
  late final VendorDocs _docs = _e?.docs ?? VendorDocs();
  late final _holder = TextEditingController(text: _e?.accountHolder);
  late final _acct = TextEditingController(text: _e?.accountNumber);
  late final _ifsc = TextEditingController(text: _e?.ifsc);
  late final _upi = TextEditingController(text: _e?.upiId);
  late final VendorSettings _settings = _e?.settings ?? VendorSettings();

  static final _ifscRe = RegExp(r'^[A-Z]{4}0[A-Z0-9]{6}$');
  static final _upiRe = RegExp(r'^[\w.\-]{2,}@[a-zA-Z]{2,}$');

  @override
  void initState() {
    super.initState();
    _pinSet = _e?.lat != null;
    for (final c in [_shop, _owner, _address, _holder, _acct, _ifsc, _upi]) {
      c.addListener(() => setState(() {}));
    }
  }

  bool get _step1Ok =>
      _shop.text.trim().isNotEmpty &&
      _owner.text.trim().isNotEmpty &&
      _address.text.trim().length > 8 &&
      _pinSet &&
      _services.isNotEmpty;

  bool get _bankOk {
    final bank = _holder.text.trim().isNotEmpty &&
        _acct.text.trim().length >= 9 &&
        _ifscRe.hasMatch(_ifsc.text.trim().toUpperCase());
    return bank || _upiRe.hasMatch(_upi.text.trim());
  }

  bool get _step2Ok => _docs.requiredDone && _bankOk;

  Future<void> _submit() async {
    final api = _s.api;
    Future<void> up(PhotoRef? Function() get, void Function(PhotoRef) set, String purpose) async {
      final p = get();
      if (p != null && p.url == null) set(await api.uploadPhoto(p, purpose: purpose));
    }

    await up(() => _docs.shopPhoto, (p) => _docs.shopPhoto = p, 'vendor_shop');
    await up(() => _docs.machinesPhoto, (p) => _docs.machinesPhoto = p, 'vendor_machines');
    await up(() => _docs.ownerId, (p) => _docs.ownerId = p, 'vendor_owner_id');
    await up(() => _docs.licence, (p) => _docs.licence = p, 'vendor_licence');
    await up(() => _docs.gst, (p) => _docs.gst = p, 'vendor_gst');

    final v = await api.submitVendorApplication(VendorProfile(
      shopName: _shop.text.trim(),
      ownerName: _owner.text.trim(),
      address: _address.text.trim(),
      // TODO(device): real pin from the map (geolocator / Google Maps).
      lat: 19.1197,
      lng: 72.9050,
      services: _services,
      status: VendorStatus.pending,
      settings: _settings,
      docs: _docs,
      accountHolder: _holder.text.trim(),
      accountNumber: _acct.text.trim(),
      ifsc: _ifsc.text.trim().toUpperCase(),
      upiId: _upi.text.trim(),
    ));
    if (!mounted) return;
    if (widget.existing != null) Navigator.pop(context);
    _s.setVendor(v);
  }

  @override
  Widget build(BuildContext context) {
    final titles = ['Your laundry', 'Documents & bank', 'Capacity & hours'];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Partner sign-up'),
        leading: _step > 0
            ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: () => setState(() => _step--))
            : (widget.existing != null ? null : const SizedBox()),
        actions: [
          if (widget.existing == null && _step == 0)
            TextButton(onPressed: _s.logout, child: const Text('Log out')),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        Overline('Step ${_step + 1} of 3 · ${titles[_step]}', color: SdColors.teal),
        const SizedBox(height: 10),
        Row(children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(width: 5),
            Expanded(
              child: Container(
                height: 4,
                decoration: BoxDecoration(
                  color: i <= _step ? SdColors.teal : SdColors.border,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
          ],
        ]),
        const SizedBox(height: 8),
        if (_step == 0) ..._laundry(),
        if (_step == 1) ..._documents(),
        if (_step == 2) ...[
          const SizedBox(height: 12),
          const Text('The system only sends orders inside your radius, hours and capacity. '
              'You can change this any time in Settings.',
              style: TextStyle(color: SdColors.muted, height: 1.4)),
          const SizedBox(height: 14),
          VendorSettingsForm(s: _settings, onChanged: () => setState(() {})),
          const SizedBox(height: 12),
          const Text('Your per-piece rates are agreed with the Swoopdry team during the shop visit.',
              style: TextStyle(color: SdColors.muted, fontSize: 13)),
        ],
      ]),
      bottomNavigationBar: BottomActions(children: [
        if (_step == 0)
          FilledButton(
              onPressed: _step1Ok ? () => setState(() => _step = 1) : null,
              child: const Text('Next: documents')),
        if (_step == 1)
          FilledButton(
              onPressed: _step2Ok ? () => setState(() => _step = 2) : null,
              child: const Text('Next: capacity & hours')),
        if (_step == 2) BusyButton(label: 'Submit for review', onPressed: _submit),
      ]),
    );
  }

  List<Widget> _laundry() => [
        const FieldLabel('Laundry / shop name'),
        TextField(
            controller: _shop,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Clean Wave Laundry')),
        const FieldLabel('Owner name'),
        TextField(
            controller: _owner,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Full name')),
        const FieldLabel('Shop address'),
        TextField(
            controller: _address,
            maxLines: 2,
            decoration: const InputDecoration(hintText: 'Shop no., building, area, pincode')),
        const SizedBox(height: 10),
        SdCard(
          onTap: () => setState(() => _pinSet = true),
          child: Row(children: [
            IconTile(_pinSet ? Icons.check : Icons.push_pin_outlined,
                bg: _pinSet ? SdColors.limeSoft : SdColors.aquaSoft),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                  _pinSet ? 'Pin set at your shop' : 'Adjust pin on the map',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const Text('The pin is the centre of your service radius',
                    style: TextStyle(color: SdColors.muted, fontSize: 12)),
              ]),
            ),
          ]),
        ),
        const FieldLabel('Services you offer'),
        PillChoice<String>(
          options: vendorServices,
          isSelected: _services.contains,
          onTap: (v) => setState(() => _services.contains(v) ? _services.remove(v) : _services.add(v)),
          label: (v) => v,
        ),
      ];

  List<Widget> _documents() => [
        const SizedBox(height: 12),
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
              hint: 'Optional if not registered',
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
            decoration: InputDecoration(
              hintText: 'IFSC',
              errorText: _ifsc.text.isEmpty || _ifscRe.hasMatch(_ifsc.text.trim().toUpperCase())
                  ? null
                  : 'IFSC looks like HDFC0001234',
            )),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 10),
          child: Center(child: Text('or', style: TextStyle(color: SdColors.muted))),
        ),
        TextField(controller: _upi, decoration: const InputDecoration(hintText: 'UPI ID for payouts')),
      ];
}
