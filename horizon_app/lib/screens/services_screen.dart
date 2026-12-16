import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/horizon_service.dart';
import '../theme.dart';
import '../widgets/booking_form_dialog.dart';

IconData _equipmentIcon(String name) {
  final n = name.toLowerCase();
  if (n.contains('print')) return Icons.print_outlined;
  if (n.contains('solder')) return Icons.electrical_services;
  if (n.contains('drill') || n.contains('lathe') || n.contains('mill')) {
    return Icons.precision_manufacturing_outlined;
  }
  if (n.contains('laser') || n.contains('cut')) return Icons.content_cut;
  if (n.contains('scope') || n.contains('meter')) {
    return Icons.monitor_heart_outlined;
  }
  return Icons.handyman_outlined;
}

/// Services: shared equipment that members book in time slots.
class ServicesScreen extends StatefulWidget {
  const ServicesScreen({super.key});

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  final _horizon = HorizonService();
  List<HorizonRecord> _equipment = [];
  bool _loading = true;
  String? _loadError;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await _horizon.rows('equipment', order: 'name');
      if (mounted) {
        setState(() {
          _equipment = items;
          _loadError = null;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _loadError = friendlyError(e));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addEquipment() async {
    final name = TextEditingController();
    final notes = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Add equipment'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Name',
                hintText: 'e.g. 3D printer',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: notes,
              decoration: const InputDecoration(
                labelText: 'Notes (optional)',
                hintText: 'Location, rules',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    if (ok != true || name.text.trim().isEmpty) return;
    try {
      await _horizon.create('equipment', {
        'name': name.text.trim(),
        'notes': notes.text.trim(),
      });
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(friendlyError(e)),
            backgroundColor: C.dangerFill,
          ),
        );
      }
    }
  }

