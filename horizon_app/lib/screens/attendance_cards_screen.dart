import 'package:flutter/material.dart';

import '../services/horizon_service.dart';
import '../theme.dart';

class AttendanceCardsScreen extends StatefulWidget {
  const AttendanceCardsScreen({super.key});

  @override
  State<AttendanceCardsScreen> createState() => _AttendanceCardsScreenState();
}

class _AttendanceCardsScreenState extends State<AttendanceCardsScreen> {
  final _horizon = HorizonService();
  final _form = GlobalKey<FormState>();
  final _uid = TextEditingController();
  List<HorizonRecord> _members = [];
  List<HorizonRecord> _cards = [];
  String? _member;
  String? _error;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    if (_horizon.isAdmin) _perform(_load);
  }

  @override
  void dispose() {
    _uid.dispose();
    super.dispose();
  }

  String get _normalizedUid => normalizeRfidCardId(_uid.text);

  Future<void> _load() async {
    final results = await Future.wait([
      _horizon.rows('profiles', select: 'id,name,active', order: 'name'),
      _horizon.rows(
        'attendance_cards',
        select: 'card_uid,member_id,member:profiles(name)',
        order: 'card_uid',
        idColumn: 'card_uid',
      ),
    ]);
    if (!mounted) return;
    setState(() {
      _members = results[0];
      _cards = results[1];
      if (!_members.any((member) => member.id == _member)) _member = null;
    });
  }

  String _memberLabel(HorizonRecord member) {
    final name = member.getStringValue('name').trim();
    final label = name.isEmpty ? 'Member · ${member.id.substring(0, 8)}' : name;
    return member.data['active'] == true ? label : '$label (inactive)';
  }

  Future<void> _perform(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _assign() async {
    if (!_form.currentState!.validate()) return;
    await _perform(() async {
      await _horizon.assignAttendanceCard(_normalizedUid, _member!);
      if (!mounted) return;
      _uid.clear();
      setState(() => _member = null);
      await _load();
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Card assigned.')));
    });
  }

  Future<void> _unlink(String uid) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Unlink card?'),
        content: Text(
          'Card $uid will stop recording attendance until it is assigned again.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Unlink'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await _perform(() async {
      await _horizon.unlinkAttendanceCard(uid);
      await _load();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Attendance cards'),
        actions: [
          if (_horizon.isAdmin)
            IconButton(
              tooltip: 'Refresh cards',
              icon: const Icon(Icons.refresh),
              onPressed: _busy ? null : () => _perform(_load),
            ),
        ],
      ),
      body: !_horizon.isAdmin
          ? const Center(
              child: Text('Only admins can manage attendance cards.'),
            )
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    const SectionTitle('Assign a card'),
                    const Text(
                      'Tap the card on the reader. Copy its RFID tag from the serial monitor and paste it here.',
                    ),
                    const SizedBox(height: 12),
                    Form(
                      key: _form,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          TextFormField(
                            controller: _uid,
                            enabled: !_busy,
                            decoration: const InputDecoration(
                              labelText: 'RFID card ID',
                            ),
                            autocorrect: false,
                            textCapitalization: TextCapitalization.characters,
                            validator: (_) => isRfidCardId(_normalizedUid)
                                ? null
                                : 'Paste the 8-, 14-, or 20-character hexadecimal ID.',
                          ),
                          const SizedBox(height: 12),
                          DropdownButtonFormField<String>(
                            key: ValueKey(_member),
                            initialValue: _member,
                            decoration: const InputDecoration(
                              labelText: 'Member',
                            ),
                            isExpanded: true,
                            items: [
                              for (final member in _members)
                                DropdownMenuItem(
                                  value: member.id,
                                  child: Text(
                                    _memberLabel(member),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: _busy
                                ? null
                                : (value) => setState(() => _member = value),
                            validator: (value) =>
                                value == null ? 'Select a member.' : null,
                          ),
                          const SizedBox(height: 12),
                          if (_error case final error?) InlineFormError(error),
                          ElevatedButton(
                            onPressed: _busy ? null : _assign,
                            child: const Text('Assign card'),
                          ),
                        ],
                      ),
                    ),
                    if (_busy)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Updating attendance cards',
                      ),
                    const SizedBox(height: 16),
                    const SectionTitle('Assigned cards'),
                    if (_cards.isEmpty && !_busy && _error == null)
                      const Text('No cards assigned yet.'),
                    for (final card in _cards)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(card.getStringValue('card_uid')),
                        subtitle: Text(
                          card.related('member')?.getStringValue('name') ??
                              'Member',
                        ),
                        trailing: IconButton(
                          tooltip: 'Unlink card',
                          icon: const Icon(Icons.link_off),
                          onPressed: _busy
                              ? null
                              : () => _unlink(card.getStringValue('card_uid')),
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
