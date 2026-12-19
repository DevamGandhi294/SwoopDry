import 'package:material_ui/material_ui.dart';

import '../config.dart';
import '../data/models.dart';
import '../data/session.dart';
import '../theme/colors.dart';
import '../util/format.dart';
import '../widgets/common.dart';
import 'shell.dart';

class _DashData {
  _DashData(this.stats, this.orders, this.vendors, this.tickets, this.waitlist);
  final AdminStats stats;
  final List<AdminOrder> orders;
  final List<Vendor> vendors;
  final List<Ticket> tickets;
  final List<WaitlistEntry> waitlist;
}

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key, required this.nav});
  final AdminNav nav;

  Future<_DashData> _load(BuildContext context) async {
    final api = context.api;
    final r = await Future.wait([api.stats(), api.orders(), api.vendors(), api.tickets(), api.waitlist()]);
    return _DashData(r[0] as AdminStats, r[1] as List<AdminOrder>, r[2] as List<Vendor>, r[3] as List<Ticket>, r[4] as List<WaitlistEntry>);
  }

  @override
  Widget build(BuildContext context) {
    return AsyncView<_DashData>(
      load: () => _load(context),
      refreshEvery: AdminConfig.refreshEvery,
      builder: (context, d, reload) => _Dashboard(d: d, nav: nav, reload: reload),
    );
  }
}

class _Alert {
  _Alert(this.level, this.title, this.detail, this.action, this.onTap);
  final int level; // 0 red, 1 orange, 2 grey
  final String title;
  final String detail;
  final String action;
  final VoidCallback onTap;
}

class _Dashboard extends StatelessWidget {
  const _Dashboard({required this.d, required this.nav, required this.reload});
  final _DashData d;
  final AdminNav nav;
  final Future<void> Function() reload;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = d.orders.where((o) => o.createdAt != null && sameDay(o.createdAt!, now)).toList();
    final todayPaid = today.where((o) => o.status != 'cancelled').toList();
    final revenue = todayPaid.fold<int>(0, (s, o) => s + o.total);
    final active = d.orders.where((o) => o.active).toList();
    final late = active.where((o) => o.promisedBy != null && o.promisedBy!.isBefore(now)).toList();
    final pending = d.vendors.where((v) => v.status == 'pending').toList();
    final openTickets = d.tickets.where((t) => t.open).toList();

    final alerts = <_Alert>[
      for (final o in d.orders.where((o) => o.needsAttention != null || (o.countMismatch && o.active)))
        _Alert(
          o.needsAttention != null ? 0 : 1,
          '${o.alertTitle} · ${o.id}${o.express ? ' (Express)' : ''}',
          [
            o.customerName ?? 'Customer',
            o.areaName,
            if (o.laundryName != null) o.laundryName!,
            ago(o.createdAt),
          ].where((e) => e.isNotEmpty).join(' · '),
          o.status == 'awaitingLaundry' ? 'Assign' : 'Open',
          () => nav.go(AdminPage.orders, focus: o.id),
        ),
      for (final o in late.where((o) => !o.needsAction))
        _Alert(
          1,
          'Running late · ${o.id}',
          'Due ${when(o.promisedBy)}, still "${statusLabel(o.status)}"${o.laundryName == null ? '' : ' · ${o.laundryName}'}',
          'Open',
          () => nav.go(AdminPage.orders, focus: o.id),
        ),
      for (final t in openTickets)
        _Alert(
          1,
          '${t.typeLabel} · ${t.orderId}',
          '${t.source == 'vendor' ? 'From laundry' : 'From customer'} · ${ago(t.createdAt)}',
          'View',
          () => nav.go(AdminPage.tickets),
        ),
      for (final v in pending)
        _Alert(
          2,
          'New laundry waiting · ${v.shopName}',
          '${v.area.isEmpty ? 'No area' : v.area} · submitted ${ago(v.submittedAt)}',
          'Review',
          () => nav.go(AdminPage.laundries, focus: v.id),
        ),
    ]..sort((a, b) => a.level.compareTo(b.level));

