import 'package:flutter/material.dart';
import '../services/horizon_service.dart';
import '../theme.dart';

/// User details + change password.
class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});

  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  final _horizon = HorizonService();
  late final _nameController =
      TextEditingController(text: _horizon.currentUser?.getStringValue('name'));
  final _oldPassword = TextEditingController();
  final _newPassword = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _savingName = false;
  bool _savingPassword = false;

  @override
  void dispose() {
    for (final c in [_nameController, _oldPassword, _newPassword, _confirmPassword]) {
      c.dispose();
    }
    super.dispose();
  }

  void _toast(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: error ? C.dangerFill : null),
    );
  }

  Future<void> _saveName() async {
    final user = _horizon.currentUser;
    if (user == null) return;
    setState(() => _savingName = true);
    try {
      await _horizon.changeName(_nameController.text.trim());
      if (mounted) _toast('Name saved');
    } catch (e) {
      if (mounted) _toast(friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _savingName = false);
    }
  }

  Future<void> _changePassword() async {
    final user = _horizon.currentUser;
    if (user == null) return;
    if (_newPassword.text.length < 8) {
      _toast('New password must be at least 8 characters', error: true);
      return;
    }
    if (_newPassword.text != _confirmPassword.text) {
      _toast("New passwords don't match", error: true);
      return;
    }
    setState(() => _savingPassword = true);
    try {
      await _horizon.changePassword(_oldPassword.text, _newPassword.text);
      if (!mounted) return;
      for (final c in [_oldPassword, _newPassword, _confirmPassword]) {
        c.clear();
      }
      if (mounted) _toast('Password changed.');
    } catch (e) {
      if (mounted) _toast(friendlyError(e), error: true);
    } finally {
      if (mounted) setState(() => _savingPassword = false);
    }
  }

  Widget _label(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 10, top: 28),
        child: Text(text, style: TextStyle(color: C.muted, fontSize: 12, letterSpacing: 1.2)),
      );

  Widget _readout(String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            SizedBox(width: 72, child: Text(label, style: TextStyle(color: C.muted))),
            Expanded(child: Text(value)),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final user = _horizon.currentUser;
    final role = user?.getStringValue('role') ?? '';

    return Scaffold(
      appBar: AppBar(title: const Text('Account')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        children: [
          _label('DETAILS'),
          _readout('Email', user?.getStringValue('email') ?? ''),
          _readout('Role', role.isEmpty ? 'member' : role),
          const SizedBox(height: 12),
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(labelText: 'Display name'),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: OutlinedButton(
              onPressed: _savingName ? null : _saveName,
              child: Text(_savingName ? 'Saving…' : 'Save name'),
            ),
          ),
          _label('CHANGE PASSWORD'),
          TextField(
            controller: _oldPassword,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Current password'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _newPassword,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'New password (8+ characters)'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirmPassword,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Confirm new password'),
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _savingPassword ? null : _changePassword,
            child: Text(_savingPassword ? 'Changing…' : 'Change password'),
          ),
        ],
      ),
    );
  }
}
