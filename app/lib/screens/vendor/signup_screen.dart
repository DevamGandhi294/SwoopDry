import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/location.dart';
import '../../models/vendor.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/map_placeholder.dart';
import 'hours_editor.dart';

/// Vendor sign-up: one short page. Only what's needed to start: laundry
/// name, owner name, shop address, the shop's GPS location (the centre of
/// the service radius) and weekly opening hours. Documents and bank details are added later from
/// Profile; the Swoopdry team approves the laundry by hand.
/// Also used for "Edit my details" ([existing]).
class VendorSignupScreen extends StatefulWidget {
  const VendorSignupScreen({super.key, this.existing});
  final VendorProfile? existing;

  @override
  State<VendorSignupScreen> createState() => _VendorSignupScreenState();
}

class _VendorSignupScreenState extends State<VendorSignupScreen> {
  late final Session _s = context.read<Session>();
  late final VendorProfile? _e = widget.existing;
  late final _shop = TextEditingController(text: _e?.shopName);
  late final _owner = TextEditingController(text: _e?.ownerName ?? _s.user?.name);
  late final _address = TextEditingController(text: _e?.address);
  late final Set<String> _services = {...?_e?.services};
  late final VendorSettings _settings = _e?.settings.copy() ?? VendorSettings();
  late double? _lat = _e?.lat;
  late double? _lng = _e?.lng;
  bool _locating = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_shop, _owner, _address]) {
      c.addListener(() => setState(() {}));
    }
  }

  @override
  void dispose() {
    for (final c in [_shop, _owner, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  bool get _ok =>
      _settings.hours.values.any((h) => h != null) &&
      _shop.text.trim().isNotEmpty &&
      _owner.text.trim().isNotEmpty &&
      _address.text.trim().length > 8 &&
      _lat != null;

  Future<void> _locate() async {
    setState(() => _locating = true);
    try {
      final p = await currentPosition();
      setState(() {
        _lat = p.latitude;
        _lng = p.longitude;
      });
      // Fill the address box with the area name if it's still empty.
      if (_address.text.trim().isEmpty) {
        try {
          final place = await _s.api.placeForLocation(p.latitude, p.longitude);
          if (mounted && _address.text.trim().isEmpty) {
            _address.text = '${place.name}, ${place.city} ${place.pincode}';
          }
        } catch (_) {}
      }
    } catch (e) {
      if (mounted) showError(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  Future<void> _submit() async {
    final e = _e;
    final v = await _s.api.saveVendorDetails(VendorProfile(
      shopName: _shop.text.trim(),
      ownerName: _owner.text.trim(),
      address: _address.text.trim(),
      lat: _lat,
      lng: _lng,
      // None picked = offers everything; can be changed in Settings later.
      services: _services.isEmpty ? vendorServices.toSet() : _services,
      status: e?.status ?? VendorStatus.pending,
      settings: _settings,
      docs: e?.docs,
      accountHolder: e?.accountHolder,
      accountNumber: e?.accountNumber,
      ifsc: e?.ifsc,
      upiId: e?.upiId,
    ));
    if (!mounted) return;
    if (widget.existing != null) Navigator.pop(context);
    _s.setVendor(v);
  }

  @override
  Widget build(BuildContext context) {
    final pinned = _lat != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.existing == null ? 'Register as a vendor' : 'Shop details'),
        actions: [
          if (widget.existing == null)
            TextButton(onPressed: _s.logout, child: const Text('Log out')),
        ],
      ),
      body: ListView(padding: const EdgeInsets.fromLTRB(20, 0, 20, 24), children: [
        if (widget.existing == null)
          const Text(
            'Takes a minute. No documents needed to start: our team calls you and '
            'visits the shop before you go live.',
            style: TextStyle(color: SdColors.muted, height: 1.4),
          ),
        if (widget.existing != null && _s.user != null) ...[
          const FieldLabel('Mobile number'),
          TextField(
            enabled: false,
            controller: TextEditingController(text: '+91 ${_s.user!.phone}'),
            decoration: const InputDecoration(helperText: "Your login number can't be changed."),
          ),
        ],
        const FieldLabel('Shop name'),
        TextField(
            controller: _shop,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Clean Wave Laundry')),
        const FieldLabel('Owner name'),
        TextField(
            controller: _owner,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Full name')),
        const SectionTitle('Shop location'),
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: MapPlaceholder(
            height: 150,
            pinActive: pinned,
            child: Positioned(
              left: 12,
              right: 12,
              bottom: 12,
              child: FilledButton.icon(
                onPressed: _locating ? null : _locate,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(46),
                  backgroundColor: pinned ? Colors.white : SdColors.teal,
                  foregroundColor: pinned ? SdColors.teal : Colors.white,
                ),
                icon: _locating
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(pinned ? Icons.check_circle : Icons.my_location, size: 20),
                label: Text(pinned ? 'Location saved · update' : 'Use my current location'),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          pinned
              ? 'Pin: ${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)}. Orders come from around this point.'
              : 'Do this while you are at the shop. Orders come from around this point.',
          style: const TextStyle(color: SdColors.muted, fontSize: 12.5),
        ),
        const FieldLabel('Full shop address'),
        TextField(
            controller: _address,
            maxLines: 2,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(hintText: 'Shop no., building, street, area, pincode')),
        if (_e?.status != VendorStatus.approved) ...[
          const SectionTitle('Opening hours'),
          const Text('Set your usual hours. You punch in and out each day; we remind you at opening time.',
              style: TextStyle(color: SdColors.muted, fontSize: 12.5)),
          const SizedBox(height: 8),
          HoursEditor(hours: _settings.hours, onChanged: () => setState(() {})),
        ],
        const FieldLabel('Services you offer (optional)'),
        PillChoice<String>(
          options: vendorServices,
          isSelected: _services.contains,
          onTap: (v) => setState(() => _services.contains(v) ? _services.remove(v) : _services.add(v)),
          label: (v) => v,
        ),
      ]),
      bottomNavigationBar: BottomActions(children: [
        BusyButton(
          label: widget.existing == null ? 'Register as vendor' : 'Save',
          onPressed: _ok ? _submit : null,
        ),
      ]),
    );
  }
}