    final byStatus = <String, int>{for (final o in d.orders) o.status: 0};
    for (final o in d.orders) {
      byStatus[o.status] = byStatus[o.status]! + 1;
    }
    // Delivered count = today's deliveries only.
    final deliveredToday = d.orders
        .where(
          (o) =>
              o.status == 'delivered' &&
              (o.timestamps['delivered'] ?? o.createdAt) != null &&
              sameDay(o.timestamps['delivered'] ?? o.createdAt!, now),
        )
        .length;

    final w = MediaQuery.sizeOf(context).width;
    final stats = [
      StatCard(
        label: 'Orders today',
        value: '${today.length}',
        note: '${today.where((o) => o.express).length} Express · ${active.length} in progress',
        onTap: () => nav.go(AdminPage.orders),
      ),
      StatCard(
        label: 'Revenue today',
        value: rupees(revenue),
        note: todayPaid.isEmpty ? 'No orders yet' : 'Avg order ${rupees(revenue / todayPaid.length)}',
      ),
      StatCard(
        label: 'Needs attention',
        value: '${alerts.where((a) => a.level < 2).length}',
        note: alerts.any((a) => a.level == 0) ? '${alerts.where((a) => a.level == 0).length} to handle now' : 'All good',
        noteColor: alerts.any((a) => a.level == 0) ? SdColors.danger : SdColors.leaf,
      ),
      StatCard(
        label: 'Laundries',
        value:
            '${d.vendors.where((v) => v.status == 'approved' && v.punchedIn).length} / ${d.vendors.where((v) => v.status == 'approved').length}',
        note: pending.isEmpty ? 'online now' : 'online now · ${pending.length} waiting approval',
        noteColor: pending.isEmpty ? SdColors.muted : SdColors.warn,
        onTap: () => nav.go(AdminPage.laundries),
      ),
    ];

    final alertsPanel = Panel(
      title: 'Alerts',
      trailing: IconButton(
        tooltip: 'Refresh',
        onPressed: reload,
        icon: const Icon(Icons.refresh, color: SdColors.muted),
      ),
      child: alerts.isEmpty
          ? const EmptyNote('Nothing needs you right now.', icon: Icons.check_circle_outline)
          : Column(children: [for (final a in alerts) _AlertRow(a)]),
    );

