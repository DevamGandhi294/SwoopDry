import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/location.dart';
import '../../data/osm.dart';
import '../../models/vendor.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/pin_map.dart';
import 'hours_editor.dart';

/// Vendor sign-up: one short page. Only what's needed to start: laundry
/// name, owner name, shop address, the shop's GPS location (the centre of
/// the service radius) and weekly opening hours. Documents and bank details are added later from
/// Profile; the Swoopdry team approves the laundry by hand.
/// Also used for "Edit my details" ([existing]).
class VendorSignupScreen extends StatefulWidget {
  const VendorSignupScreen({super.key, this.existing});
  final VendorProfile? existing;

  /// New sign-up starts GPS on open. Off in screenshots/tests (no GPS there).
  static bool autoLocate = true;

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
  final _map = MapController();
  LatLng? _live;
  double? _accuracyM;
  bool _locating = false;
  bool _lookingUp = false;
  String? _detected;

  /// Once the owner edits the address box we stop overwriting it.
  bool _addressTyped = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_shop, _owner, _address]) {
      c.addListener(() => setState(() {}));
    }
    // New sign-up: go straight to the phone's location.
    if (_e == null && VendorSignupScreen.autoLocate) WidgetsBinding.instance.addPostFrameCallback((_) => _locate());
  }

  @override
  void dispose() {
    for (final c in [_shop, _owner, _address]) {
      c.dispose();
    }
    _map.dispose();
    super.dispose();
  }

  bool get _ok =>
      _settings.hours.values.any((h) => h != null) &&
      _shop.text.trim().isNotEmpty &&
      _owner.text.trim().isNotEmpty &&
      _address.text.trim().length > 8 &&
      _lat != null;

  /// Live GPS (high accuracy), then moves the map and the pin there.
  Future<void> _locate() async {
    setState(() => _locating = true);
    try {
      final p = await currentPosition();
      if (!mounted) return;
      final here = LatLng(p.latitude, p.longitude);
      setState(() {
        _live = here;
        _accuracyM = p.accuracy;
      });
      _map.move(here, 18);
      await _pinMoved(here);
    } catch (e) {
      if (mounted) showError(context, e.toString().replaceFirst('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  /// Pin moved (GPS or the owner dragged the map): save it and read the
  /// real address there from OpenStreetMap.
  Future<void> _pinMoved(LatLng p) async {
    setState(() {
      _lat = p.latitude;
      _lng = p.longitude;
      _lookingUp = true;
    });
    try {
      final a = await OsmGeocoder.instance.reverse(p.latitude, p.longitude);
      if (!mounted || _lat != p.latitude) return;
      setState(() => _detected = a.full.isEmpty ? a.display : a.full);
      if (!_addressTyped || _address.text.trim().isEmpty) {
        _address.text = _detected!;
        _addressTyped = false;
      }
    } catch (e) {
      if (mounted) setState(() => _detected = null);
    } finally {
      if (mounted) setState(() => _lookingUp = false);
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
        PinMap(
          controller: _map,
          initial: _lat == null ? const LatLng(22.5, 79.0) : LatLng(_lat!, _lng!),
          initialZoom: _lat == null ? 4.5 : 17,
          live: _live,
          onPinMoved: _pinMoved,
          overlay: Positioned(
            right: 10,
            bottom: 26,
            child: FilledButton.icon(
              onPressed: _locating ? null : _locate,
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 14),
                backgroundColor: Colors.white,
                foregroundColor: SdColors.teal,
                disabledBackgroundColor: Colors.white,
              ),
              icon: _locating
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.my_location, size: 18),
              label: const Text('My location'),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _lat == null
              ? 'Stand in the shop and tap "My location", then drag the map so the pin is on your shop.'
              : 'Drag the map to put the pin exactly on your shop. Orders come from around this point.'
                  '${_accuracyM == null ? '' : ' GPS accuracy ±${_accuracyM!.round()} m.'}',
          style: const TextStyle(color: SdColors.muted, fontSize: 12.5),
        ),
        const FieldLabel('Full shop address'),
        if (_lookingUp)
          const Padding(
            padding: EdgeInsets.only(bottom: 6),
            child: Text('Reading the address at the pin…', style: TextStyle(color: SdColors.muted, fontSize: 12.5)),
          ),
        TextField(
            controller: _address,
            onChanged: (_) => _addressTyped = true,
            maxLines: 3,
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              hintText: 'Shop no., building, street, area, city, pin code',
              helperText: _detected == null ? null : 'Filled from the map. Add your shop number if missing.',
            )),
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
