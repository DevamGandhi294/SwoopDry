import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/vendor.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';

/// V8 · Earnings. Paid weekly by admin from the agreed rate card.
class EarningsTab extends StatefulWidget {
  const EarningsTab({super.key});

  @override
  State<EarningsTab> createState() => _EarningsTabState();
}

class _EarningsTabState extends State<EarningsTab> {
  int _week = 0;

  @override
  Widget build(BuildContext context) {
    final api = context.read<Session>().api;
    return FutureView<WeeklyEarnings>(
      key: ValueKey(_week),
      load: () => api.getEarnings(weekOffset: _week),
      builder: (context, e, _) {
        final maxDay = e.daily.map((d) => d.$2).fold<int>(1, (a, b) => a > b ? a : b);
        return ListView(padding: const EdgeInsets.fromLTRB(20, 16, 20, 24), children: [
          Row(children: [
            const Text('Earnings', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800)),
            const Spacer(),
            IconButton(onPressed: () => setState(() => _week--), icon: const Icon(Icons.chevron_left)),
            IconButton(
                onPressed: _week == 0 ? null : () => setState(() => _week++),
                icon: const Icon(Icons.chevron_right)),
          ]),
          const SizedBox(height: 8),
          SdCard(
            color: SdColors.teal,
            borderColor: null,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Overline(e.weekLabel, color: const Color(0xFFB9D6D3)),
              const SizedBox(height: 6),
              Text(rupees(e.total),
                  style: const TextStyle(color: SdColors.lime, fontSize: 30, fontWeight: FontWeight.w800)),
              Text('${e.orders} orders · ${e.pieces} pieces · next payout ${e.nextPayout}',
                  style: const TextStyle(color: Color(0xFFB9D6D3), fontSize: 13)),
              const SizedBox(height: 16),
              SizedBox(
                height: 90,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final d in e.daily)
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        Container(
                          height: 64 * d.$2 / maxDay,
                          margin: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                              color: SdColors.aqua, borderRadius: BorderRadius.circular(5)),
                        ),
                        const SizedBox(height: 6),
                        Text(d.$1, style: const TextStyle(color: Color(0xFFB9D6D3), fontSize: 11.5)),
                      ]),
                    ),
                ]),
              ),
            ]),
          ),
          const SectionTitle('Breakdown'),
          SdCard(
            child: Column(children: [
              for (final l in e.lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    Expanded(child: Text(l.label)),
                    Text(rupees(l.amount),
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: l.amount < 0 ? SdColors.danger : SdColors.text)),
                  ]),
                ),
              const Divider(),
              const SizedBox(height: 6),
              Row(children: [
                const Expanded(child: Text('To be paid', style: TextStyle(fontWeight: FontWeight.w800))),
                Text(rupees(e.total), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
              ]),
            ]),
          ),
          const SizedBox(height: 12),
          ListCard(children: [
            ListRow(
              icon: Icons.history,
              title: 'Payout history',
              subtitle: 'Weekly to ${e.payoutTo}',
              onTap: () => toast(context, 'Payout history comes from the backend'),
            ),
          ]),
        ]);
      },
    );
  }
}
