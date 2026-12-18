import 'package:material_ui/material_ui.dart';

import '../../theme/colors.dart';
import 'account_tab.dart';
import 'home_tab.dart';
import 'orders_tab.dart';

/// Bottom bar: Home, Orders, Account (Plans left out until the business
/// model is decided after the test weeks).
class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key});

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  int _tab = 0;
  // Bumped to make tabs reload when the user comes back to them.
  int _gen = 0;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(index: _tab, children: [
          HomeTab(key: ValueKey('h$_gen'), onOpenOrders: () => setState(() => _tab = 1)),
          OrdersTab(key: ValueKey('o$_gen')),
          const AccountTab(),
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
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Orders'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Account'),
        ],
      ),
    );
  }
}
