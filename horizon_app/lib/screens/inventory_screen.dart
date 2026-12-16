import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../services/horizon_service.dart';
import '../theme.dart';
import 'bulk_checkout_screen.dart';
import 'category_screen.dart';
import 'return_parts_screen.dart';
import 'inventory_list_screen.dart';

/// Inventory home: search, stock readouts, departments, and what's running low.
class InventoryScreen extends StatefulWidget {
  const InventoryScreen({super.key});

  @override
  State<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends State<InventoryScreen> {
  static const _departments = [
    ('Avionics', 'Electronics, sensors, flight computers'),
    ('Mechanical', 'Structures, fasteners, tooling'),
  ];

  final _horizon = HorizonService();
  final _search = TextEditingController();
  List<HorizonRecord> _items = [];
  bool _loading = true;
  String? _error; // set when the last load failed

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final items = await _horizon.rows(
        'inventory',
        equals: {'archived': false},
        order: 'name',
        select: 'id,name,department,category,available_quantity,total_quantity',
      );
      if (mounted) {
        setState(() {
          _items = items;
          _error = null;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = friendlyError(e));
      // Already showing data from earlier: keep it on screen and just say the refresh failed
      if (_items.isNotEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text("Couldn't refresh. $_error"),
            backgroundColor: C.dangerFill,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static int _avail(HorizonRecord r) => r.getIntValue('available_quantity');
  static int _total(HorizonRecord r) => r.getIntValue('total_quantity');
  static bool _out(HorizonRecord r) => _avail(r) <= 0;
  static bool _low(HorizonRecord r) =>
      !_out(r) && _avail(r) * 4 <= _total(r); // ≤ 25% left

  Future<void> _open(Widget screen) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    if (mounted) _load();
  }

  Future<void> _bulkCheckout() => _openFlow(const BulkCheckoutScreen());
  Future<void> _returnParts() => _openFlow(const ReturnPartsScreen());

  /// Opens a checkout/return screen; it pops with a confirmation message on success.
  Future<void> _openFlow(Widget screen) async {
    final done = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => screen),
    );
    if (!mounted) return;
    if (done != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(done)));
    }
    _load();
  }

  void _openItem(HorizonRecord r) {
    final category = r.getStringValue('category');
    _open(
      InventoryListScreen(
        department: r.getStringValue('department'),
        category: category.isEmpty ? 'Uncategorized' : category,
      ),
    );
  }

  Widget _gauge(BuildContext context) {
    final out = _items.where(_out).length;
    final low = _items.where(_low).length;
    final ok = _items.length - out - low;
    final headline = _items.isEmpty
        ? 'No parts yet'
        : (out + low == 0
              ? 'All ${_items.length} parts in stock'
              : '${out + low} of ${_items.length} parts need restock');

    Widget legend(IconData icon, Color color, int n, String label) =>
        StatusTag('$n $label', color, icon: icon);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Stock overview',
              style: Theme.of(
                context,
              ).textTheme.labelLarge?.copyWith(color: C.muted),
            ),
            const SizedBox(height: 6),
            Text(
              headline,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            HealthBar(ok: ok, low: low, out: out, okColor: C.ok, height: 8),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                legend(Icons.check_circle_outline, C.ok, ok, 'in stock'),
                legend(Icons.trending_down, C.warn, low, 'low'),
                legend(Icons.remove_circle_outline, C.danger, out, 'out'),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _itemRow(HorizonRecord r) {
    final out = _out(r);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: FocusInkWell(
        onTap: () => _openItem(r),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          child: Row(
            children: [
              IconTile(
                categoryIcon(
                  r.getStringValue('category').isEmpty
                      ? 'uncategorized'
                      : r.getStringValue('category'),
                ),
                C.dept(r.getStringValue('department')),
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      r.getStringValue('name'),
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [
                        r.getStringValue('department'),
                        r.getStringValue('category'),
                      ].where((s) => s.isNotEmpty).join(' · '),
                      style: TextStyle(color: C.muted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              Text(
                '${_avail(r)}',
                style: mono.copyWith(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: out ? C.danger : (_low(r) ? C.warn : C.text),
                ),
              ),
              Text(' / ${_total(r)}', style: mono.copyWith(color: C.muted)),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final horizontalPadding = math.max(
      16.0,
      (MediaQuery.sizeOf(context).width - 1000) / 2,
    );
    final query = _search.text.trim().toLowerCase();
    final loadFailed = _error != null && _items.isEmpty;
    final results = query.isEmpty
        ? const <HorizonRecord>[]
        : _items
              .where(
                (r) => r.getStringValue('name').toLowerCase().contains(query),
              )
              .toList();
    final lowList = _items.where((r) => _out(r) || _low(r)).toList()
      ..sort(
        (a, b) => (_avail(a) / (_total(a) == 0 ? 1 : _total(a))).compareTo(
          _avail(b) / (_total(b) == 0 ? 1 : _total(b)),
        ),
      );

    return Scaffold(
      appBar: AppBar(title: const Text('Inventory')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  20,
                  horizontalPadding,
                  28,
                ),
                children: [
                  TextField(
                    controller: _search,
                    enabled: !loadFailed,
                    decoration: InputDecoration(
                      labelText: 'Search parts',
                      prefixIcon: Icon(Icons.search, color: C.muted, size: 20),
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: _search.clear,
                            ),
                    ),
                  ),
                  if (query.isNotEmpty && !loadFailed) ...[
                    SectionTitle('Results', trailing: '${results.length}'),
                    if (results.isEmpty)
                      Text(
                        'No part matches "${_search.text.trim()}".',
                        style: TextStyle(color: C.muted),
                      ),
                    for (final r in results) _itemRow(r),
                  ] else if (loadFailed) ...[
                    // Never show "No parts / all stocked" when we simply couldn't ask
                    const SizedBox(height: 48),
                    Icon(Icons.cloud_off_outlined, size: 44, color: C.muted),
                    const SizedBox(height: 16),
                    Text(
                      "Can't reach Horizon",
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: C.muted),
                    ),
                    const SizedBox(height: 20),
                    Center(
                      child: SubmitButton(
                        onPressed: _load,
                        child: const Text('Try again'),
                      ),
                    ),
                  ] else ...[
                    const SizedBox(height: 16),
                    _gauge(context),
                    const SizedBox(height: 16),
                    OverflowBar(
                      alignment: MainAxisAlignment.start,
                      overflowAlignment: OverflowBarAlignment.start,
                      overflowSpacing: 8,
                      spacing: 8,
                      children: [
                        ElevatedButton.icon(
                          onPressed: _bulkCheckout,
                          icon: const Icon(
                            Icons.shopping_basket_outlined,
                            size: 20,
                          ),
                          label: const Text('Check out'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _returnParts,
                          icon: const Icon(
                            Icons.assignment_return_outlined,
                            size: 20,
                          ),
                          label: const Text('Return'),
                        ),
                      ],
                    ),
                    const SectionTitle('Departments'),
                    for (final (name, blurb) in _departments)
                      ...() {
                        final dept = _items
                            .where(
                              (r) => r.getStringValue('department') == name,
                            )
                            .toList();
                        final out = dept.where(_out).length;
                        final low = dept.where(_low).length;
                        final tone = C.dept(name);
                        return [
                          Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: FocusInkWell(
                              onTap: () =>
                                  _open(CategoryScreen(department: name)),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  children: [
                                    Row(
                                      children: [
                                        IconTile(
                                          deptIcon(name),
                                          tone,
                                          size: 44,
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                name,
                                                style: const TextStyle(
                                                  fontSize: 19,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                blurb,
                                                style: TextStyle(
                                                  color: C.muted,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Icon(
                                          Icons.arrow_forward,
                                          color: tone,
                                          size: 20,
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    HealthBar(
                                      ok: dept.length - out - low,
                                      low: low,
                                      out: out,
                                      okColor: tone,
                                      height: 4,
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Text(
                                          '${dept.length}',
                                          style: mono.copyWith(fontSize: 13),
                                        ),
                                        Text(
                                          ' parts',
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: C.muted,
                                          ),
                                        ),
                                        const Spacer(),
                                        if (dept.isEmpty)
                                          const SizedBox.shrink()
                                        else if (out + low > 0) ...[
                                          Icon(
                                            Icons.trending_down,
                                            size: 14,
                                            color: C.warn,
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            '${out + low} need restock',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: C.warn,
                                            ),
                                          ),
                                        ] else
                                          Text(
                                            'all stocked',
                                            style: TextStyle(
                                              fontSize: 13,
                                              color: C.muted,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ];
                      }(),
                    if (_items.isNotEmpty) ...[
                      SectionTitle(
                        'Running low',
                        trailing: lowList.isEmpty ? null : '${lowList.length}',
                      ),
                      if (lowList.isEmpty)
                        Text(
                          'Everything is well stocked.',
                          style: TextStyle(color: C.muted),
                        )
                      else
                        for (final r in lowList.take(6)) _itemRow(r),
                    ],
                  ],
                ],
              ),
            ),
    );
  }
}
