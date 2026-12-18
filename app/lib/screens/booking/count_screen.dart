import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/catalog.dart';
import '../../models/order.dart';
import '../../state/booking_draft.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import 'booking_flow.dart';
import 'photos_screen.dart';

/// 08 · Count your clothes. Price is per piece, so the total shows live.
class CountScreen extends StatelessWidget {
  const CountScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final d = context.watch<BookingDraft>();
    final groups = <String, List<ItemType>>{};
    for (final it in d.catalog) {
      groups.putIfAbsent(it.group, () => []).add(it);
    }
    final (pieces, amount) = d.itemsTotal;

    return Scaffold(
      appBar: AppBar(title: const Text('New order')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
        children: [
          const StepHeader(
              step: 1,
              title: 'Count your clothes',
              subtitle: 'The price is per piece, so you know the total now.'),
          PillChoice<OrderSpeed>(
            options: OrderSpeed.values,
            isSelected: (s) => s == d.speed,
            isDisabled: (s) => s == OrderSpeed.express && !d.status.expressAvailable,
            onTap: d.setSpeed,
            label: (s) => s == OrderSpeed.express ? 'Express · ~4 h' : 'Standard · 24–48 h',
          ),
          if (!d.status.expressAvailable)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text('Express opens again at ${d.status.nextExpressAt}.',
                  style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
            ),
          for (final g in groups.entries) ...[
            SectionTitle(g.key,
                trailing: g.key == 'Wash + Iron'
                    ? const Text('per piece',
                        style: TextStyle(color: SdColors.muted, fontSize: 12.5))
                    : null),
            SdCard(
              padding: EdgeInsets.zero,
              child: Column(children: [
                for (var i = 0; i < g.value.length; i++) ...[
                  if (i > 0) const Divider(indent: 16, endIndent: 16),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    child: Row(children: [
                      Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(g.value[i].name,
                                  style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text('${rupees(g.value[i].rate)} per ${g.value[i].unit}',
                                  style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
                            ]),
                      ),
                      Counter(
                        value: d.count(g.value[i].id),
                        onChanged: (v) => d.setCount(g.value[i].id, v),
                      ),
                    ]),
                  ),
                ],
              ]),
            ),
          ],
        ],
      ),
      bottomNavigationBar: BottomActions(
        top: Row(children: [
          Text('$pieces ${pieces == 1 ? 'item' : 'items'} · ${rupees(amount)}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
          const Spacer(),
          const Text('before delivery fees', style: TextStyle(color: SdColors.muted, fontSize: 12.5)),
        ]),
        children: [
          FilledButton(
            onPressed: d.hasItems
                ? () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => ChangeNotifierProvider.value(
                        value: d, child: const PhotosScreen())))
                : null,
            child: const Text('Next: photos'),
          ),
        ],
      ),
    );
  }
}
