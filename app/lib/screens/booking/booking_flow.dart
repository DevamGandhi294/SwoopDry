import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/catalog.dart';
import '../../models/order.dart';
import '../../models/user.dart';
import '../../state/booking_draft.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../auth/phone_screen.dart';
import '../customer/address_screen.dart';
import '../customer/details_screen.dart';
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
    final addr = s.selectedAddress;
    final catalog = await s.api.getPriceList();
    final status = await loadServiceStatus(s, addr?.id);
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

/// Availability for an address (or general, for guests). Falls back to
/// safe defaults so a guest can still count clothes if the call fails.
Future<ServiceStatus> loadServiceStatus(Session s, String? addressId) async {
  try {
    return await s.api.getServiceStatus(addressId);
  } catch (_) {
    if (addressId != null) rethrow;
    return ServiceStatus.fallback(DateTime.now());
  }
}

/// Before picking the pickup time: a guest logs in, then we ask for the
/// name and pickup address if they're missing. The counts and photos stay in
/// [d]. Returns false if the customer backed out.
Future<bool> ensureReadyToBook(BuildContext context, BookingDraft d) async {
  final s = context.read<Session>();
  final nav = Navigator.of(context);
  if (s.user == null) {
    final ok = await nav.push<bool>(
        MaterialPageRoute(builder: (_) => const PhoneScreen(checkout: true)));
    if (ok != true || s.user == null) return false;
  }
  if (s.user!.role != UserRole.customer) return false;
  if (!s.user!.hasProfile) {
    await nav.push<void>(MaterialPageRoute(
        builder: (_) => const DetailsScreen(editing: true, checkout: true)));
    if (!s.user!.hasProfile) return false;
  }
  if (s.addresses.isEmpty) {
    await nav.push<void>(MaterialPageRoute(builder: (_) => const AddressScreen()));
    if (s.addresses.isEmpty) return false;
  }
  final addr = d.address ?? s.selectedAddress!;
  d.setAddress(addr);
  final status = await loadServiceStatus(s, addr.id);
  final wasExpress = d.speed == OrderSpeed.express;
  d.refreshFor(status: status, ordersPlaced: s.user!.ordersPlaced);
  if (wasExpress && d.speed != OrderSpeed.express && context.mounted) {
    toast(context, 'Express is closed right now, so we switched you to Standard.');
  }
  return true;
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
