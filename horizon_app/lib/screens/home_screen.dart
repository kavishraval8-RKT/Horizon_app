import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../theme.dart';
import '../services/horizon_service.dart';
import '../widgets/attendance_overview.dart';
import 'account_screen.dart';
import 'team_members_screen.dart';
import 'inventory_screen.dart';
import 'progress_screen.dart';
import 'requests_screen.dart';
import 'return_parts_screen.dart';
import 'admin_ledger_screen.dart';
import 'services_screen.dart';
import '../update_check.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _currentIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) checkForUpdate(context);
    });
  }

  @override
  Widget build(BuildContext context) {
    final tabs = [
      (
        'Home',
        Icons.home_outlined,
        Icons.home,
        _MemberHome(onProgress: () => _select(2), onRequests: () => _select(3)),
      ),
      (
        'Inventory',
        Icons.inventory_2_outlined,
        Icons.inventory_2,
        const InventoryScreen(),
      ),
      (
        'Progress',
        Icons.insights_outlined,
        Icons.insights,
        const ProgressScreen(),
      ),
      (
        'Requests',
        Icons.shopping_cart_outlined,
        Icons.shopping_cart,
        const RequestsScreen(),
      ),
      (
        'More',
        Icons.grid_view_outlined,
        Icons.grid_view_rounded,
        _MoreScreen(),
      ),
    ];
    final index = _currentIndex.clamp(0, tabs.length - 1);
    final wide = MediaQuery.sizeOf(context).width >= 840;

    Widget destinationIcon(IconData icon, {bool selected = false}) =>
        FocusOutline(
          color: selected ? C.p.onAccent : C.accent,
          child: SizedBox.square(dimension: 30, child: Icon(icon)),
        );

    return Scaffold(
      body: Row(
        children: [
          if (wide)
            SafeArea(
              right: false,
              child: NavigationRail(
                minExtendedWidth: 176,
                extended: true,
                scrollable: true,
                leading: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 20),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconTile(
                        Icons.rocket_launch_outlined,
                        C.accent,
                        size: 34,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Horizon',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ],
                  ),
                ),
                selectedIndex: index,
                onDestinationSelected: _select,
                destinations: [
                  for (final (label, icon, selectedIcon, _) in tabs)
                    NavigationRailDestination(
                      icon: destinationIcon(icon),
                      selectedIcon: destinationIcon(
                        selectedIcon,
                        selected: true,
                      ),
                      label: Text(label),
                    ),
                ],
              ),
            ),
          if (wide) VerticalDivider(color: C.line, width: 1),
          Expanded(
            key: const ValueKey('destination'),
            child: AnimatedSwitcher(
              duration: motion(context, 180),
              child: KeyedSubtree(
                key: ValueKey(tabs[index].$1),
                child: tabs[index].$4,
              ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: wide
          ? null
          : DecoratedBox(
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: C.line)),
              ),
              child: NavigationBar(
                selectedIndex: index,
                onDestinationSelected: _select,
                animationDuration: motion(context, 180),
                destinations: [
                  for (final (label, icon, selectedIcon, _) in tabs)
                    NavigationDestination(
                      icon: destinationIcon(icon),
                      selectedIcon: destinationIcon(
                        selectedIcon,
                        selected: true,
                      ),
                      label: label,
                    ),
                ],
              ),
            ),
    );
  }

  void _select(int next) {
    if (next == _currentIndex) return;
    HapticFeedback.selectionClick();
    setState(() => _currentIndex = next);
  }
}

class _MemberHome extends StatefulWidget {
  const _MemberHome({required this.onProgress, required this.onRequests});

  final VoidCallback onProgress;
  final VoidCallback onRequests;

  @override
  State<_MemberHome> createState() => _MemberHomeState();
}

class _MemberHomeState extends State<_MemberHome> {
  final _horizon = HorizonService();
  late var _checkedOut = _horizon.currentHoldings();
  late final Future<List<HorizonRecord>> _requests = _recent(
    'procurement_requests',
    'requested_by',
    'id,item_name,status,updated',
    order: 'updated',
    limit: 3,
  );
  late final Future<List<HorizonRecord>> _progress = _recent(
    'progress_reports',
    'user_id',
    'id,tasks_completed,created',
    limit: 1,
  );