  Future<void> _deleteEquipment(HorizonRecord item) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Remove equipment'),
        content: Text(
          'Remove "${item.getStringValue('name')}" and all its bookings?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            style: C.dangerButtonStyle,
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _horizon.delete('equipment', item.id);
      _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(friendlyError(e)),
            backgroundColor: C.dangerFill,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = _horizon.isAdmin;
    return Scaffold(
      appBar: AppBar(title: const Text('Services')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Text(
                    'EQUIPMENT BOOKING',
                    style: TextStyle(
                      color: C.muted,
                      fontSize: 12,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (_loadError case final error?)
                    _LoadError(
                      message: "Couldn't load equipment. $error",
                      retry: _load,
                    )
                  else if (_equipment.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 48),
                      child: Text(
                        isAdmin
                            ? 'No equipment yet. Use Add equipment to get started.'
                            : 'No bookable equipment yet. Ask an admin to add some.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: C.muted),
                      ),
                    ),
                  for (final item in _equipment)
                    Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      clipBehavior: Clip.antiAlias,
                      child: Row(
                        children: [
                          Expanded(
                            child: Semantics(
                              button: true,
                              child: ListTile(
                                leading: IconTile(
                                  _equipmentIcon(item.getStringValue('name')),
                                  C.text,
                                  size: 40,
                                ),
                                title: FocusOutline(
                                  child: Text(item.getStringValue('name')),
                                ),
                                subtitle: item.getStringValue('notes').isEmpty
                                    ? null
                                    : Text(item.getStringValue('notes')),
                                trailing: const Icon(Icons.chevron_right),
                                onTap: () => Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => EquipmentBookingsScreen(
                                      equipment: item,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (isAdmin)
                            PopupMenuButton<String>(
                              tooltip: "Manage ${item.getStringValue('name')}",
                              onSelected: (_) => _deleteEquipment(item),
                              itemBuilder: (_) => const [
                                PopupMenuItem(
                                  value: 'remove',
                                  child: Text('Remove equipment'),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
      floatingActionButton: isAdmin
          ? FloatingActionButton(
              onPressed: _addEquipment,
              tooltip: 'Add equipment',
              child: const Icon(Icons.add),
            )
          : null,
    );
  }
}

/// Upcoming bookings for one piece of equipment, plus "Book a slot".
class EquipmentBookingsScreen extends StatefulWidget {
  final HorizonRecord equipment;
  const EquipmentBookingsScreen({super.key, required this.equipment});

  @override
  State<EquipmentBookingsScreen> createState() =>
      _EquipmentBookingsScreenState();
}

class _EquipmentBookingsScreenState extends State<EquipmentBookingsScreen> {
  final _horizon = HorizonService();
  List<HorizonRecord> _bookings = [];
  bool _loading = true;
  String? _loadError;

  static final _day = DateFormat('EEE d MMM');
  static final _time = DateFormat('HH:mm');

  @override
  void initState() {
    super.initState();
    _load();
  }

  void _toast(String msg, {bool error = false}) =>
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: error ? C.dangerFill : null,
        ),
      );

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final items = await _horizon.rows(
        'bookings',
        equals: {'equipment': widget.equipment.id},
        fromColumn: 'end',
        fromValue: DateTime.now().toUtc().toIso8601String(),
        order: 'start',
        select: '*,actor:profiles(id,name)',
      );
      if (mounted) {
        setState(() {
          _bookings = items;
          _loadError = null;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _loadError = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  DateTime _local(HorizonRecord b, String field) =>
      DateTime.parse(b.getStringValue(field)).toLocal();

  String _who(HorizonRecord b) {
    final user = b.related('actor');
    if (user == null) return 'Someone';
    final name = user.getStringValue('name');
    return name.isNotEmpty ? name : 'Team member';
  }

  Future<void> _book() async {
    final booked = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => BookingFormDialog(
        equipmentName: widget.equipment.getStringValue('name'),
        onBook: (start, end, purpose) async {
          await _horizon.create('bookings', {
            'equipment': widget.equipment.id,
            'user': _horizon.currentUser?.id,
            'start': start.toUtc().toIso8601String(),
            'end': end.toUtc().toIso8601String(),
            'purpose': purpose,
          });
        },
      ),
    );
    if (booked == true && mounted) {
      _toast('Booked');
      await _load();
    }
  }

  Future<void> _cancel(HorizonRecord b) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Cancel booking?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Keep'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(c, true),
            style: C.dangerButtonStyle,
            child: const Text('Cancel booking'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _horizon.delete('bookings', b.id);
      _load();
    } catch (e) {
      if (mounted) _toast(friendlyError(e), error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = _horizon.currentUser?.id;
    final isAdmin = _horizon.isAdmin;
    String? lastDay;

    return Scaffold(
      appBar: AppBar(title: Text(widget.equipment.getStringValue('name'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
                children: [
                  if (_loadError case final error?)
                    _LoadError(
                      message: "Couldn't load bookings. $error",
                      retry: _load,
                    )
                  else if (_bookings.isEmpty)
                    Padding(
                      padding: EdgeInsets.only(top: 48),
                      child: Text(
                        'No upcoming bookings.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: C.muted),
                      ),
                    ),
                  for (final b in _bookings)
                    ...() {
                      final start = _local(b, 'start');
                      final end = _local(b, 'end');
                      final day = _day.format(start);
                      final mine = b.getStringValue('user') == me;
                      final header = day != lastDay;
                      lastDay = day;
                      return [
                        if (header)
                          Padding(
                            padding: const EdgeInsets.only(top: 16, bottom: 8),
                            child: Text(
                              day.toUpperCase(),
                              style: TextStyle(
                                color: C.muted,
                                fontSize: 12,
                                letterSpacing: 1.2,
                              ),
                            ),
                          ),
                        Card(
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(4),
                            side: BorderSide(color: mine ? C.accent : C.line),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '${_time.format(start)}\n${_time.format(end)}',
                                  style: mono.copyWith(
                                    fontSize: 15,
                                    height: 1.4,
                                  ),
                                ),
                                const SizedBox(width: 16),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        mine ? 'You' : _who(b),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      if (b
                                          .getStringValue('purpose')
                                          .isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          b.getStringValue('purpose'),
                                          style: TextStyle(
                                            color: C.muted,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ],
                                      if (mine || isAdmin) ...[
                                        TextButton(
                                          onPressed: () => _cancel(b),
                                          child: const Text('Cancel booking'),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                      ];
                    }(),
                ],
              ),
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _book,
        icon: const Icon(Icons.add),
        label: const Text('Book a slot'),
      ),
    );
  }
}

class _LoadError extends StatelessWidget {
  const _LoadError({required this.message, required this.retry});

  final String message;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(message, style: TextStyle(color: C.danger)),
            ),
            TextButton(onPressed: retry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
