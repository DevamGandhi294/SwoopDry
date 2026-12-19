import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import 'screens/auth/phone_screen.dart';
import 'screens/auth/role_screen.dart';
import 'screens/auth/splash_screen.dart';
import 'screens/customer/address_screen.dart';
import 'screens/customer/customer_shell.dart';
import 'screens/customer/details_screen.dart';
import 'screens/vendor/pending_screen.dart';
import 'screens/vendor/signup_screen.dart';
import 'screens/vendor/vendor_shell.dart';
import 'state/session.dart';
import 'theme/theme.dart';
import 'widgets/web_app_banner.dart';

class SwoopdryApp extends StatelessWidget {
  const SwoopdryApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Swoopdry',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // Web only: "Add to Home Screen" hint for iPhone + push opt-in.
      builder: (context, child) => WebAppBanner(child: child ?? const SizedBox()),
      home: const RootSwitch(),
    );
  }
}

/// Shows the right flow for the session's stage. Each stage gets its own
/// Navigator key so pushing screens inside one flow stays local to it.
class RootSwitch extends StatelessWidget {
  const RootSwitch({super.key});

  @override
  Widget build(BuildContext context) {
    final stage = context.select<Session, AppStage>((s) => s.stage);
    final Widget page = switch (stage) {
      AppStage.loading => const SplashScreen(),
      AppStage.signedOut => const PhoneScreen(),
      AppStage.chooseRole => const RoleScreen(),
      AppStage.customerProfile => const DetailsScreen(),
      AppStage.customerAddress => const AddressScreen(firstTime: true),
      AppStage.customerHome => const CustomerShell(),
      AppStage.vendorOnboarding => const VendorSignupScreen(),
      AppStage.vendorPending => const VendorPendingScreen(),
      AppStage.vendorHome => const VendorShell(),
    };
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 250),
      child: KeyedSubtree(key: ValueKey(stage), child: page),
    );
  }
}
