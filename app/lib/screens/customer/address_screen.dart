import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/location.dart';
import '../../data/osm.dart';
import '../../models/address.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/map_placeholder.dart';

/// 06 · Pickup address and 06b · Not serviceable.
///
/// The pin is checked against live zones every time it moves, so nobody can
/// save an address we can't serve. Map: placeholder until a Google Maps key
/// is set up; search goes through the backend (Google Places there).
class AddressScreen extends StatefulWidget {
  const AddressScreen({super.key, this.firstTime = false, this.existing});
  final bool firstTime;

  /// Edit this saved address instead of adding a new one.
  final Address? existing;

  @override
  State<AddressScreen> createState() => _AddressScreenState();
}

class _AddressScreenState extends State<AddressScreen> {
  late final Session _s = context.read<Session>();
  final _search = TextEditingController();
  final _building = TextEditingController();
  final _area = TextEditingController();
  final _city = TextEditingController();
  final _pincode = TextEditingController();
  final _landmark = TextEditingController();
  Timer? _debounce;
  List<Place> _results = [];
  bool _searching = false;
  Place? _place;
  ServiceCheck? _check;
  bool _checking = false;
  AddressLabel _label = AddressLabel.home;
  bool _joined = false;

  @override
  void initState() {
    super.initState();
    for (final c in [_building, _area, _city, _pincode]) {
      c.addListener(() => setState(() {}));
    }
    final e = widget.existing;
    if (e != null) {
      _label = e.label;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        await _choose(Place(name: e.area, city: e.city, pincode: e.pincode, lat: e.lat, lng: e.lng));
        _building.text = e.building;
        _landmark.text = e.landmark ?? '';
      });
    }
    _search.addListener(_onSearch);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    for (final c in [_building, _area, _city, _pincode, _landmark]) {
      c.dispose();
    }
    super.dispose();
  }

  void _onSearch() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      final q = _search.text;
      if (q.trim().length < 2) {
        setState(() => _results = []);
        return;
      }
      setState(() => _searching = true);
      final r = await _s.api.searchPlaces(q);
      if (mounted && q == _search.text) {
        setState(() {
          _results = r;
          _searching = false;
        });
      }
    });
  }

  Future<void> _choose(Place p) async {
    FocusScope.of(context).unfocus();
    _area.text = p.name;
    _city.text = p.city;
    _pincode.text = p.pincode;
    setState(() {
      _place = p;
      _results = [];
      _checking = true;
      _joined = false;
    });
    _search.removeListener(_onSearch);
    _search.text = p.name;
    _search.addListener(_onSearch);
    try {
      final c = await _s.api.checkServiceArea(p);
      if (mounted) setState(() => _check = c);
    } catch (e) {
      if (mounted) showError(context, e);
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  Future<void> _useLocation() async {
    try {
      final pos = await currentPosition();
      // Real address at the GPS point from OpenStreetMap (the zone check
      // below decides if we serve it).
      final o = await OsmGeocoder.instance.reverse(pos.latitude, pos.longitude);
      final area = [o.area, if (o.area.isEmpty) o.line].where((x) => x.isNotEmpty).join();
      await _choose(Place(
          name: area.isEmpty ? o.city : area,
          city: o.city,
          pincode: o.pincode,
          lat: pos.latitude,
          lng: pos.longitude));
    } catch (e) {
      if (mounted) showError(context, e.toString().replaceFirst('Exception: ', ''));
    }
  }

  void _reset() => setState(() {
        _place = null;
        _check = null;
        _search.clear();
      });

  /// Address line, area, city and a 6-digit pin code are required;
  /// landmark is optional.
  bool get _formOk =>
      _building.text.trim().length >= 3 &&
      _area.text.trim().length >= 2 &&
      _city.text.trim().length >= 2 &&
      RegExp(r'^[1-9]\d{5}$').hasMatch(_pincode.text.trim());

  Future<void> _save() async {
    final p = _place!;
    final e = widget.existing;
    final a = Address(
      id: e?.id ?? '',
      label: _label,
      building: _building.text.trim(),
      area: _area.text.trim(),
      city: _city.text.trim(),
      pincode: _pincode.text.trim(),
      landmark: _landmark.text.trim().isEmpty ? null : _landmark.text.trim(),
      lat: p.lat,
      lng: p.lng,
    );
    e == null ? await _s.addAddress(a) : await _s.updateAddress(a);
    if (!widget.firstTime && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final c = _check;
    final notServed = c != null && !c.serviceable;
    return Scaffold(
      body: Column(children: [
        Stack(children: [
          MapPlaceholder(
              height: _place == null ? 300 : 230, pinActive: !notServed),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Row(children: [
                if (!widget.firstTime || _place != null) ...[
                  _RoundBtn(
                    icon: Icons.arrow_back,
                    onTap: () =>
                        _place != null ? _reset() : Navigator.maybePop(context),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      hintText: 'Search area or building',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: _searching
                          ? const Padding(
                              padding: EdgeInsets.all(14),
                              child: SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(strokeWidth: 2)))
                          : null,
                    ),
                  ),
                ),
              ]),
            ),
          ),
          Positioned(
            right: 16,
            bottom: 12,
            child: ActionChip(
              avatar: const Icon(Icons.my_location, size: 18, color: SdColors.teal),
              label: const Text('Use current location',
                  style: TextStyle(fontWeight: FontWeight.w700, color: SdColors.teal)),
              backgroundColor: Colors.white,
              side: BorderSide.none,
              onPressed: _useLocation,
            ),
          ),
        ]),
        Expanded(
          child: _results.isNotEmpty
              ? _resultsList()
              : _place == null
                  ? _emptyHint()
                  : _checking
                      ? const Center(child: CircularProgressIndicator(color: SdColors.teal))
                      : notServed
                          ? _notServed(c)
                          : _form(c!),
        ),
      ]),
      bottomNavigationBar: _place == null || _checking || _results.isNotEmpty
          ? null
          : notServed
              ? BottomActions(children: [
                  BusyButton(
                    label: _joined ? "You're on the list" : 'Notify me when you launch here',
                    onPressed: _joined
                        ? null
                        : () async {
                            await _s.api.joinWaitlist(_place!);
                            if (!context.mounted) return;
                            setState(() => _joined = true);
                            toast(context, "Thanks! We'll message you on WhatsApp when we launch.");
                          },
                  ),
                  OutlinedButton(onPressed: _reset, child: const Text('Try another address')),
                ])
              : BottomActions(children: [
                  BusyButton(
                    label: widget.existing == null ? 'Save address' : 'Save changes',
                    onPressed: _formOk ? _save : null,
                  ),
                ]),
    );
  }

  Widget _emptyHint() => ListView(padding: const EdgeInsets.all(24), children: [
        const ScreenIntro('Where should we pick up?',
            subtitle: 'Search your area or building, or use your current location. '
                "We'll check that we serve it before you book."),
        if (_s.addresses.isNotEmpty) ...[
          const Overline('Saved'),
          const SizedBox(height: 8),
          for (final a in _s.addresses)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.bookmark_outline, color: SdColors.teal),
              title: Text('${a.labelText} · ${a.building}'),
              subtitle: Text(a.area),
            ),
        ],
      ]);

  Widget _resultsList() => ListView.separated(
        padding: const EdgeInsets.symmetric(vertical: 8),
        itemCount: _results.length,
        separatorBuilder: (_, _) => const Divider(indent: 56),
        itemBuilder: (_, i) {
          final p = _results[i];
          return ListTile(
            leading: const Icon(Icons.place_outlined, color: SdColors.teal),
            title: Text(p.name, style: const TextStyle(fontWeight: FontWeight.w600)),
            subtitle: Text('${p.city} ${p.pincode}'),
            onTap: () => _choose(p),
          );
        },
      );

  Widget _form(ServiceCheck c) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_place!.name,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 17)),
                Text('${_place!.city} ${_place!.pincode}',
                    style: const TextStyle(color: SdColors.muted)),
              ]),
            ),
            Badge2('We serve here'),
          ]),
          const FieldLabel('Address line · flat, floor, building'),
          TextField(
            controller: _building,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'B-1204, Eden Tower'),
          ),
          const FieldLabel('Area'),
          TextField(
            controller: _area,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(hintText: 'Hiranandani Gardens, Powai'),
          ),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const FieldLabel('City'),
                TextField(
                  controller: _city,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(hintText: 'Mumbai'),
                ),
              ]),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const FieldLabel('Pin code'),
                TextField(
                  controller: _pincode,
                  keyboardType: TextInputType.number,
                  inputFormatters: [
                    FilteringTextInputFormatter.digitsOnly,
                    LengthLimitingTextInputFormatter(6),
                  ],
                  decoration: const InputDecoration(hintText: '400076'),
                ),
              ]),
            ),
          ]),
          const FieldLabel('Landmark (optional)'),
          TextField(
            controller: _landmark,
            decoration: const InputDecoration(hintText: 'Opposite Galleria gate 2'),
          ),
          const SizedBox(height: 16),
          PillChoice<AddressLabel>(
            options: AddressLabel.values,
            isSelected: (l) => l == _label,
            onTap: (l) => setState(() => _label = l),
            label: (l) => switch (l) {
              AddressLabel.home => 'Home',
              AddressLabel.work => 'Work',
              AddressLabel.other => 'Other',
            },
          ),
        ],
      );

  Widget _notServed(ServiceCheck c) => ListView(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child: IconTile(Icons.location_off_outlined,
                bg: SdColors.warnSoft, fg: SdColors.warn),
          ),
          const SizedBox(height: 14),
          Text("We're not in ${c.areaName} yet",
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Text(
            'Swoopdry picks up within ${c.radiusKm.toStringAsFixed(0)} km of a partner laundry. '
            'This pin is ${c.nearestLaundryKm} km from the nearest one.',
            style: const TextStyle(color: SdColors.muted, height: 1.4),
          ),
          const SizedBox(height: 16),
          SdCard(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Areas live now', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final a in c.liveAreas)
                  Chip(
                    label: Text(a),
                    backgroundColor: Colors.white,
                    side: const BorderSide(color: SdColors.border),
                    shape: const StadiumBorder(),
                  ),
              ]),
            ]),
          ),
        ],
      );
}

class _RoundBtn extends StatelessWidget {
  const _RoundBtn({required this.icon, required this.onTap});
  final IconData icon;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: SizedBox(width: 52, height: 52, child: Icon(icon)),
        ),
      );
}
