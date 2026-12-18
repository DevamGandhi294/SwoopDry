import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/vendor.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';

/// V · My rates. The vendor's own per-piece rates, kept in a separate
/// table from the Swoopdry price list. Customers never see them; payouts
/// use them.
class RatesScreen extends StatefulWidget {
  const RatesScreen({super.key});

  @override
  State<RatesScreen> createState() => _RatesScreenState();
}

class _RatesScreenState extends State<RatesScreen> {
  late final Session _s = context.read<Session>();
  List<VendorRate>? _rates;
  final Map<String, TextEditingController> _ctrl = {};
  Object? _error;
  bool _dirty = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    for (final c in _ctrl.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await _s.api.getVendorRates();
      for (final x in r) {
        _ctrl[x.itemId] = TextEditingController(text: '${x.rate}');
      }
      if (mounted) setState(() => _rates = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _save() async {
    final rates = _rates!;
    for (final r in rates) {
      r.rate = int.tryParse(_ctrl[r.itemId]!.text) ?? 0;
    }
    final saved = await _s.api.saveVendorRates(rates);
    if (!mounted) return;
    setState(() {
      _rates = saved;
      _dirty = false;
    });
    toast(context, 'Rates saved. New orders use them.');
  }

  @override
  Widget build(BuildContext context) {
    final rates = _rates;
    final groups = <String, List<VendorRate>>{};
    for (final r in rates ?? <VendorRate>[]) {
      groups.putIfAbsent(r.group, () => []).add(r);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('My rates')),
      body: rates == null
          ? Center(child: _error != null ? Text('$_error') : const CircularProgressIndicator(color: SdColors.teal))
          : ListView(padding: const EdgeInsets.fromLTRB(20, 4, 20, 24), children: [
              SdCard(
                color: SdColors.aquaSoft,
                borderColor: null,
                child: const Row(children: [
                  Icon(Icons.lock_outline, color: SdColors.teal),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'What you charge Swoopdry per piece. Only you and the Swoopdry team see these. '
                      'Customers see Swoopdry prices.',
                      style: TextStyle(fontSize: 13, height: 1.35),
                    ),
                  ),
                ]),
              ),
              for (final g in groups.entries) ...[
                if (g.key.isNotEmpty) SectionTitle(g.key) else const SizedBox(height: 14),
                SdCard(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  child: Column(children: [
                    for (final r in g.value)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(children: [
                          Expanded(child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w600))),
                          SizedBox(
                            width: 136,
                            child: TextField(
                              controller: _ctrl[r.itemId],
                              textAlign: TextAlign.right,
                              keyboardType: TextInputType.number,
                              inputFormatters: [
                                FilteringTextInputFormatter.digitsOnly,
                                LengthLimitingTextInputFormatter(4),
                              ],
                              onChanged: (_) => setState(() => _dirty = true),
                              decoration: InputDecoration(
                                prefixText: '₹ ',
                                suffixText: r.unit == 'pair' ? '/pair' : '/pc',
                                isDense: true,
                              ),
                            ),
                          ),
                        ]),
                      ),
                  ]),
                ),
              ],
            ]),
      bottomNavigationBar: rates == null
          ? null
          : BottomActions(children: [
              BusyButton(label: 'Save rates', onPressed: _dirty ? _save : null),
            ]),
    );
  }
}
