import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../data/session.dart';
import '../theme/colors.dart';
import '../widgets/common.dart';
import 'dashboard_screen.dart';
import 'laundries_screen.dart';
import 'orders_screen.dart';
import 'prices_screen.dart';
import 'settings_screen.dart';
import 'tickets_screen.dart';

enum AdminPage {
  dashboard('Dashboard', Icons.insert_chart_outlined),
  orders('Orders', Icons.receipt_long_outlined),
  laundries('Laundries', Icons.storefront_outlined),
  tickets('Support tickets', Icons.chat_bubble_outline),
  prices('Prices', Icons.currency_rupee),
  settings('Fees, hours & zones', Icons.tune);

  const AdminPage(this.label, this.icon);
  final String label;
  final IconData icon;
}

/// Lets any page jump to another page (and open an item there).
class AdminNav {
  AdminNav(this._go);
  final void Function(AdminPage page, {String? focus}) _go;
  void go(AdminPage page, {String? focus}) => _go(page, focus: focus);
}

class AdminShell extends StatefulWidget {
  const AdminShell({super.key, this.initial = AdminPage.dashboard, this.initialFocus});
  final AdminPage initial;
  final String? initialFocus;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  late AdminPage _page = widget.initial;
  late String? _focus = widget.initialFocus;
  int _visit = 0; // forces a fresh page when re-selected with a focus
  final _scaffold = GlobalKey<ScaffoldState>();

  void _go(AdminPage p, {String? focus}) {
    setState(() {
      _page = p;
      _focus = focus;
      _visit++;
    });
    if (_scaffold.currentState?.isDrawerOpen ?? false) Navigator.of(context).pop();
  }

  Widget _body() {
    final nav = AdminNav(_go);
    final key = ValueKey('${_page.name}-$_visit');
    return switch (_page) {
      AdminPage.dashboard => DashboardScreen(key: key, nav: nav),
      AdminPage.orders => OrdersScreen(key: key, nav: nav, focusOrderId: _focus),
      AdminPage.laundries => LaundriesScreen(key: key, nav: nav, focusVendorId: _focus),
      AdminPage.tickets => TicketsScreen(key: key, nav: nav),
      AdminPage.prices => PricesScreen(key: key),
      AdminPage.settings => SettingsScreen(key: key),
    };
  }

  Widget _sidebar({required bool inDrawer}) {
    final session = SessionScope.of(context);
    return Container(
      width: 240,
      color: Colors.white,
      child: SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
            child: Row(children: [
              const SdLogo(size: 38),
              const SizedBox(width: 10),
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('swoopdry', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: SdColors.night, height: 1.1)),
                Text(AdminConfig.useMock ? 'admin · demo' : 'admin',
                    style: const TextStyle(fontSize: 13, color: SdColors.muted, fontWeight: FontWeight.w600)),
              ]),
            ]),
          ),
          for (final p in AdminPage.values) _NavItem(page: p, selected: p == _page, onTap: () => _go(p)),
          const Spacer(),
          const Divider(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.only(left: 12, bottom: 4),
                child: Text(
                  session.usingToken ? 'Signed in with admin token' : 'Signed in as ${session.username}',
                  style: const TextStyle(fontSize: 12.5, color: SdColors.muted),
                ),
              ),
              if (!session.usingToken)
                TextButton.icon(
                  style: TextButton.styleFrom(alignment: Alignment.centerLeft, foregroundColor: SdColors.muted),
                  onPressed: () => showDialog<void>(context: context, builder: (_) => const ChangePasswordDialog()),
                  icon: const Icon(Icons.key_outlined, size: 20),
                  label: const Text('Change password'),
                ),
              TextButton.icon(
                style: TextButton.styleFrom(alignment: Alignment.centerLeft, foregroundColor: SdColors.muted),
                onPressed: () async {
                  if (await confirm(context, title: 'Sign out?', ok: 'Sign out')) await session.signOut(server: true);
                },
                icon: const Icon(Icons.logout, size: 20),
                label: const Text('Sign out'),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 980;
    final content = SelectionArea(child: _body());
    if (wide) {
      return Scaffold(
        key: _scaffold,
        body: Row(children: [
          _sidebar(inDrawer: false),
          const VerticalDivider(width: 1),
          Expanded(child: content),
        ]),
      );
    }
    return Scaffold(
      key: _scaffold,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.white,
        title: Row(children: [const SdLogo(size: 28), const SizedBox(width: 10), Text(_page.label)]),
      ),
      drawer: Drawer(width: 240, child: _sidebar(inDrawer: true)),
      body: content,
    );
  }
}

class _NavItem extends StatelessWidget {
  const _NavItem({required this.page, required this.selected, required this.onTap});
  final AdminPage page;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : SdColors.text;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        color: selected ? SdColors.teal : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(children: [
              Icon(page.icon, size: 20, color: selected ? Colors.white : SdColors.muted),
              const SizedBox(width: 12),
              Text(page.label, style: TextStyle(color: fg, fontWeight: selected ? FontWeight.w700 : FontWeight.w600, fontSize: 14.5)),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Scrollable page body with the standard padding.
class PageScroll extends StatelessWidget {
  const PageScroll({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.sizeOf(context).width >= 980 ? 32.0 : 16.0;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(pad, pad, pad, 48),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

class ChangePasswordDialog extends StatefulWidget {
  const ChangePasswordDialog({super.key});
  @override
  State<ChangePasswordDialog> createState() => _ChangePasswordDialogState();
}

class _ChangePasswordDialogState extends State<ChangePasswordDialog> {
  final _cur = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  String? _error;
  bool _busy = false;

  Future<void> _save() async {
    if (_next.text.length < 8) {
      setState(() => _error = 'New password must be at least 8 characters');
      return;
    }
    if (_next.text != _again.text) {
      setState(() => _error = 'The new passwords are different');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await context.api.changePassword(_cur.text, _next.text);
      if (!mounted) return;
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changed. Other computers were signed out.')));
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    InputDecoration d(String l) => InputDecoration(labelText: l);
    return AlertDialog(
      title: const Text('Change password', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 19)),
      content: SizedBox(
        width: 380,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _cur, obscureText: true, autofocus: true, decoration: d('Current password')),
          const SizedBox(height: 10),
          TextField(controller: _next, obscureText: true, decoration: d('New password (8+ characters)')),
          const SizedBox(height: 10),
          TextField(controller: _again, obscureText: true, onSubmitted: (_) => _save(), decoration: d('New password again')),
          if (_error != null) Padding(padding: const EdgeInsets.only(top: 10), child: Text(_error!, style: const TextStyle(color: SdColors.danger))),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Back')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('Change password')),
      ],
    );
  }
}
