import 'package:flutter/material.dart';

import '../services/horizon_service.dart';
import '../theme.dart';

class BookingFormDialog extends StatefulWidget {
  const BookingFormDialog({
    super.key,
    required this.equipmentName,
    required this.onBook,
  });

  final String equipmentName;
  final Future<void> Function(DateTime start, DateTime end, String purpose)
  onBook;

  @override
  State<BookingFormDialog> createState() => _BookingFormDialogState();
}

class _BookingFormDialogState extends State<BookingFormDialog> {
  final _purpose = TextEditingController();
  final _errorKey = GlobalKey();
  late DateTime _date;
  late TimeOfDay _start;
  late TimeOfDay _end;
  String? _error;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final next = DateTime(
      now.year,
      now.month,
      now.day,
      now.hour,
      now.minute,
    ).add(Duration(minutes: 30 - now.minute % 30));
    final start = next.hour >= 23
        ? DateTime(next.year, next.month, next.day + 1, 9)
        : next;
    _date = DateUtils.dateOnly(start);
    _start = TimeOfDay.fromDateTime(start);
    _end = TimeOfDay.fromDateTime(start.add(const Duration(hours: 1)));
  }

  @override
  void dispose() {
    _purpose.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final date = await showDatePicker(
      context: context,
      firstDate: today,
      lastDate: DateTime(today.year, today.month, today.day + 90),
      initialDate: _date.isBefore(today) ? today : _date,
    );
    if (date == null || !mounted) return;
    setState(() {
      _date = date;
      _error = null;
    });
  }

  Future<void> _pickTime({required bool start}) async {
    final time = await showTimePicker(
      context: context,
      initialTime: start ? _start : _end,
      helpText: start ? 'Choose start time' : 'Choose end time',
      builder: (context, child) {
        final theme = Theme.of(context);
        final onPrimary = theme.colorScheme.onPrimary;
        return Theme(
          data: theme.copyWith(
            textSelectionTheme: TextSelectionThemeData(
              cursorColor: onPrimary,
              selectionColor: onPrimary.withValues(alpha: 0.12),
              selectionHandleColor: onPrimary,
            ),
          ),
          child: child!,
        );
      },
    );
    if (time == null || !mounted) return;
    setState(() {
      if (start) {
        _start = time;
      } else {
        _end = time;
      }
      _error = null;
    });
  }

  DateTime _onDate(TimeOfDay time) =>
      DateTime(_date.year, _date.month, _date.day, time.hour, time.minute);

  void _showError(String message) {
    setState(() {
      _error = message;
      _submitting = false;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final errorContext = _errorKey.currentContext;
      if (errorContext != null) Scrollable.ensureVisible(errorContext);
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final start = _onDate(_start);
    final end = _onDate(_end);
    if (!start.isAfter(DateTime.now()) || !end.isAfter(start)) {
      _showError('Choose a future start time and a later end time.');
      return;
    }
    setState(() {
      _error = null;
      _submitting = true;
    });
    try {
      await widget.onBook(start, end, _purpose.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      _showError(friendlyError(error));
    }
  }

  Widget _picker(String label, String value, VoidCallback onPressed) {
    return OutlinedButton(
      onPressed: _submitting ? null : onPressed,
      style: OutlinedButton.styleFrom(
        alignment: AlignmentDirectional.centerStart,
        minimumSize: const Size.fromHeight(48),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      ),
      child: Text('$label · $value'),
    );
  }

  @override
  Widget build(BuildContext context) {
    final date = MaterialLocalizations.of(context).formatMediumDate(_date);
    return PopScope(
      canPop: !_submitting,
      child: AlertDialog(
        scrollable: true,
        semanticLabel: 'Book a slot for ${widget.equipmentName}',
        title: const Text('Book a slot'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.equipmentName),
            const SizedBox(height: 12),
            _picker('Date', date, _pickDate),
            const SizedBox(height: 8),
            _picker(
              'Start time',
              _start.format(context),
              () => _pickTime(start: true),
            ),
            const SizedBox(height: 8),
            _picker(
              'End time',
              _end.format(context),
              () => _pickTime(start: false),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _purpose,
              enabled: !_submitting,
              decoration: const InputDecoration(
                labelText: 'Purpose (optional)',
              ),
            ),
            if (_error case final error?) ...[
              const SizedBox(height: 12),
              Semantics(
                key: _errorKey,
                liveRegion: true,
                child: Text(error, style: TextStyle(color: C.danger)),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
            onPressed: _submitting ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: _submitting ? null : _submit,
            child: Text(_submitting ? 'Booking…' : 'Book slot'),
          ),
        ],
      ),
    );
  }
}
