import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../photo.dart';
import '../services/horizon_service.dart';
import '../theme.dart';
import '../widgets/quantity_stepper.dart';

/// Check out several parts from any department in one go.
/// The basket is sent as one stock operation in a single transaction:
/// every line is checked out, or (if any line fails) none are.
class BulkCheckoutScreen extends StatefulWidget {
  const BulkCheckoutScreen({super.key});

  static const maxParts = 10;

  @override
  State<BulkCheckoutScreen> createState() => _BulkCheckoutScreenState();
}

class _Line {
  final HorizonRecord item;
  int qty;
  _Line(this.item, this.qty);
}

class _BulkCheckoutScreenState extends State<BulkCheckoutScreen> {
  final _horizon = HorizonService();
  final _batchTag = HorizonService.newId();
  XFile?
  _photo; // optional, e.g. condition when taken; stored on the basket's first line
  final _search = TextEditingController();
  List<HorizonRecord> _items = [];
  final _basket = <String, _Line>{}; // item id -> line, in the order added
  String _dept = 'All';
  bool _loading = true;
  String? _error;
  String?
  _failedItemId; // the line the server rejected, highlighted until it changes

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
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
        // Refresh basket lines with current stock; trim quantities that no longer fit
        for (final line in _basket.values.toList()) {
          final fresh = items.where((i) => i.id == line.item.id).firstOrNull;
          if (fresh == null || _avail(fresh) == 0) {
            _basket.remove(line.item.id);
          } else {
            _basket[line.item.id] = _Line(
              fresh,
              line.qty.clamp(1, _avail(fresh)),
            );
          }
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static int _avail(HorizonRecord r) => r.getIntValue('available_quantity');

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: error ? C.dangerFill : null,
        ),
      );
  }

  void _add(HorizonRecord item) {
    if (_basket.length >= BulkCheckoutScreen.maxParts) {
      _toast(
        'Up to ${BulkCheckoutScreen.maxParts} different parts per checkout',
      );
      return;
    }
    setState(() => _basket[item.id] = _Line(item, 1));
  }

  void _setQty(HorizonRecord item, int qty) {
    setState(() {
      if (item.id == _failedItemId) _failedItemId = null;
      if (qty <= 0) {
        _basket.remove(item.id);
      } else {
        _basket[item.id]!.qty = qty.clamp(1, _avail(item));
      }
    });
  }

  int get _units => _basket.values.fold(0, (sum, l) => sum + l.qty);

  Future<void> _submit(BuildContext reviewContext) async {
    final review = ModalRoute.of(reviewContext);
    final lines = _basket.values.toList();
    if (lines.isEmpty) return;
    try {
      await _horizon.applyStock(_batchTag, [
        for (final (index, line) in lines.indexed)
          StockLine(
            line.item.id,
            'Checked Out',
            line.qty,
            photo: index == 0 ? _photo : null,
          ),
      ]);
      _done(review, lines.length);
    } catch (e) {
      if (!mounted) return;
      if (e is StockRejected && e.itemId != null) {
        setState(() => _failedItemId = e.itemId);
        _closeReview(review);
        _toast('Nothing was checked out. ${friendlyError(e)}', error: true);
        await _load();
        return;
      }
      _toast(friendlyError(e), error: true);
    }
  }

  void _closeReview(ModalRoute<dynamic>? review) {
    if (review?.isCurrent == true) review?.navigator?.pop();
  }

  void _done(ModalRoute<dynamic>? review, int parts) {
    if (!mounted) return;
    setState(_basket.clear);
    _closeReview(review);
    final message = 'Checked out $parts part${parts == 1 ? '' : 's'}';
    if (ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).pop(message);
    } else {
      _toast(message);
      _load();
    }
  }

  Widget _stepper(_Line line, ValueChanged<int> change) {
    final name = line.item.getStringValue('name');
    return QuantityStepper(
      label: 'checkout quantity for $name',
      quantity: line.qty,
      onDecrease: () => change(line.qty - 1),
      decreaseLabel: line.qty == 1 ? 'Remove $name from checkout' : null,
      removeOnDecrease: line.qty == 1,
      onIncrease: line.qty < _avail(line.item)
          ? () => change(line.qty + 1)
          : null,
    );
  }

  Widget _row(HorizonRecord item) {
    final line = _basket[item.id];
    final avail = _avail(item);
    final dept = item.getStringValue('department');
    final category = item.getStringValue('category');
    final failed = item.id == _failedItemId;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: Corners.panel,
        side: BorderSide(
          color: failed ? C.danger : (line != null ? C.accent : C.line),
        ),
      ),
      child: FocusInkWell(
        onTap: line == null && avail > 0 ? () => _add(item) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(
            children: [
              IconTile(
                categoryIcon(category.isEmpty ? 'uncategorized' : category),
                C.dept(dept),
                size: 36,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.getStringValue('name'),
                      style: TextStyle(
                        fontWeight: FontWeight.w500,
                        color: avail == 0 ? C.muted : C.text,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text.rich(
                      TextSpan(
                        children: [
                          TextSpan(
                            text: '$avail',
                            style: mono.copyWith(
                              color: avail == 0 ? C.danger : C.text,
                            ),
                          ),
                          TextSpan(
                            text:
                                ' available · ${[dept, category].where((s) => s.isNotEmpty).join(' · ')}',
                          ),
                        ],
                      ),
                      style: TextStyle(color: C.muted, fontSize: 12),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (line != null)
                _stepper(line, (qty) => _setQty(item, qty))
              else if (avail == 0)
                Text('Out', style: TextStyle(color: C.danger, fontSize: 13))
              else
                IconButton(
                  tooltip: 'Add ${item.getStringValue('name')} to checkout',
                  onPressed: () => _add(item),
                  icon: Icon(Icons.add_circle_outline, color: C.accent),
                ),
            ],
          ),
        ),
      ),
    );
  }

  void _review() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheet) {
          final lines = _basket.values.toList();
          void change(HorizonRecord item, int qty) {
            _setQty(item, qty);
            setSheet(() {});
            if (_basket.isEmpty) Navigator.pop(sheetContext);
          }

          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Check out ${lines.length} part${lines.length == 1 ? '' : 's'}',
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'All of these are checked out together, or none are.',
                    style: TextStyle(color: C.muted, fontSize: 13),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: MediaQuery.of(context).size.height * 0.5,
                    ),
                    child: ListView(
                      shrinkWrap: true,
                      children: [
                        for (final l in lines)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Row(
                              children: [
                                IconTile(
                                  categoryIcon(
                                    l.item.getStringValue('category'),
                                  ),
                                  C.dept(l.item.getStringValue('department')),
                                  size: 32,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(l.item.getStringValue('name')),
                                ),
                                _stepper(l, (qty) => change(l.item, qty)),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                  PhotoField(
                    photo: _photo,
                    label: 'Add photo (optional)',
                    onChanged: (p) => setSheet(() => _photo = p),
                  ),
                  const SizedBox(height: 12),
                  SubmitButton(
                    onPressed: () => _submit(sheetContext),
                    child: Text(
                      'Check out $_units unit${_units == 1 ? '' : 's'}',
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _search.text.trim().toLowerCase();
    final shown = _items
        .where((r) => _dept == 'All' || r.getStringValue('department') == _dept)
        .where(
          (r) =>
              q.isEmpty || r.getStringValue('name').toLowerCase().contains(q),
        )
        .toList();

    Widget chip(String label) {
      final colors = Theme.of(context).colorScheme;
      final selected = _dept == label;
      return ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => setState(() => _dept = label),
        selectedColor: colors.primary,
        backgroundColor: colors.surface,
        labelStyle: TextStyle(
          color: selected ? colors.onPrimary : colors.onSurface,
        ),
        checkmarkColor: colors.onPrimary,
        side: WidgetStateBorderSide.resolveWith(
          (states) => states.contains(WidgetState.focused)
              ? BorderSide(
                  color: selected ? colors.onPrimary : colors.primary,
                  width: 2,
                )
              : BorderSide(color: selected ? colors.primary : colors.outline),
        ),
        shape: const RoundedRectangleBorder(borderRadius: Corners.control),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Check out parts')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _items.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.cloud_off_outlined, size: 44, color: C.muted),
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: C.muted),
                    ),
                    const SizedBox(height: 16),
                    SubmitButton(
                      onPressed: _load,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: TextField(
                    controller: _search,
                    decoration: InputDecoration(
                      labelText: 'Search parts',
                      prefixIcon: Icon(Icons.search, color: C.muted, size: 20),
                      suffixIcon: q.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              icon: const Icon(Icons.close, size: 18),
                              onPressed: _search.clear,
                            ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      chip('All'),
                      chip('Avionics'),
                      chip('Mechanical'),
                    ],
                  ),
                ),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: shown.isEmpty
                        ? ListView(
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 48),
                                child: Text(
                                  'No parts match.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(color: C.muted),
                                ),
                              ),
                            ],
                          )
                        : ListView(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            children: [for (final r in shown) _row(r)],
                          ),
                  ),
                ),
              ],
            ),
      // Basket bar slides up once something is in it
      bottomNavigationBar: AnimatedSize(
        duration: motion(context, 240),
        curve: easeOutExpo,
        child: _basket.isEmpty
            ? const SizedBox(width: double.infinity)
            : Container(
                decoration: BoxDecoration(
                  color: C.surface,
                  border: Border(top: BorderSide(color: C.line)),
                ),
                child: SafeArea(
                  top: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                    child: Row(
                      children: [
                        Icon(Icons.shopping_basket_outlined, color: C.accent),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text.rich(
                            TextSpan(
                              children: [
                                TextSpan(
                                  text: '${_basket.length}',
                                  style: mono.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                TextSpan(
                                  text:
                                      ' part${_basket.length == 1 ? '' : 's'} · ',
                                ),
                                TextSpan(
                                  text: '$_units',
                                  style: mono.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                TextSpan(
                                  text: ' unit${_units == 1 ? '' : 's'}',
                                ),
                              ],
                            ),
                            style: TextStyle(color: C.text),
                          ),
                        ),
                        ElevatedButton(
                          onPressed: _review,
                          child: const Text('Review'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
