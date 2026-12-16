import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../services/horizon_service.dart';
import '../theme.dart';
import 'attendance_cards_screen.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({super.key});

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  static const _pageSize = 25;
  static const _columns =
      'id,member_id,checked_in_at,checked_out_at,member:profiles!attendance_sessions_member_id_fkey(name)';

  final _horizon = HorizonService();
  List<HorizonRecord> _history = [];
  List<HorizonRecord> _members = [];
  List<HorizonRecord> _open = [];
  final _pendingCheckIns = <String, String>{};
  String? _selectedMember;
  String? _error;
  bool _hasMore = false;
  int _historyOffset = 0;
  bool _loading = false;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<List<HorizonRecord>> _sessions({int offset = 0, bool open = false}) {
    final actor = _horizon.currentUser?.id;
    if (actor == null) throw const HorizonError('Sign in to view attendance.');
    return _horizon.rows(
      'attendance_sessions',
      select: _columns,
      equals: _horizon.isAdmin ? const {} : {'member_id': actor},
      nullColumn: open ? 'checked_out_at' : null,
      order: 'checked_in_at',
      ascending: false,
      offset: offset,
      limit: open ? null : _pageSize + 1,
    );
  }

  Future<void> _load({bool more = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final history = _sessions(offset: more ? _historyOffset : 0);
      if (more) {
        final records = await history;
        if (!mounted) return;
        setState(() {
          final seen = _history.map((record) => record.id).toSet();
          final next = records.take(_pageSize).toList();
          _history.addAll(next.where((record) => seen.add(record.id)));
          _historyOffset += next.length;
          _hasMore = records.length > _pageSize;
        });
      } else {
        final results = await Future.wait([
          history,
          _sessions(open: true),
          if (_horizon.isAdmin)
            _horizon.rows(
              'profiles',
              select: 'id,name',
              equals: {'active': true},
              order: 'name',
            ),
        ]);
        if (!mounted) return;
        setState(() {
          _history = results[0].take(_pageSize).toList();
          _historyOffset = _history.length;
          _hasMore = results[0].length > _pageSize;
          _open = results[1];
          if (results.length > 2) _members = results[2];
        });
      }
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _record(Future<void> Function() save, String message) async {
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await save();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
      await _load();
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  String _memberName(HorizonRecord record) {
    final name = record.getStringValue('name').trim();
    return name.isEmpty ? 'Member · ${record.id.substring(0, 8)}' : name;
  }

  String _time(HorizonRecord record, String field) => DateFormat.yMMMd()
      .add_jm()
      .format(DateTime.parse(record.getStringValue(field)).toLocal());

  Widget _sessionCard(HorizonRecord record, {bool allowCheckOut = false}) {
    final member = record.related('member');
    final isOpen = record.getStringValue('checked_out_at').isEmpty;
    final busy = _saving || _loading;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_horizon.isAdmin)
              Text(
                member?.getStringValue('name').trim().isNotEmpty == true
                    ? member!.getStringValue('name')
                    : 'Member · ${record.getStringValue('member_id').substring(0, 8)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
            Text('In · ${_time(record, 'checked_in_at')}'),
            if (isOpen)
              StatusTag('Checked in', C.ok, icon: Icons.login)
            else
              Text('Out · ${_time(record, 'checked_out_at')}'),
            if (allowCheckOut && isOpen)
              TextButton(
                onPressed: busy
                    ? null
                    : () => _record(
                        () => _horizon.checkOutAttendance(record.id),
                        'Check-out recorded.',
                      ),
                child: const Text('Record check-out'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final admin = _horizon.isAdmin;
    final busy = _loading || _saving;
    final inside = _open
        .map((record) => record.getStringValue('member_id'))
        .toSet();
    final candidates = _members
        .where((member) => !inside.contains(member.id))
        .toList();
    final selected = candidates.any((member) => member.id == _selectedMember)
        ? _selectedMember
        : null;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance'),
        actions: [
          if (admin)
            TextButton.icon(
              icon: const Icon(Icons.badge_outlined),
              label: const Text('Cards'),
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const AttendanceCardsScreen(),
                ),
              ),
            ),
          IconButton(
            tooltip: 'Refresh attendance',
            onPressed: busy ? null : () => _load(),
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (busy)
                const LinearProgressIndicator(
                  semanticsLabel: 'Updating attendance',
                ),
              if (_error case final error?)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Semantics(
                    liveRegion: true,
                    child: Text(error, style: TextStyle(color: C.danger)),
                  ),
                ),
              if (admin && candidates.isNotEmpty) ...[
                const SectionTitle('Record check-in'),
                DropdownButtonFormField<String>(
                  key: ValueKey(selected),
                  initialValue: selected,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Member'),
                  items: [
                    for (final member in candidates)
                      DropdownMenuItem(
                        value: member.id,
                        child: Text(_memberName(member)),
                      ),
                  ],
                  onChanged: busy
                      ? null
                      : (value) => setState(() => _selectedMember = value),
                ),
                const SizedBox(height: 8),
                ElevatedButton(
                  onPressed: selected == null || busy
                      ? null
                      : () => _record(() async {
                          final id = _pendingCheckIns.putIfAbsent(
                            selected,
                            HorizonService.newId,
                          );
                          await _horizon.checkInAttendance(id, selected);
                          _pendingCheckIns.remove(selected);
                          if (mounted) setState(() => _selectedMember = null);
                        }, 'Check-in recorded.'),
                  child: const Text('Record check-in'),
                ),
              ],
              if (_open.isNotEmpty) ...[
                const SectionTitle('Currently checked in'),
                for (final record in _open)
                  _sessionCard(record, allowCheckOut: admin),
              ],
              SectionTitle(
                admin ? 'Team attendance history' : 'My attendance history',
              ),
              if (!busy && _error == null && _history.isEmpty)
                Text(
                  'No attendance recorded yet.',
                  style: TextStyle(color: C.muted),
                ),
              for (final record in _history) _sessionCard(record),
              if (_hasMore)
                OutlinedButton(
                  onPressed: busy ? null : () => _load(more: true),
                  child: const Text('Load older sessions'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
