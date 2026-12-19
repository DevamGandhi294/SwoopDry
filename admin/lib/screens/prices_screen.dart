import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/session.dart';
import '../theme/colors.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'shell.dart';

class _PricesData {
  _PricesData(this.catalog, this.serviceRates, this.pricing);
  final List<CatalogItem> catalog;
  final List<Json> serviceRates;
  final Json pricing;
}

const _pricingKeys = ['priceBasis', 'marginType', 'marginValue', 'roundTo'];

/// Price list: laundry rates, Swoopdry margin and the resulting customer price,
/// plus the price cards guests see before signing in.
class PricesScreen extends StatelessWidget {
  const PricesScreen({super.key});

  Future<_PricesData> _load(BuildContext context) async {
    final api = context.api;
    final r = await Future.wait([api.catalog(), api.settings()]);
    final s = r[1] as Json;
    return _PricesData(
      r[0] as List<CatalogItem>,
      (s['serviceRates'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
      Map<String, dynamic>.from(s['pricing'] as Map? ?? {}),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<_PricesData>(
      load: () => _load(context),
      builder: (context, d, reload) => _PricesForm(key: ObjectKey(d), data: d, reload: reload),
    );
  }
}

class _PricesForm extends StatefulWidget {
  const _PricesForm({super.key, required this.data, required this.reload});
  final _PricesData data;
  final Future<void> Function() reload;

  @override
  State<_PricesForm> createState() => _PricesFormState();
}

class _PricesFormState extends State<_PricesForm> {
  late final List<CatalogItem> _items = widget.data.catalog.map((c) => c.copy()).toList();
  late final Map<String, String> _orig = {for (final c in widget.data.catalog) c.id: c.editKey};
  late final Map<String, CatalogItem> _origItems = {for (final c in widget.data.catalog) c.id: c};
  late final List<Json> _cards = widget.data.serviceRates.map((e) => Map<String, dynamic>.from(e)).toList();
  late final Json _pricing = {for (final k in _pricingKeys) k: widget.data.pricing[k]};
  bool _cardsDirty = false;
  bool _saving = false;

  bool _changed(CatalogItem c) => _orig[c.id] != c.editKey;
  List<CatalogItem> get _dirty => _items.where(_changed).toList();
  bool get _pricingDirty => _pricingKeys.any((k) => '${_pricing[k]}' != '${widget.data.pricing[k]}');

  String _marginText(String? type, num? value) =>
      type == 'flat' ? '+${rupees(value ?? 0)}' : '+${(value ?? 0) % 1 == 0 ? (value ?? 0).toInt() : value}%';

  Future<void> _save() async {
    final dirty = _dirty;
    if (dirty.isEmpty && !_cardsDirty && !_pricingDirty) return;
    final lines = [
      if (_pricingDirty)
        'Default margin ${_marginText(_pricing['marginType'] as String?, _pricing['marginValue'] as num?)}, '
            '${_bases[_pricing['priceBasis']] ?? _pricing['priceBasis']}, round up to ${rupees(_pricing['roundTo'] as num? ?? 1)}',
      for (final c in dirty)
        _origItems[c.id] == null
            ? 'New: ${c.name} (laundry ${rupees(c.rate)}/${c.unit})'
            : '${c.name}: customer ${rupees(_origItems[c.id]!.customerPrice)} → ${rupees(previewPrice(c, _pricing))}'
                  '${_origItems[c.id]!.active != c.active ? (c.active ? ', turned on' : ', turned off') : ''}',
      if (_cardsDirty) 'Guest price cards edited',
    ];
    final ok = await confirm(
      context,
      title: 'Save ${lines.length} change${lines.length == 1 ? '' : 's'}?',
      body: '${lines.join('\n')}\n\nNew prices apply to new orders only.',
      ok: 'Save changes',
    );
    if (!ok || !mounted) return;
    setState(() => _saving = true);
    final api = context.api;
    final r = await runAction(context, () async {
      if (_pricingDirty) await api.patchSettings({'pricing': _pricing});
      for (final c in dirty) {
        await api.saveCatalogItem(c.id, c);
      }
      if (_cardsDirty) await api.patchSettings({'serviceRates': _cards});
      return true;
    }, success: 'Prices saved');
    if (!mounted) return;
    setState(() => _saving = false);
    if (r != null) await widget.reload();
  }

  Future<void> _addItem() async {
    final item = await showDialog<CatalogItem>(
      context: context,
      builder: (_) => _NewItemDialog(existing: _items.map((e) => e.id).toSet(), groups: _items.map((e) => e.group).toSet()),
    );
    if (item == null) return;
    setState(() => _items.add(item..sort = (_items.isEmpty ? 0 : _items.map((e) => e.sort).reduce((a, b) => a > b ? a : b) + 1)));
  }

  void _setP(String k, Object? v) => setState(() => _pricing[k] = v);

  @override
  Widget build(BuildContext context) {
    final dirtyCount = _dirty.length + (_cardsDirty ? 1 : 0) + (_pricingDirty ? 1 : 0);
    final rule = Panel(
      title: 'How customer prices are worked out',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            'Customer price = laundry rate + Swoopdry margin, rounded up. One price for the whole city. '
            'Each order goes to the nearest free laundry, which is paid its own rate; Swoopdry keeps the difference.',
            style: TextStyle(color: SdColors.muted, fontSize: 13.5),
          ),
          const SizedBox(height: 8),
          FieldRow(
            label: 'Laundry rate used',
            help: 'When several laundries charge different rates for the same item',
            child: DropdownButton<String>(
              value: _bases.containsKey(_pricing['priceBasis']) ? _pricing['priceBasis'] as String : 'highest',
              items: [for (final e in _bases.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
              onChanged: (v) => _setP('priceBasis', v),
            ),
          ),
          FieldRow(
            label: 'Default Swoopdry margin',
            help: 'Used for every item that has no margin of its own',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _MarginType(value: _pricing['marginType'] as String? ?? 'pct', onChanged: (v) => _setP('marginType', v)),
                const SizedBox(width: 8),
                NumBox(
                  key: ValueKey('dm-${_pricing['marginType']}'),
                  value: _pricing['marginValue'] as num?,
                  decimal: true,
                  width: 100,
                  prefix: _pricing['marginType'] == 'flat' ? '₹ ' : null,
                  suffix: _pricing['marginType'] == 'flat' ? null : '%',
                  onChanged: (v) => _setP('marginValue', v ?? 0),
                ),
              ],
            ),
          ),
          FieldRow(
            label: 'Round customer prices up to',
            child: DropdownButton<int>(
              value: const [1, 5, 10].contains((_pricing['roundTo'] as num?)?.toInt()) ? (_pricing['roundTo'] as num).toInt() : 1,
              items: const [
                DropdownMenuItem(value: 1, child: Text('₹1')),
                DropdownMenuItem(value: 5, child: Text('₹5')),
                DropdownMenuItem(value: 10, child: Text('₹10')),
              ],
              onChanged: (v) => _setP('roundTo', v),
            ),
          ),
        ],
      ),
    );

    return PageScroll(
      children: [
        PageHeader(
          'Prices',
          subtitle: 'Laundry rates, Swoopdry margin and what customers pay',
          actions: [
            OutlinedButton.icon(onPressed: _addItem, icon: const Icon(Icons.add, size: 18), label: const Text('Add item')),
            FilledButton(
              onPressed: dirtyCount == 0 || _saving ? null : _save,
              child: Text(dirtyCount == 0 ? 'No changes' : 'Save $dirtyCount change${dirtyCount == 1 ? '' : 's'}'),
            ),
          ],
        ),
        rule,
        const SizedBox(height: 18),
        Panel(
          title: 'Price list',
          child: LayoutBuilder(
            builder: (context, c) {
              final table = Column(
                children: [
                  const _CatRow.header(),
                  for (final it in _items) _CatRow(it, pricing: _pricing, changed: _changed(it), onChanged: () => setState(() {})),
                ],
              );
              return c.maxWidth >= 1000
                  ? table
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(width: 1000, child: table),
                    );
            },
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Base rate = what a laundry is paid if it has not set its own rate in the app. '
          'Laundries = the range of rates set by approved laundries. Leave "Fixed" empty to use the worked-out price.',
          style: TextStyle(color: SdColors.muted, fontSize: 12.5),
        ),
        const SizedBox(height: 18),
        Panel(
          title: 'Guest price cards',
          trailing: TextButton.icon(
            onPressed: () => setState(() {
              _cards.add({'title': 'New service', 'subtitle': '', 'priceText': '₹', 'kind': 'wash'});
              _cardsDirty = true;
            }),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Add card'),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Shown in the app before sign-in (the "Rates" list). Free text, so ranges like ₹30–50 are fine.',
                style: TextStyle(color: SdColors.muted, fontSize: 13),
              ),
              const SizedBox(height: 10),
              for (final (i, card) in _cards.indexed)
                Padding(
                  key: ObjectKey(card),
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final (k, w, h) in [('title', 200.0, 'Title'), ('subtitle', 220.0, 'Subtitle'), ('priceText', 120.0, 'Price')])
                        TextBox(
                          value: '${card[k] ?? ''}',
                          width: w,
                          hint: h,
                          onChanged: (v) => setState(() {
                            card[k] = v;
                            _cardsDirty = true;
                          }),
                        ),
                      DropdownButton<String>(
                        value: const ['wash', 'fold', 'iron', 'shoe'].contains(card['kind']) ? card['kind'] as String : 'wash',
                        items: const [
                          DropdownMenuItem(value: 'wash', child: Text('Icon: shirt')),
                          DropdownMenuItem(value: 'fold', child: Text('Icon: folded')),
                          DropdownMenuItem(value: 'iron', child: Text('Icon: iron')),
                          DropdownMenuItem(value: 'shoe', child: Text('Icon: shoe')),
                        ],
                        onChanged: (v) => setState(() {
                          card['kind'] = v;
                          _cardsDirty = true;
                        }),
                      ),
                      IconButton(
                        tooltip: 'Remove card',
                        onPressed: () => setState(() {
                          _cards.removeAt(i);
                          _cardsDirty = true;
                        }),
                        icon: const Icon(Icons.delete_outline, color: SdColors.muted),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

const _bases = {'highest': 'Highest laundry rate (recommended)', 'average': 'Average laundry rate', 'lowest': 'Lowest laundry rate'};

class _MarginType extends StatelessWidget {
  const _MarginType({required this.value, required this.onChanged, this.allowDefault = false});
  final String? value;
  final ValueChanged<String?> onChanged;
  final bool allowDefault;

  @override
  Widget build(BuildContext context) {
    return DropdownButton<String?>(
      value: value,
      items: [
        if (allowDefault) const DropdownMenuItem<String?>(value: null, child: Text('Default')),
        const DropdownMenuItem<String?>(value: 'pct', child: Text('%')),
        const DropdownMenuItem<String?>(value: 'flat', child: Text('₹ flat')),
      ],
      onChanged: onChanged,
    );
  }
}

class _CatRow extends StatelessWidget {
  const _CatRow(this.it, {required this.pricing, required this.changed, required this.onChanged});
  const _CatRow.header() : it = null, pricing = const {}, changed = false, onChanged = null;
  final CatalogItem? it;
  final Json pricing;
  final bool changed;
  final VoidCallback? onChanged;

  @override
  Widget build(BuildContext context) {
    const h = TextStyle(fontSize: 11.5, letterSpacing: 0.6, fontWeight: FontWeight.w700, color: SdColors.muted);
    final it = this.it;
    Widget cell(int flex, Widget w) => Expanded(
      flex: flex,
      child: Padding(padding: const EdgeInsets.only(right: 10), child: w),
    );
    if (it == null) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: SdColors.border)),
        ),
        child: Row(
          children: [
            cell(4, const Text('ITEM', style: h)),
            cell(3, const Text('UNIT', style: h)),
            cell(3, const Text('BASE RATE', style: h)),
            cell(3, const Text('LAUNDRIES', style: h)),
            cell(5, const Text('MARGIN', style: h)),
            cell(3, const Text('FIXED', style: h)),
            cell(3, const Text('CUSTOMER PAYS', style: h)),
            const SizedBox(width: 64, child: Text('ACTIVE', style: h)),
          ],
        ),
      );
    }
    final price = previewPrice(it, pricing);
    final laundryText = it.laundries == 0
        ? 'none yet'
        : it.minLaundryRate == it.maxLaundryRate
        ? '${rupees(it.maxLaundryRate)} · ${it.laundries}'
        : '${rupees(it.minLaundryRate)}–${rupees(it.maxLaundryRate)} · ${it.laundries}';
    final profit = price - (it.laundries > 0 ? (it.maxLaundryRate ?? it.rate) : it.rate);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: changed ? SdColors.limeSoft.withValues(alpha: 0.5) : null,
        border: const Border(bottom: BorderSide(color: SdColors.border)),
      ),
      child: Row(
        children: [
          cell(
            4,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextBox(
                  value: it.name,
                  onChanged: (v) {
                    it.name = v;
                    onChanged!();
                  },
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 4, top: 2),
                  child: Text(it.group, style: const TextStyle(fontSize: 12, color: SdColors.muted)),
                ),
              ],
            ),
          ),
          cell(
            3,
            TextBox(
              value: it.unit,
              onChanged: (v) {
                it.unit = v;
                onChanged!();
              },
            ),
          ),
          cell(
            3,
            NumBox(
              value: it.rate,
              prefix: '₹ ',
              onChanged: (v) {
                it.rate = (v ?? 0).round();
                onChanged!();
              },
            ),
          ),
          cell(3, Text(laundryText, style: const TextStyle(fontSize: 13.5))),
          cell(
            5,
            Row(
              children: [
                _MarginType(
                  value: it.marginType,
                  allowDefault: true,
                  onChanged: (v) {
                    it.marginType = v;
                    it.marginValue ??= 0;
                    onChanged!();
                  },
                ),
                const SizedBox(width: 6),
                if (it.marginType != null)
                  NumBox(
                    key: ValueKey('m-${it.id}-${it.marginType}'),
                    value: it.marginValue,
                    decimal: true,
                    width: 84,
                    prefix: it.marginType == 'flat' ? '₹ ' : null,
                    suffix: it.marginType == 'flat' ? null : '%',
                    onChanged: (v) {
                      it.marginValue = (v ?? 0).toDouble();
                      onChanged!();
                    },
                  )
                else
                  Text(
                    pricing['marginType'] == 'flat'
                        ? '+${rupees(pricing['marginValue'] as num? ?? 0)}'
                        : '+${pricing['marginValue'] ?? 0}%',
                    style: const TextStyle(color: SdColors.muted, fontSize: 13),
                  ),
              ],
            ),
          ),
          cell(
            3,
            NumBox(
              value: it.fixedPrice,
              prefix: '₹ ',
              allowEmpty: true,
              hint: 'auto',
              onChanged: (v) {
                it.fixedPrice = v?.round();
                onChanged!();
              },
            ),
          ),
          cell(
            3,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  rupees(price),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15, color: SdColors.night),
                ),
                Text(
                  profit >= 0 ? 'Swoopdry ≥ ${rupees(profit)}' : 'Loss ${rupees(-profit)} on costliest',
                  style: TextStyle(fontSize: 11.5, color: profit >= 0 ? SdColors.muted : SdColors.danger),
                ),
              ],
            ),
          ),
          SizedBox(
            width: 64,
            child: Switch(
              value: it.active,
              onChanged: (v) {
                it.active = v;
                onChanged!();
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _NewItemDialog extends StatefulWidget {
  const _NewItemDialog({required this.existing, required this.groups});
  final Set<String> existing;
  final Set<String> groups;
  @override
  State<_NewItemDialog> createState() => _NewItemDialogState();
}

class _NewItemDialogState extends State<_NewItemDialog> {
  final _name = TextEditingController();
  final _group = TextEditingController(text: 'Wash + Iron');
  final _rate = TextEditingController();
  final _unit = TextEditingController(text: 'piece');
  String? _error;

  String get _id => _name.text.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '_').replaceAll(RegExp(r'^_+|_+$'), '');

  void _ok() {
    final id = _id.length > 30 ? _id.substring(0, 30) : _id;
    final rate = int.tryParse(_rate.text.trim());
    if (id.isEmpty || rate == null) {
      setState(() => _error = 'Name and price are needed');
      return;
    }
    if (widget.existing.contains(id)) {
      setState(() => _error = 'An item with this name already exists');
      return;
    }
    Navigator.pop(
      context,
      CatalogItem(
        id: id,
        name: _name.text.trim(),
        group: _group.text.trim(),
        rate: rate,
        unit: _unit.text.trim().isEmpty ? 'piece' : _unit.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Add item', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 19)),
      content: SizedBox(
        width: 400,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _name,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Name, e.g. Kurta'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _group,
              decoration: InputDecoration(labelText: 'Group', helperText: 'Used now: ${widget.groups.join(', ')}'),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _rate,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Base laundry rate', prefixText: '₹ '),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _unit,
                    decoration: const InputDecoration(labelText: 'Unit'),
                  ),
                ),
              ],
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(_error!, style: const TextStyle(color: SdColors.danger)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
        FilledButton(onPressed: _ok, child: const Text('Add')),
      ],
    );
  }
}
