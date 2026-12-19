import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/session.dart';
import '../theme/colors.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import '../widgets/fields.dart';
import 'shell.dart';

class _PricesData {
  _PricesData(this.catalog, this.serviceRates);
  final List<CatalogItem> catalog;
  final List<Json> serviceRates;
}

/// Swoopdry price list (what customers pay per piece) and the price cards
/// guests see before signing in.
class PricesScreen extends StatelessWidget {
  const PricesScreen({super.key});

  Future<_PricesData> _load(BuildContext context) async {
    final api = context.api;
    final r = await Future.wait([api.catalog(), api.settings()]);
    final s = r[1] as Json;
    return _PricesData(
      r[0] as List<CatalogItem>,
      (s['serviceRates'] as List? ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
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
  late final Map<String, CatalogItem> _orig = {for (final c in widget.data.catalog) c.id: c};
  late final List<Json> _cards = widget.data.serviceRates.map((e) => Map<String, dynamic>.from(e)).toList();
  bool _cardsDirty = false;
  bool _saving = false;

  bool _changed(CatalogItem c) {
    final o = _orig[c.id];
    return o == null ||
        o.name != c.name ||
        o.group != c.group ||
        o.rate != c.rate ||
        o.unit != c.unit ||
        o.active != c.active ||
        o.sort != c.sort;
  }

  List<CatalogItem> get _dirty => _items.where(_changed).toList();

  Future<void> _save() async {
    final dirty = _dirty;
    if (dirty.isEmpty && !_cardsDirty) return;
    final lines = [
      for (final c in dirty)
        _orig[c.id] == null
            ? 'New: ${c.name} ${rupees(c.rate)}/${c.unit}'
            : '${c.name}: ${_orig[c.id]!.rate != c.rate ? '${rupees(_orig[c.id]!.rate)} → ${rupees(c.rate)}' : ''}${_orig[c.id]!.active != c.active ? (c.active ? ' turned on' : ' turned off') : ''}${_orig[c.id]!.name != c.name || _orig[c.id]!.group != c.group || _orig[c.id]!.unit != c.unit ? ' (name/group/unit edited)' : ''}',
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

  @override
  Widget build(BuildContext context) {
    final dirtyCount = _dirty.length + (_cardsDirty ? 1 : 0);
    return PageScroll(
      children: [
        PageHeader(
          'Prices',
          subtitle: 'What customers pay per piece. Laundries keep their own rates in the app.',
          actions: [
            OutlinedButton.icon(onPressed: _addItem, icon: const Icon(Icons.add, size: 18), label: const Text('Add item')),
            FilledButton(
              onPressed: dirtyCount == 0 || _saving ? null : _save,
              child: Text(dirtyCount == 0 ? 'No changes' : 'Save $dirtyCount change${dirtyCount == 1 ? '' : 's'}'),
            ),
          ],
        ),
        Panel(
          title: 'Price list',
          child: LayoutBuilder(
            builder: (context, c) {
              final table = Column(
                children: [
                  const _CatRow.header(),
                  for (final it in _items) _CatRow(it, changed: _changed(it), onChanged: () => setState(() {})),
                ],
              );
              return c.maxWidth >= 760
                  ? table
                  : SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: SizedBox(width: 760, child: table),
                    );
            },
          ),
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
                      TextBox(
                        value: '${card['title'] ?? ''}',
                        width: 200,
                        hint: 'Title',
                        onChanged: (v) => setState(() {
                          card['title'] = v;
                          _cardsDirty = true;
                        }),
                      ),
                      TextBox(
                        value: '${card['subtitle'] ?? ''}',
                        width: 220,
                        hint: 'Subtitle',
                        onChanged: (v) => setState(() {
                          card['subtitle'] = v;
                          _cardsDirty = true;
                        }),
                      ),
                      TextBox(
                        value: '${card['priceText'] ?? ''}',
                        width: 120,
                        hint: 'Price',
                        onChanged: (v) => setState(() {
                          card['priceText'] = v;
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

class _CatRow extends StatelessWidget {
  const _CatRow(this.it, {required this.changed, required this.onChanged});
  const _CatRow.header() : it = null, changed = false, onChanged = null;
  final CatalogItem? it;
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
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
      decoration: BoxDecoration(
        color: changed ? SdColors.limeSoft.withValues(alpha: 0.5) : null,
        border: const Border(bottom: BorderSide(color: SdColors.border)),
      ),
      child: Row(
        children: [
          cell(
            5,
            it == null
                ? const Text('ITEM', style: h)
                : TextBox(
                    value: it.name,
                    onChanged: (v) {
                      it.name = v;
                      onChanged!();
                    },
                  ),
          ),
          cell(
            4,
            it == null
                ? const Text('GROUP', style: h)
                : TextBox(
                    value: it.group,
                    onChanged: (v) {
                      it.group = v;
                      onChanged!();
                    },
                  ),
          ),
          cell(
            3,
            it == null
                ? const Text('UNIT', style: h)
                : TextBox(
                    value: it.unit,
                    onChanged: (v) {
                      it.unit = v;
                      onChanged!();
                    },
                  ),
          ),
          cell(
            3,
            it == null
                ? const Text('CUSTOMER PAYS', style: h)
                : NumBox(
                    value: it.rate,
                    prefix: '₹ ',
                    onChanged: (v) {
                      it.rate = (v ?? 0).round();
                      onChanged!();
                    },
                  ),
          ),
          cell(2, it == null ? const Text('ID', style: h) : Text(it.id, style: const TextStyle(color: SdColors.faint, fontSize: 12.5))),
          SizedBox(
            width: 70,
            child: it == null
                ? const Text('ACTIVE', style: h)
                : Switch(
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
                    decoration: const InputDecoration(labelText: 'Customer pays', prefixText: '₹ '),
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
