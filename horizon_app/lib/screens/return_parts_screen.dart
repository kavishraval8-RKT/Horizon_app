import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import '../photo.dart';
import '../services/horizon_service.dart';
import '../theme.dart';
import '../widgets/quantity_stepper.dart';

/// Everything the signed-in member currently has out (their check-outs minus returns),
/// returned in one batch: all lines go back together, or none do.
/// The server re-checks each line against the member's own ledger.
class ReturnPartsScreen extends StatefulWidget {
  const ReturnPartsScreen({super.key});

  @override
  State<ReturnPartsScreen> createState() => _ReturnPartsScreenState();
}

class _Held {
  final HorizonRecord item;
  final int out; // how many this member has out
  int qty; // how many they're returning now (good + damaged)
  int damaged = 0; // of [qty], how many came back broken
  bool reportingDamage = false;
  final note = TextEditingController();
  XFile? photo;
  _Held(this.item, this.out, this.qty);
}

class _ReturnPartsScreenState extends State<ReturnPartsScreen> {
  final _horizon = HorizonService();
  final _batchTag = HorizonService.newId();
  List<_Held> _held = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final me = _horizon.currentUser?.id;
    if (me == null) return;
    try {
      final out = await _horizon.currentHoldings();
      final previous = {for (final h in _held) h.item.id: h};
      final held = [
        for (final e in out)
          _carry(
            previous[e.item.id],
            _Held(
              e.item,
              e.quantity,
              // keep the member's chosen amount across refreshes; default to returning everything
              (previous[e.item.id]?.qty ?? e.quantity).clamp(0, e.quantity),
            ),
          ),
      ];

      if (mounted) {
        setState(() {
          _held = held;
          _error = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Copy what the member already filled in (damage count, note, photo) onto a refreshed line.
  static _Held _carry(_Held? from, _Held to) {
    if (from == null) return to;
    to.damaged = from.damaged.clamp(0, to.qty);
    to.reportingDamage = from.reportingDamage;
    to.note.text = from.note.text;
    to.photo = from.photo;
    return to;
  }

  int get _units => _held.fold(0, (s, h) => s + h.qty);
  int get _damagedUnits =>
      _held.fold(0, (s, h) => s + (h.qty > 0 ? h.damaged : 0));
  int get _parts => _held.where((h) => h.qty > 0).length;

  void _toast(String msg, {bool error = false}) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? C.dangerFill : null,
      ),
    );

  Future<void> _submit() async {
    final parts = _parts;
    if (parts == 0) return;
    final lines = <StockLine>[];
    for (final part in _held.where((h) => h.qty > 0)) {
      final good = part.qty - part.damaged;
      if (good > 0) lines.add(StockLine(part.item.id, 'Returned', good));
      if (part.damaged > 0) {
        lines.add(
          StockLine(
            part.item.id,
            'Returned Damaged',
            part.damaged,
            notes: part.note.text.trim(),
            photo: part.photo,
          ),
        );
      }
    }

    try {
      await _horizon.applyStock(_batchTag, lines);
      _done(parts);
    } catch (e) {
      if (!mounted) return;
      _toast('Nothing was returned. ${friendlyError(e)}', error: true);
      if (e is StockRejected) await _load();
    }
  }

  void _done(int parts) {
    if (!mounted) return;
    Navigator.of(context).pop('Returned $parts part${parts == 1 ? '' : 's'}');
  }

  Widget _row(_Held h) {
    final dept = h.item.getStringValue('department');
    final category = h.item.getStringValue('category');
    final name = h.item.getStringValue('name');

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(
        borderRadius: Corners.panel,
        side: BorderSide(
          color: h.damaged > 0 && h.qty > 0
              ? C.danger
              : (h.qty > 0 ? C.ok : C.line),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        child: Column(
          children: [
            Row(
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
                        h.item.getStringValue('name'),
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(height: 2),
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(text: 'You have '),
                            TextSpan(
                              text: '${h.out}',
                              style: mono.copyWith(color: C.text),
                            ),
                            if (category.isNotEmpty || dept.isNotEmpty)
                              TextSpan(
                                text:
                                    ' · ${[dept, category].where((s) => s.isNotEmpty).join(' · ')}',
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
                QuantityStepper(
                  label: 'return quantity for $name',
                  quantity: h.qty,
                  onDecrease: h.qty > 0
                      ? () => setState(() {
                          h.qty--;
                          if (h.damaged > h.qty) h.damaged = h.qty;
                        })
                      : null,
                  onIncrease: h.qty < h.out
                      ? () => setState(() => h.qty++)
                      : null,
                ),
              ],
            ),
            if (h.qty > 0 && !h.reportingDamage)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => setState(() {
                    h.reportingDamage = true;
                    h.damaged = h.damaged == 0 ? 1 : h.damaged;
                  }),
                  icon: Icon(
                    Icons.report_gmailerrorred,
                    size: 18,
                    color: C.danger,
                  ),
                  label: Text(
                    'Some are damaged',
                    style: TextStyle(color: C.danger),
                  ),
                ),
              ),
            if (h.qty > 0 && h.reportingDamage) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.report_gmailerrorred, size: 18, color: C.danger),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Damaged',
                      style: TextStyle(
                        color: C.danger,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  QuantityStepper(
                    label: 'damaged quantity for $name',
                    quantity: h.damaged,
                    onDecrease: h.damaged > 0
                        ? () => setState(() {
                            h.damaged--;
                            if (h.damaged == 0) h.reportingDamage = false;
                          })
                        : null,
                    onIncrease: h.damaged < h.qty
                        ? () => setState(() => h.damaged++)
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                controller: h.note,
                decoration: const InputDecoration(
                  labelText: 'Damage notes (optional)',
                  isDense: true,
                ),
              ),
              const SizedBox(height: 8),
              PhotoField(
                photo: h.photo,
                label: 'Add photo of the damage (optional)',
                onChanged: (p) => setState(() => h.photo = p),
              ),
              const SizedBox(height: 4),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allSelected = _held.isNotEmpty && _held.every((h) => h.qty == h.out);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Return parts'),
        actions: [
          if (_held.isNotEmpty)
            TextButton(
              onPressed: () => setState(() {
                for (final h in _held) {
                  h.qty = allSelected ? 0 : h.out;
                }
              }),
              child: Text(allSelected ? 'Clear' : 'Return all'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                children: [
                  if (_error != null && _held.isEmpty) ...[
                    const SizedBox(height: 48),
                    Icon(Icons.cloud_off_outlined, size: 44, color: C.muted),
                    const SizedBox(height: 12),
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: TextStyle(color: C.muted),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: SubmitButton(
                        onPressed: _load,
                        child: const Text('Try again'),
                      ),
                    ),
                  ] else if (_held.isEmpty) ...[
                    const SizedBox(height: 48),
                    Icon(Icons.check_circle_outline, size: 44, color: C.ok),
                    const SizedBox(height: 12),
                    Text(
                      "You don't have any parts checked out.",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: C.muted),
                    ),
                  ] else ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(
                        'Set how many of each you are bringing back.',
                        style: TextStyle(color: C.muted, fontSize: 13),
                      ),
                    ),
                    for (final h in _held) _row(h),
                  ],
                ],
              ),
            ),
      bottomNavigationBar: _held.isEmpty
          ? null
          : Container(
              decoration: BoxDecoration(
                color: C.surface,
                border: Border(top: BorderSide(color: C.line)),
              ),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                  child: SubmitButton(
                    onPressed: _units == 0 ? null : _submit,
                    style: filledButtonStyle(C.ok, C.p.onAccent),
                    child: Text(
                      _units == 0
                          ? 'Choose what to return'
                          : 'Return $_units unit${_units == 1 ? '' : 's'}'
                                '${_damagedUnits > 0 ? ' ($_damagedUnits damaged)' : ' · $_parts part${_parts == 1 ? '' : 's'}'}',
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}
