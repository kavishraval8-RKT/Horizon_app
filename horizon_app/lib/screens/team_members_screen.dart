import 'dart:convert';

import 'package:flutter/material.dart';

import '../services/horizon_service.dart';
import '../theme.dart';
import 'add_team_member_screen.dart';

class TeamMembersScreen extends StatefulWidget {
  const TeamMembersScreen({super.key});

  @override
  State<TeamMembersScreen> createState() => _TeamMembersScreenState();
}

class _TeamMembersScreenState extends State<TeamMembersScreen> {
  final _horizon = HorizonService();
  List<HorizonRecord> _profiles = [];
  String? _error;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    if (_horizon.isAdmin) _load();
  }

  Future<void> _run(Future<void> Function() action) async {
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

  Future<void> _load() => _run(() async {
    final profiles = await _horizon.teamProfiles();
    if (mounted) setState(() => _profiles = profiles);
  });

  Future<void> _add() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const AddTeamMemberScreen()),
    );
    if (mounted && _horizon.isAdmin) await _load();
  }

  Future<void> _changeStatus(HorizonRecord profile, bool active) async {
    if (!active) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Deactivate profile?'),
          content: Text(
            '${_displayName(profile)} will lose Horizon access and their card will stop recording attendance.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Deactivate'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await _run(() async {
      await _horizon.setTeamProfileActive(profile.id, active);
      if (!mounted || !_horizon.isAdmin) return;
      setState(() {
        _profiles = [
          for (final current in _profiles)
            if (current.id == profile.id)
              HorizonRecord({...current.data, 'active': active})
            else
              current,
        ];
      });
    });
  }

  String _displayName(HorizonRecord profile) {
    final name = profile.getStringValue('name').trim();
    if (name.isNotEmpty) return name;
    final email = profile.getStringValue('email');
    return email.isNotEmpty ? email : 'Member · ${profile.id.substring(0, 8)}';
  }

  Future<void> _resetPassword(HorizonRecord profile) async {
    final changed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _ResetMemberPasswordDialog(
        name: _displayName(profile),
        save: (password) =>
            _horizon.resetTeamMemberPassword(profile.id, password),
      ),
    );
    if (!mounted || changed != true) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Member password reset.')));
  }

  Widget _profileCard(HorizonRecord profile) {
    final active = profile.data['active'] == true;
    final email = profile.getStringValue('email');
    final role = profile.getStringValue('role') == 'admin'
        ? 'Administrator'
        : 'Member';
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            title: Text(_displayName(profile)),
            subtitle: Text(
              email.isEmpty || email == _displayName(profile)
                  ? role
                  : '$email\n$role',
            ),
          ),
          SwitchListTile(
            title: const Text('Profile active'),
            subtitle: Text(active ? 'Active' : 'Inactive'),
            value: active,
            onChanged: _busy ? null : (value) => _changeStatus(profile, value),
          ),
          if (profile.getStringValue('role') == 'member')
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed: _busy ? null : () => _resetPassword(profile),
                icon: const Icon(Icons.lock_reset_outlined),
                label: const Text('Reset password'),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final admin = _horizon.isAdmin;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Team members'),
        actions: [
          if (admin)
            IconButton(
              tooltip: 'Refresh team members',
              onPressed: _busy ? null : _load,
              icon: const Icon(Icons.refresh),
            ),
        ],
      ),
      body: !admin
          ? const Center(child: Text('Only admins can manage team members.'))
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    FilledButton.icon(
                      onPressed: _busy ? null : _add,
                      icon: const Icon(Icons.person_add_outlined),
                      label: const Text('Add team member'),
                    ),
                    const SizedBox(height: 12),
                    if (_busy)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Updating team members',
                      ),
                    if (_error case final error?) InlineFormError(error),
                    if (!_busy && _error == null && _profiles.isEmpty)
                      const Text('No team members yet.'),
                    for (final profile in _profiles) _profileCard(profile),
                  ],
                ),
              ),
            ),
    );
  }
}

class _ResetMemberPasswordDialog extends StatefulWidget {
  const _ResetMemberPasswordDialog({required this.name, required this.save});

  final String name;
  final Future<void> Function(String) save;

  @override
  State<_ResetMemberPasswordDialog> createState() =>
      _ResetMemberPasswordDialogState();
}

class _ResetMemberPasswordDialogState
    extends State<_ResetMemberPasswordDialog> {
  final _form = GlobalKey<FormState>();
  final _password = TextEditingController();
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.save(_password.text);
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text('Reset password for ${widget.name}'),
      scrollable: true,
      content: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: _password,
              enabled: !_saving,
              decoration: const InputDecoration(labelText: 'New password'),
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              validator: (value) {
                final password = value ?? '';
                return password.runes.length < 8 ||
                        utf8.encode(password).length > 72
                    ? 'Use at least 8 characters, up to 72 bytes.'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              enabled: !_saving,
              decoration: const InputDecoration(
                labelText: 'Confirm new password',
              ),
              obscureText: true,
              autocorrect: false,
              enableSuggestions: false,
              validator: (value) =>
                  value == _password.text ? null : 'Passwords must match.',
            ),
            if (_error case final error?) InlineFormError(error),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancel'),
        ),
        SubmitButton(
          onPressed: _saving ? null : _submit,
          child: const Text('Save password'),
        ),
      ],
    ),
  );
}
