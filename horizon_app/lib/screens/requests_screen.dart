import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../theme.dart';
import '../services/horizon_service.dart';

class RequestsScreen extends StatefulWidget {
  const RequestsScreen({super.key});

  @override
  State<RequestsScreen> createState() => _RequestsScreenState();
}

class _RequestsScreenState extends State<RequestsScreen> {
  final _horizon = HorizonService();
  List<HorizonRecord> _requests = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchRequests();
  }

  String getUserDisplayName(HorizonRecord record) {
    final name = record.related('author')?.getStringValue('name') ?? '';
    return name.isEmpty ? 'Team member' : name;
  }

  Future<void> _fetchRequests() async {
    setState(() {
      _isLoading = true;
    });

    try {
      // The database returns only the member's own requests (admins see all)
      final records = await _horizon.rows(
        'procurement_requests',
        order: 'created',
        ascending: false,
        select: '*,author:profiles(id,name)',
      );

      if (mounted) {
        setState(() {
          _requests = records;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Couldn\'t load requests. ${friendlyError(e)}'),
            backgroundColor: C.dangerFill,
          ),
        );
      }
    }
  }

  void _showSubmitRequestSheet() {
    final form = GlobalKey<FormState>();
    final submitId = HorizonService.newId();
    var itemName = '';
    var quantity = 0;
    var justification = '';
    var purchaseLink = '';
    var department = 'Avionics';
    String? error;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.viewInsetsOf(context).bottom,
            left: 16,
            right: 16,
            top: 16,
          ),
          child: SingleChildScrollView(
            child: Form(
              key: form,
              autovalidateMode: AutovalidateMode.onUserInteraction,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Submit Procurement Request',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    decoration: const InputDecoration(labelText: 'Item Name'),
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty) return 'Enter an item name.';
                      if (text.runes.length > 160) {
                        return 'Use at most 160 characters.';
                      }
                      return null;
                    },
                    onSaved: (value) => itemName = value!.trim(),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    decoration: const InputDecoration(labelText: 'Quantity'),
                    keyboardType: TextInputType.number,
                    validator: (value) {
                      final number = int.tryParse(
                        value?.trim() ?? '',
                        radix: 10,
                      );
                      if (number == null ||
                          number <= 0 ||
                          number > 2147483647) {
                        return 'Enter a valid whole number of items.';
                      }
                      return null;
                    },
                    onSaved: (value) =>
                        quantity = int.parse(value!.trim(), radix: 10),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: department,
                    decoration: const InputDecoration(labelText: 'Department'),
                    items: const [
                      DropdownMenuItem(
                        value: 'Avionics',
                        child: Text('Avionics'),
                      ),
                      DropdownMenuItem(
                        value: 'Mechanical',
                        child: Text('Mechanical'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value != null) department = value;
                    },
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    decoration: const InputDecoration(
                      labelText: 'Justification',
                    ),
                    maxLines: 3,
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty) return 'Enter a justification.';
                      if (text.runes.length > 8000) {
                        return 'Use at most 8,000 characters.';
                      }
                      return null;
                    },
                    onSaved: (value) => justification = value!.trim(),
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    decoration: const InputDecoration(
                      labelText: 'Purchase Link (optional)',
                    ),
                    keyboardType: TextInputType.url,
                    validator: (value) {
                      final text = value?.trim() ?? '';
                      if (text.isEmpty) return null;
                      if (text.runes.length > 2000) {
                        return 'Use at most 2,000 characters.';
                      }
                      if (_purchaseUri(text) == null) {
                        return 'Enter an HTTPS purchase link.';
                      }
                      return null;
                    },
                    onSaved: (value) => purchaseLink = value?.trim() ?? '',
                  ),
                  const SizedBox(height: 16),
                  if (error case final message?) ...[
                    InlineFormError(message),
                    const SizedBox(height: 8),
                  ],
                  SubmitButton(
                    onPressed: () async {
                      setModalState(() => error = null);
                      if (!form.currentState!.validate()) return;
                      form.currentState!.save();
                      try {
                        final userId = _horizon.currentUser?.id;
                        if (userId == null) {
                          throw const HorizonError(
                            'Sign in again to submit this request.',
                          );
                        }
                        await _horizon.create('procurement_requests', {
                          'requested_by': userId,
                          'item_name': itemName,
                          'quantity': quantity,
                          'department': department,
                          'justification': justification,
                          'vendor_link': purchaseLink,
                          'status': 'Pending',
                        }, id: submitId);
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Request submitted successfully'),
                          ),
                        );
                        Navigator.pop(context);
                        if (mounted) _fetchRequests();
                      } catch (e) {
                        if (context.mounted) {
                          setModalState(() => error = friendlyError(e));
                        }
                      }
                    },
                    child: const Text('Submit Request'),
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Uri? _purchaseUri(String link) {
    final uri = Uri.tryParse(link);
    return uri != null &&
            uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty
        ? uri
        : null;
  }

  void _showUpdateStatusDialog(HorizonRecord request) {
    String selectedStatus = request.data['status'] ?? 'Pending';
    String? error;

    showDialog(
      context: context,
      builder: (BuildContext context) {
        return StatefulBuilder(
          builder: (BuildContext context, StateSetter setDialogState) {
            return AlertDialog(
              title: const Text('Update Request Status?'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Select Status:'),
                  const SizedBox(height: 8),
                  DropdownButton<String>(
                    value: selectedStatus,
                    isExpanded: true,
                    items: const [
                      DropdownMenuItem(
                        value: 'Pending',
                        child: Text('Pending'),
                      ),
                      DropdownMenuItem(
                        value: 'Approved',
                        child: Text('Approved'),
                      ),
                      DropdownMenuItem(
                        value: 'Rejected',
                        child: Text('Rejected'),
                      ),
                      DropdownMenuItem(
                        value: 'Ordered',
                        child: Text('Ordered'),
                      ),
                      DropdownMenuItem(
                        value: 'Delivered',
                        child: Text('Delivered'),
                      ),
                    ],
                    onChanged: (String? newValue) {
                      if (newValue != null) {
                        setDialogState(() {
                          selectedStatus = newValue;
                        });
                      }
                    },
                  ),
                  if (error case final message?) ...[
                    const SizedBox(height: 8),
                    InlineFormError(message),
                  ],
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                SubmitButton(
                  onPressed: () async {
                    setDialogState(() => error = null);
                    try {
                      await _horizon.update(
                        'procurement_requests',
                        request.id,
                        {'status': selectedStatus},
                      );

                      if (context.mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Status updated successfully'),
                          ),
                        );
                        _fetchRequests();
                      }
                    } catch (e) {
                      if (context.mounted) {
                        setDialogState(() => error = friendlyError(e));
                      }
                    }
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  IconData _statusIcon(String status) => switch (status) {
    'Approved' => Icons.check,
    'Rejected' => Icons.close,
    'Ordered' => Icons.local_shipping_outlined,
    'Delivered' => Icons.inventory_2_outlined,
    _ => Icons.schedule,
  };

  static final _stamp = DateFormat('MMM d · h:mm a');

  /// "Oct 3 · 4:22 PM", plus when the status last changed if an admin has touched it.
  String _when(HorizonRecord r) {
    DateTime? t(String f) => DateTime.tryParse(r.getStringValue(f))?.toLocal();
    final created = t('created');
    final updated = t('updated');
    if (created == null) return '';
    final changed =
        updated != null && updated.difference(created).inSeconds > 5;
    return changed
        ? '${_stamp.format(created)}  ·  updated ${_stamp.format(updated)}'
        : _stamp.format(created);
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'Pending':
        return C.warn;
      case 'Approved':
        return C.ok;
      case 'Rejected':
        return C.danger;
      case 'Ordered':
        return C.text; // in transit: neutral, the truck icon carries it
      case 'Delivered':
        return C.muted; // done: recedes
      default:
        return C.muted;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdmin = _horizon.isAdmin;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Procurement Requests'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _fetchRequests,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _requests.isEmpty
          ? Center(
              child: Text(
                'No requests yet',
                style: TextStyle(fontSize: 18, color: C.muted),
              ),
            )
          : RefreshIndicator(
              onRefresh: _fetchRequests,
              child: ListView.builder(
                padding: const EdgeInsets.all(16.0),
                itemCount: _requests.length,
                itemBuilder: (context, index) {
                  final request = _requests[index];
                  final itemName = request.getStringValue('item_name');
                  final quantity = request.getIntValue('quantity');
                  final department = request.getStringValue('department');
                  final justification = request.getStringValue('justification');
                  final link = request.getStringValue('vendor_link');
                  final status = request.getStringValue('status');
                  final userDisplayName = getUserDisplayName(request);

                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: FocusInkWell(
                      onTap: isAdmin
                          ? () => _showUpdateStatusDialog(request)
                          : null,
                      borderRadius: BorderRadius.circular(4),
                      child: Padding(
                        padding: const EdgeInsets.all(16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        '${quantity}x $itemName',
                                        style: const TextStyle(
                                          fontSize: 18,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        'Requested by: $userDisplayName • $department',
                                        style: TextStyle(
                                          fontSize: 14,
                                          color: C.muted,
                                        ),
                                      ),
                                      const SizedBox(height: 4),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.schedule,
                                            size: 13,
                                            color: C.muted,
                                          ),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: Text(
                                              _when(request),
                                              style: TextStyle(
                                                fontSize: 12,
                                                color: C.muted,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                StatusTag(
                                  status,
                                  _getStatusColor(status),
                                  icon: _statusIcon(status),
                                ),
                              ],
                            ),
                            const Divider(height: 24),
                            const Text(
                              'Justification:',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              justification,
                              style: const TextStyle(fontSize: 14),
                            ),
                            if (link.isNotEmpty) ...[
                              const SizedBox(height: 12),
                              const Text(
                                'Purchase Link:',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 4),
                              GestureDetector(
                                onTap: () {
                                  // Member-entered link: only ever open web pages, never other app schemes
                                  final uri = _purchaseUri(link);
                                  if (uri != null) {
                                    launchUrl(
                                      uri,
                                      mode: LaunchMode.externalApplication,
                                    );
                                  }
                                },
                                child: Text(
                                  link,
                                  style: TextStyle(
                                    fontSize: 14,
                                    color: C.accent,
                                    decoration: TextDecoration.underline,
                                  ),
                                ),
                              ),
                            ],
                            if (isAdmin) ...[
                              const SizedBox(height: 12),
                              Text(
                                'Tap to update status',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: C.muted,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
      floatingActionButton: FloatingActionButton(
        onPressed: _showSubmitRequestSheet,
        tooltip: 'Submit Request',
        child: const Icon(Icons.add),
      ),
    );
  }
}
