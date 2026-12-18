import 'package:material_ui/material_ui.dart';

import '../../theme/colors.dart';
import 'earnings_tab.dart';
import 'profile_tab.dart';
import 'vendor_home_tab.dart';
import 'vendor_orders_tab.dart';

/// Vendor bottom bar: Home, Orders, Income, Profile (settings inside).
class VendorShell extends StatefulWidget {
  const VendorShell({super.key});

  @override
  State<VendorShell> createState() => _VendorShellState();
}

class _VendorShellState extends State<VendorShell> {
  int _tab = 0;
  int _gen = 0;

  void _go(int i) => setState(() {
        _tab = i;
        _gen++;
      });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(index: _tab, children: [
          VendorHomeTab(key: ValueKey('vh$_gen'), onSeeAllOrders: () => _go(1)),
          VendorOrdersTab(key: ValueKey('vo$_gen')),
          EarningsTab(key: ValueKey('ve$_gen')),
          const ProfileTab(),
        ]),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        backgroundColor: Colors.white,
        indicatorColor: SdColors.aquaSoft,
        onDestinationSelected: _go,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.inbox_outlined), selectedIcon: Icon(Icons.inbox), label: 'Orders'),
          NavigationDestination(icon: Icon(Icons.payments_outlined), selectedIcon: Icon(Icons.payments), label: 'Income'),
          NavigationDestination(icon: Icon(Icons.storefront_outlined), selectedIcon: Icon(Icons.storefront), label: 'Profile'),
        ],
      ),
    );
  }
}