  Future<List<HorizonRecord>> _recent(
    String table,
    String owner,
    String columns, {
    String order = 'created',
    required int limit,
  }) {
    final user = _horizon.currentUser;
    if (user == null) return Future.value(const []);
    return _horizon.rows(
      table,
      select: columns,
      equals: {owner: user.id},
      order: order,
      ascending: false,
      limit: limit,
    );
  }

  String _date(HorizonRecord record, String key) => DateFormat.yMMMd().format(
    DateTime.parse(record.getStringValue(key)).toLocal(),
  );

  Widget _cardPair(Widget first, Widget second) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 680 ||
          MediaQuery.textScalerOf(context).scale(16) > 22) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [first, const SizedBox(height: 16), second],
        );
      }
      return IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: first),
            const SizedBox(width: 16),
            Expanded(child: second),
          ],
        ),
      );
    },
  );

  Widget _profileHeader(
    BuildContext context, {
    required String name,
    required String email,
  }) {
    Future<void> editProfile() async {
      await Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => const AccountScreen()));
      if (mounted) setState(() {});
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact =
                constraints.maxWidth < 480 ||
                MediaQuery.textScalerOf(context).scale(16) > 20;
            return Row(
              children: [
                IconTile(Icons.person_outline, C.accent, size: 42),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Semantics(
                        header: true,
                        child: Text(
                          name.isEmpty ? 'My profile' : name,
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Wrap(
                        spacing: 10,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          if (email.isNotEmpty)
                            Text(email, style: TextStyle(color: C.muted)),
                          StatusTag(
                            _horizon.isAdmin ? 'Administrator' : 'Team member',
                            C.muted,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (compact)
                  IconButton(
                    tooltip: 'Edit profile',
                    onPressed: editProfile,
                    icon: const Icon(Icons.edit_outlined),
                    style: IconButton.styleFrom(
                      minimumSize: const Size.square(48),
                    ),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: editProfile,
                    icon: const Icon(Icons.edit_outlined, size: 17),
                    label: const Text('Edit profile'),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _activity<T>({
    required String title,
    required IconData icon,
    required Color tone,
    required Future<List<T>> records,
    required String empty,
    required String action,
    required VoidCallback onOpen,
    required Widget Function(T) entry,
    int? visibleLimit,
  }) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconTile(icon, tone, size: 36),
              const SizedBox(width: 10),
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          FutureBuilder(
            future: records,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return LinearProgressIndicator(
                  semanticsLabel: 'Loading $title',
                );
              }
              if (snapshot.hasError) {
                return Text(
                  friendlyError(snapshot.error!),
                  style: TextStyle(color: C.danger),
                );
              }
              final rows = snapshot.data ?? const [];
              if (rows.isEmpty) {
                return Text(empty, style: TextStyle(color: C.muted));
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final row in rows.take(visibleLimit ?? rows.length))
                    entry(row),
                  if (visibleLimit != null && rows.length > visibleLimit)
                    Text(
                      '${rows.length - visibleLimit} more in the return list',
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onOpen,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward, size: 16),
            label: Text(action),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final horizon = HorizonService();
    final user = horizon.currentUser;
    final name = user?.getStringValue('name').trim() ?? '';
    final email = user?.getStringValue('email') ?? '';
    return Scaffold(
      appBar: AppBar(title: const Text('Home')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
            children: [
              _profileHeader(context, name: name, email: email),
              const SizedBox(height: 16),
              _cardPair(
                const AttendanceOverview(),
                _activity(
                  title: 'Checked out to me',
                  icon: Icons.inventory_2_outlined,
                  tone: C.accent,
                  records: _checkedOut,
                  empty: 'You don’t have any items checked out.',
                  action: 'View and return items',
                  visibleLimit: 3,
                  onOpen: () async {
                    final result = await Navigator.of(context).push<String>(
                      MaterialPageRoute(
                        builder: (_) => const ReturnPartsScreen(),
                      ),
                    );
                    if (!context.mounted) return;
                    if (result != null) {
                      ScaffoldMessenger.of(
                        context,
                      ).showSnackBar(SnackBar(content: Text(result)));
                    }
                    setState(() => _checkedOut = _horizon.currentHoldings());
                  },
                  entry: (held) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      '${held.item.getStringValue('name')} · ${held.quantity} ${held.quantity == 1 ? 'unit' : 'units'}',
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _cardPair(
                _activity(
                  title: 'My requests',
                  icon: Icons.receipt_long_outlined,
                  tone: C.p.mechanical,
                  records: _requests,
                  empty: 'You haven’t submitted any requests yet.',
                  action: 'Open requests',
                  onOpen: widget.onRequests,
                  entry: (row) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(row.getStringValue('item_name')),
                        Text(
                          '${row.getStringValue('status')} · ${_date(row, 'updated')}',
                          style: TextStyle(color: C.muted),
                        ),
                      ],
                    ),
                  ),
                ),
                _activity(
                  title: 'My progress',
                  icon: Icons.insights_outlined,
                  tone: C.p.avionics,
                  records: _progress,
                  empty: 'You haven’t submitted a progress report yet.',
                  action: 'Open progress',
                  onOpen: widget.onProgress,
                  entry: (row) => Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _date(row, 'created'),
                        style: TextStyle(color: C.muted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        row.getStringValue('tasks_completed'),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MoreScreen extends StatelessWidget {
  const _MoreScreen();

  Widget _appearanceIcon(IconData icon, ThemeMode mode) => FocusOutline(
    color: themeMode.value == mode ? C.p.onAccent : C.accent,
    child: SizedBox.square(dimension: 24, child: Icon(icon, size: 18)),
  );

  @override
  Widget build(BuildContext context) {
    final user = HorizonService().currentUser;
    final name = user?.getStringValue('name') ?? '';

    Widget row(
      IconData icon,
      Color tone,
      String title,
      String subtitle,
      VoidCallback onTap, {
      Color? color,
    }) => Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: FocusInkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          child: Row(
            children: [
              IconTile(icon, tone),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 16,
                        color: color ?? C.text,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(color: C.muted, fontSize: 13),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_right, color: color ?? C.muted),
            ],
          ),
        ),
      ),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('More')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          if (HorizonService().isAdmin)
            row(
              Icons.person_add_alt_1_outlined,
              C.accent,
              'Team members',
              'Add members and manage profile status',
              () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const TeamMembersScreen(),
                ),
              ),
            ),
          if (HorizonService().isAdmin)
            row(
              Icons.receipt_long_outlined,
              C.muted,
              'Ledger',
              'Review stock activity',
              () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AdminLedgerScreen(),
                ),
              ),
            ),
          row(
            Icons.event_available_outlined,
            C.ok,
            'Services',
            'Book shared equipment',
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ServicesScreen()),
            ),
          ),
          row(
            Icons.person_outline,
            C.accent,
            'Account',
            name.isNotEmpty
                ? name
                : (user?.getStringValue('email') ?? 'Details and password'),
            () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AccountScreen()),
            ),
          ),
          const SectionTitle('Appearance'),
          SegmentedButton<ThemeMode>(
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: C.accent,
              selectedForegroundColor: C.p.onAccent,
              side: BorderSide(color: C.outline),
              foregroundColor: C.text,
              shape: const RoundedRectangleBorder(
                borderRadius: Corners.control,
              ),
            ),
            segments: [
              ButtonSegment(
                value: ThemeMode.system,
                icon: _appearanceIcon(
                  Icons.brightness_auto_outlined,
                  ThemeMode.system,
                ),
                label: const Text('System'),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                icon: _appearanceIcon(Icons.dark_mode_outlined, ThemeMode.dark),
                label: const Text('Dark'),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                icon: _appearanceIcon(
                  Icons.light_mode_outlined,
                  ThemeMode.light,
                ),
                label: const Text('Light'),
              ),
            ],
            selected: {themeMode.value},
            onSelectionChanged: (s) => setThemeMode(s.first),
          ),
          const SizedBox(height: 24),
          row(
            Icons.logout,
            C.danger,
            'Log out',
            'Sign out of this device',
            HorizonService().logout,
            color: C.danger,
          ),
        ],
      ),
    );
  }
}
