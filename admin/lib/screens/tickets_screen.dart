import 'package:material_ui/material_ui.dart';

import '../data/models.dart';
import '../data/session.dart';
import '../theme/colors.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'shell.dart';

/// Issues reported by customers ("Report issue") and laundries.
class TicketsScreen extends StatefulWidget {
  const TicketsScreen({super.key, required this.nav});
  final AdminNav nav;

  @override
  State<TicketsScreen> createState() => _TicketsScreenState();
}

class _TicketsScreenState extends State<TicketsScreen> {
  bool _openOnly = true;

  @override
  Widget build(BuildContext context) {
    return AsyncView<List<Ticket>>(
      load: () => context.api.tickets(),
      builder: (context, all, reload) {
        final list = all.where((t) => !_openOnly || t.open).toList();
        return PageScroll(
          children: [
            PageHeader(
              'Support tickets',
              subtitle: '${all.where((t) => t.open).length} open',
              actions: [
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: true, label: Text('Open')),
                    ButtonSegment(value: false, label: Text('All')),
                  ],
                  selected: {_openOnly},
                  showSelectedIcon: false,
                  onSelectionChanged: (s) => setState(() => _openOnly = s.first),
                ),
                OutlinedButton.icon(onPressed: reload, icon: const Icon(Icons.refresh, size: 18), label: const Text('Refresh')),
              ],
            ),
            Panel(
              child: list.isEmpty
                  ? EmptyNote(_openOnly ? 'No open tickets.' : 'No tickets yet.', icon: Icons.check_circle_outline)
                  : Column(
                      children: [for (final t in list) _TicketRow(t, nav: widget.nav, reload: reload)],
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _TicketRow extends StatelessWidget {
  const _TicketRow(this.t, {required this.nav, required this.reload});
  final Ticket t;
  final AdminNav nav;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: SdColors.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '${t.typeLabel} · ${t.orderId}',
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15, color: SdColors.night),
                    ),
                    t.source == 'vendor'
                        ? const Pill('From laundry', bg: SdColors.violetSoft, fg: SdColors.violet)
                        : const Pill('From customer'),
                    if (!t.open) Pill.grey('Closed'),
                  ],
                ),
                const SizedBox(height: 4),
                if (t.items.isNotEmpty) Text('Items: ${t.items.join(', ')}', style: const TextStyle(fontSize: 13.5)),
                if (t.description != null && t.description!.isNotEmpty) Text(t.description!, style: const TextStyle(fontSize: 13.5)),
                Text('#${t.id} · ${when(t.createdAt)}', style: const TextStyle(color: SdColors.muted, fontSize: 12.5)),
                if (t.photos.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, children: [for (final p in t.photos) PhotoThumb(p, size: 64)]),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => nav.go(AdminPage.orders, focus: t.orderId),
                child: const Text('Open order'),
              ),
              if (t.open)
                FilledButton(
                  onPressed: () async {
                    final r = await runAction(context, () async {
                      await context.api.setTicketStatus(t.id, 'resolved');
                      return true;
                    }, success: 'Ticket #${t.id} closed');
                    if (r != null) await reload();
                  },
                  child: const Text('Mark solved'),
                )
              else
                TextButton(
                  onPressed: () async {
                    final r = await runAction(context, () async {
                      await context.api.setTicketStatus(t.id, 'open');
                      return true;
                    });
                    if (r != null) await reload();
                  },
                  child: const Text('Reopen'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