    final stagesPanel = Panel(
      title: 'Orders by stage',
      child: Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final e in stageBuckets.entries)
            _StageTile(
              label: e.key == 'Delivered' ? 'Delivered today' : e.key,
              n: e.key == 'Delivered' ? deliveredToday : e.value.fold(0, (s, st) => s + (byStatus[st] ?? 0)),
              color: switch (e.key) {
                'Finding laundry' => SdColors.warnSoft,
                'Ready' => SdColors.limeSoft,
                'Delivered' => SdColors.bg,
                _ => SdColors.aquaSoft,
              },
              onTap: () => nav.go(AdminPage.orders, focus: 'status:${e.value.first}'),
            ),
        ],
      ),
    );

    final approved = d.vendors.where((v) => v.status == 'approved').toList();
    final capacityPanel = Panel(
      title: 'Laundries today',
      child: approved.isEmpty
          ? const EmptyNote('No approved laundry yet.')
          : Column(
              children: [
                const _Row(cells: ['LAUNDRY', 'LOAD', 'EXPRESS', 'STATUS'], header: true),
                for (final v in approved) _vendorRow(v, active),
              ],
            ),
    );

    final users = d.stats.usersByRole;
    final morePanel = Panel(
      title: 'Customers & waitlist',
      child: Column(
        children: [
          KV('Customers', '${users['customer'] ?? 0}', labelWidth: 200),
          KV('Laundry accounts', '${users['laundry'] ?? 0}', labelWidth: 200),
          KV('Not signed up yet', '${users['none'] ?? 0}', labelWidth: 200),
          KV('Waitlist (outside zones)', '${d.waitlist.length}', labelWidth: 200),
          if (d.waitlist.isNotEmpty) KV('Latest asks', d.waitlist.take(4).map((w) => w.name).join(', '), labelWidth: 200),
        ],
      ),
    );

    final twoCol = w >= 1280;
    return PageScroll(
      children: [
        PageHeader('Today · ${longDate(now)}', subtitle: 'Refreshes every 30 seconds'),
        LayoutBuilder(
          builder: (context, c) {
            final cols = c.maxWidth >= 900 ? 4 : (c.maxWidth >= 340 ? 2 : 1);
            const gap = 14.0;
            final cw = (c.maxWidth - gap * (cols - 1)) / cols;
            return Wrap(
              spacing: gap,
              runSpacing: gap,
              children: [for (final s in stats) SizedBox(width: cw, child: s)],
            );
          },
        ),
        const SizedBox(height: 18),
        if (twoCol)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(flex: 3, child: Column(children: [alertsPanel, const SizedBox(height: 18), stagesPanel])),
              const SizedBox(width: 18),
              Expanded(flex: 2, child: Column(children: [capacityPanel, const SizedBox(height: 18), morePanel])),
            ],
          )
        else ...[
          alertsPanel,
          const SizedBox(height: 18),
          stagesPanel,
          const SizedBox(height: 18),
          capacityPanel,
          const SizedBox(height: 18),
          morePanel,
        ],
      ],
    );
  }

  Widget _vendorRow(Vendor v, List<AdminOrder> active) {
    final mine = active.where((o) => o.vendorId == v.id).toList();
    final load = mine.fold<int>(0, (s, o) => s + o.pieces);
    final expressUsed = mine.where((o) => o.express).length;
    final h = v.hoursFor(DateTime.now().weekday);
    final Widget status = !v.punchedIn
        ? Pill.grey(h == null ? 'Closed today' : 'Offline')
        : load >= v.capacityPieces * 0.9
        ? Pill.warn('Nearly full')
        : Pill.ok('Online');
    return InkWell(
      onTap: () => nav.go(AdminPage.laundries, focus: v.id),
      child: _Row(
        cells: [v.shopName, '$load / ${v.capacityPieces} pcs', v.express ? '$expressUsed / ${v.expressSlots}' : 'off'],
        trailing: status,
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.cells, this.header = false, this.trailing});
  final List<String> cells;
  final bool header;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final style = header
        ? const TextStyle(fontSize: 11.5, letterSpacing: 0.6, fontWeight: FontWeight.w700, color: SdColors.muted)
        : const TextStyle(fontSize: 14, color: SdColors.text);
    final flexes = [5, 3, 2, 2];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: SdColors.border)),
      ),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(
              flex: flexes[i],
              child: Text(cells[i], style: style, overflow: TextOverflow.ellipsis),
            ),
          if (trailing != null)
            Expanded(
              flex: flexes[3],
              child: Align(alignment: Alignment.centerLeft, child: trailing),
            ),
        ],
      ),
    );
  }
}

class _AlertRow extends StatelessWidget {
  const _AlertRow(this.a);
  final _Alert a;

  @override
  Widget build(BuildContext context) {
    final dot = [SdColors.danger, SdColors.warn, SdColors.muted][a.level];
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: SdColors.border)),
      ),
      child: Row(
        children: [
          Container(
            width: 9,
            height: 9,
            decoration: BoxDecoration(color: dot, shape: BoxShape.circle),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  a.title,
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5, color: SdColors.night),
                ),
                const SizedBox(height: 2),
                Text(a.detail, style: const TextStyle(color: SdColors.muted, fontSize: 13)),
              ],
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton(onPressed: a.onTap, child: Text(a.action)),
        ],
      ),
    );
  }
}

class _StageTile extends StatelessWidget {
  const _StageTile({required this.label, required this.n, required this.color, required this.onTap});
  final String label;
  final int n;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: SizedBox(
          width: 118,
          height: 96,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                '$n',
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: SdColors.night),
              ),
              const SizedBox(height: 4),
              Text(
                label,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: SdColors.text),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
