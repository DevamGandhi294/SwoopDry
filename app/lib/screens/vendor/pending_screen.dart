import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../models/vendor.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import '../../widgets/timeline.dart';
import 'signup_screen.dart';

/// V3 · Pending approval. Stays here until the admin approves.
class VendorPendingScreen extends StatelessWidget {
  const VendorPendingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<Session>();
    final v = s.vendor!;
    final rejected = v.status == VendorStatus.rejected;
    return Scaffold(
      appBar: AppBar(actions: [
        IconButton(tooltip: 'Refresh', onPressed: s.refreshVendor, icon: const Icon(Icons.refresh)),
        TextButton(onPressed: s.logout, child: const Text('Log out')),
      ]),
      body: ListView(padding: const EdgeInsets.fromLTRB(24, 0, 24, 24), children: [
        Align(
          alignment: Alignment.centerLeft,
          child: IconTile(rejected ? Icons.error_outline : Icons.hourglass_top_rounded,
              bg: rejected ? SdColors.dangerSoft : SdColors.limeSoft,
              fg: rejected ? SdColors.danger : SdColors.teal),
        ),
        const SizedBox(height: 16),
        ScreenIntro(
          rejected ? 'Your laundry needs changes' : 'Your laundry is under review',
          subtitle: rejected
              ? (v.rejectReason ?? 'Our team left a note on WhatsApp.')
              : 'Our team checks your documents and may visit the shop. This usually takes '
                  "1–2 working days. We'll message you on WhatsApp.",
        ),
        Timeline(steps: [
          TimelineStep('Details submitted',
              subtitle: v.submittedAt == null ? null : dateTime(v.submittedAt!),
              state: StepState2.done),
          TimelineStep('Documents check',
              subtitle: rejected ? 'Needs changes' : 'In progress', state: StepState2.current),
          TimelineStep('Shop visit & test order'),
          TimelineStep('Live: start getting orders'),
        ]),
        if (s.demo != null)
          DemoButton(
            label: 'approve as admin',
            onTap: () async {
              s.setVendor(await s.demo!.approveVendor());
            },
          ),
      ]),
      bottomNavigationBar: BottomActions(children: [
        FilledButton(
          onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => VendorSignupScreen(existing: v))),
          child: Text(rejected ? 'Fix and resubmit' : 'Edit my details'),
        ),
        OutlinedButton.icon(
          onPressed: () => toast(context, 'WhatsApp ${AppConfig.supportWhatsApp}'),
          icon: const Icon(Icons.chat_outlined),
          label: const Text('Talk to Swoopdry on WhatsApp'),
        ),
      ]),
    );
  }
}
