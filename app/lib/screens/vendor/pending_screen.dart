import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../config/app_config.dart';
import '../../models/vendor.dart';
import '../../state/session.dart';
import '../../theme/colors.dart';
import '../../widgets/common.dart';
import '../../widgets/format.dart';
import '../../widgets/timeline.dart';
import 'docs_screen.dart';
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
          rejected ? 'Your vendor sign-up needs changes' : 'Your vendor sign-up is under review',
          subtitle: rejected
              ? (v.rejectReason ?? 'Our team left a note on WhatsApp.')
              : 'Our team will call you and visit the shop. This usually takes '
                  "1–2 working days. We'll message you on WhatsApp.",
        ),
        Timeline(steps: [
          TimelineStep('Details submitted',
              subtitle: v.submittedAt == null ? null : dateTime(v.submittedAt!),
              state: StepState2.done),
          TimelineStep('Call & shop visit',
              subtitle: rejected ? 'Needs changes' : 'In progress', state: StepState2.current),
          TimelineStep('Test order'),
          TimelineStep('Live: start getting orders'),
        ]),
        const SizedBox(height: 8),
        SdCard(
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => VendorDocsScreen(vendor: v))),
          child: Row(children: [
            const IconTile(Icons.upload_file_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Add documents & bank (optional)',
                    style: TextStyle(fontWeight: FontWeight.w700)),
                Text(
                  v.docs.requiredDone || v.payoutText != 'Not added'
                      ? 'Some added · tap to update'
                      : 'Speeds up approval. Payouts need a bank account or UPI ID.',
                  style: const TextStyle(color: SdColors.muted, fontSize: 12.5),
                ),
              ]),
            ),
            const Icon(Icons.chevron_right, color: SdColors.faint),
          ]),
        ),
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
