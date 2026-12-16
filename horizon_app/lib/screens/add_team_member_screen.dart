import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/horizon_service.dart';
import '../theme.dart';

class AddTeamMemberScreen extends StatefulWidget {
  const AddTeamMemberScreen({super.key});

  @override
  State<AddTeamMemberScreen> createState() => _AddTeamMemberScreenState();
}

class _AddTeamMemberScreenState extends State<AddTeamMemberScreen> {
  static final _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  final _horizon = HorizonService();
  final _form = GlobalKey<FormState>();
  String _name = '';
  String _email = '';
  String _role = 'member';
  String? _card;
  String? _error;
  String? _password;
  bool _active = true;
  bool _saving = false;

  Future<void> _submit() async {
    if (_saving || !_form.currentState!.validate()) return;
    _form.currentState!.save();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final password = await _horizon.addTeamMember(
        name: _name,
        email: _email,
        role: _role,
        active: _active,
        cardId: _card,
      );
      if (mounted) setState(() => _password = password);
    } catch (error) {
      if (mounted) setState(() => _error = friendlyError(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final password = _password;
    return Scaffold(
      appBar: AppBar(title: const Text('Add team member')),
      body: !_horizon.isAdmin
          ? const Center(child: Text('Only admins can add team members.'))
          : Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (password != null) ...[
                      const SectionTitle('Member added'),
                      SelectableText(_email),
                      const SizedBox(height: 12),
                      const Text('Initial password'),
                      SelectableText(password),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        icon: const Icon(Icons.copy_outlined),
                        label: const Text('Copy initial password'),
                        onPressed: () async {
                          await Clipboard.setData(
                            ClipboardData(text: password),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Initial password copied.'),
                              ),
                            );
                          }
                        },
                      ),
                      const Text(
                        'Share the password privately. Ask the member to change it after signing in.',
                      ),
                      if (!_active)
                        const Text(
                          'This account has no Horizon access until an admin activates it.',
                        ),
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Done'),
                      ),
                    ] else
                      Form(
                        key: _form,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            TextFormField(
                              enabled: !_saving,
                              decoration: const InputDecoration(
                                labelText: 'Name',
                              ),
                              textCapitalization: TextCapitalization.words,
                              maxLength: 100,
                              validator: (value) =>
                                  (value?.trim().isEmpty ?? true)
                                  ? 'Enter the member’s name.'
                                  : null,
                              onSaved: (value) => _name = value!.trim(),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              enabled: !_saving,
                              decoration: const InputDecoration(
                                labelText: 'Email',
                              ),
                              keyboardType: TextInputType.emailAddress,
                              autocorrect: false,
                              validator: (value) {
                                final email = value?.trim() ?? '';
                                return email.length <= 254 &&
                                        _emailPattern.hasMatch(email)
                                    ? null
                                    : 'Enter a valid email address.';
                              },
                              onSaved: (value) =>
                                  _email = value!.trim().toLowerCase(),
                            ),
                            const SizedBox(height: 12),
                            DropdownButtonFormField<String>(
                              initialValue: _role,
                              decoration: const InputDecoration(
                                labelText: 'Role',
                              ),
                              items: const [
                                DropdownMenuItem(
                                  value: 'member',
                                  child: Text('Member'),
                                ),
                                DropdownMenuItem(
                                  value: 'admin',
                                  child: Text('Administrator'),
                                ),
                              ],
                              onChanged: _saving
                                  ? null
                                  : (value) => setState(() => _role = value!),
                            ),
                            SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: const Text('Profile active'),
                              subtitle: const Text(
                                'Allow this member to use Horizon.',
                              ),
                              value: _active,
                              onChanged: _saving
                                  ? null
                                  : (value) => setState(() => _active = value),
                            ),
                            TextFormField(
                              enabled: !_saving,
                              decoration: const InputDecoration(
                                labelText: 'RFID card ID (optional)',
                                helperText:
                                    'You can also assign a card later from Attendance → Cards.',
                                helperMaxLines: 3,
                              ),
                              autocorrect: false,
                              textCapitalization: TextCapitalization.characters,
                              validator: (value) {
                                final uid = normalizeRfidCardId(value ?? '');
                                return uid.isEmpty || isRfidCardId(uid)
                                    ? null
                                    : 'Enter a valid RFID card ID.';
                              },
                              onSaved: (value) {
                                final uid = normalizeRfidCardId(value ?? '');
                                _card = uid.isEmpty ? null : uid;
                              },
                            ),
                            const SizedBox(height: 16),
                            if (_error case final error?)
                              InlineFormError(error),
                            SubmitButton(
                              onPressed: _saving ? null : _submit,
                              child: const Text('Add member'),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ),
    );
  }
}
