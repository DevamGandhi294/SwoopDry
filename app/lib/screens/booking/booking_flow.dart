import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/order.dart';
import '../../state/booking_draft.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import 'count_screen.dart';

/// Opens the 4-step booking: count → photos → pickup time → pay.
/// [copyFrom] pre-fills the counts ("Book again").
Future<void> startBooking(BuildContext context, OrderSpeed speed,
    {Order? copyFrom}) async {
  final s = context.read<Session>();
  final nav = Navigator.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator(color: SdColors.lime)),
  );
  try {
    final addr = s.selectedAddress!;
    final catalog = await s.api.getPriceList();
    final status = await s.api.getServiceStatus(addr.id);
    nav.pop();
    final draft = BookingDraft(
      speed: speed == OrderSpeed.express && !status.expressAvailable
          ? OrderSpeed.standard
          : speed,
      address: addr,
      catalog: catalog,
      status: status,
      ordersPlaced: s.user?.ordersPlaced ?? 0,
      counts: copyFrom == null
          ? null
          : {for (final l in copyFrom.lines) l.itemId: l.count},
    );
    await nav.push(MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(
            value: draft, child: const CountScreen())));
  } catch (e) {
    nav.pop();
    if (context.mounted) showError(context, e);
  }
}

/// "Step 1 of 4" style header used by every booking screen.
class StepHeader extends StatelessWidget {
  const StepHeader({super.key, required this.step, required this.title, this.subtitle});
  final int step;
  final String title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            for (var i = 1; i <= 4; i++) ...[
              if (i > 1) const SizedBox(width: 5),
              Expanded(
                child: Container(
                  height: 4,
                  decoration: BoxDecoration(
                    color: i <= step ? SdColors.teal : SdColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ],
          ]),
          const SizedBox(height: 16),
          ScreenIntro(title, subtitle: subtitle),
        ],
      );
}
