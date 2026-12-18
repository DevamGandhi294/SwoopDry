import 'package:material_ui/material_ui.dart';

import '../../theme/colors.dart';
import 'earnings_tab.dart';
import 'profile_tab.dart';
import 'settings_tab.dart';
import 'vendor_orders_tab.dart';

/// Laundry bottom bar: Orders, Earnings, Settings, Profile.
class VendorShell extends StatefulWidget {
  const VendorShell({super.key});

  @override
  State<VendorShell> createState() => _VendorShellState();
}

class _VendorShellState extends State<VendorShell> {
  int _tab = 0;
  int _gen = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(index: _tab, children: [
          VendorOrdersTab(key: ValueKey('vo$_gen')),
          EarningsTab(key: ValueKey('ve$_gen')),
          const SettingsTab(),
          const ProfileTab(),
        ]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        backgroundColor: Colors.white,
        indicatorColor: SdColors.aquaSoft,
        onDestinationSelected: (i) => setState(() {
          _tab = i;
          _gen++;
        }),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.inbox_outlined), selectedIcon: Icon(Icons.inbox), label: 'Orders'),
          NavigationDestination(icon: Icon(Icons.payments_outlined), selectedIcon: Icon(Icons.payments), label: 'Earnings'),
          NavigationDestination(icon: Icon(Icons.tune_outlined), selectedIcon: Icon(Icons.tune), label: 'Settings'),
          NavigationDestination(icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: 'Profile'),
        ],
      ),
    );
  }
}
