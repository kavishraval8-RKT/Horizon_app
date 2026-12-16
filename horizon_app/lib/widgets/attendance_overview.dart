import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../screens/attendance_screen.dart';
import '../services/horizon_service.dart';
import '../theme.dart';

class AttendanceOverview extends StatefulWidget {
  const AttendanceOverview({super.key});

  @override
  State<AttendanceOverview> createState() => _AttendanceOverviewState();
}

class _AttendanceOverviewState extends State<AttendanceOverview> {
  final _horizon = HorizonService();
  late Future<({int inside, int total, int today, List<HorizonRecord> recent})>
  _overview = _load();
  late final VoidCallback _stopWatching;

  @override
  void initState() {
    super.initState();
    _stopWatching = _horizon.watchAttendance(_refresh);
  }

  @override
  void dispose() {
    _stopWatching();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() => _overview = _load());
  }

  Future<({int inside, int total, int today, List<HorizonRecord> recent})>
  _load() async {
    final actor = _horizon.currentUser?.id;
    if (actor == null) throw const HorizonError('Sign in to view attendance.');
    final admin = _horizon.isAdmin;
    final filter = admin ? const <String, Object>{} : {'member_id': actor};
    final today = DateUtils.dateOnly(DateTime.now()).toUtc().toIso8601String();
    final results = await Future.wait([
      _horizon.rows(
        'attendance_sessions',
        select: 'id,member_id',
        equals: filter,
        nullColumn: 'checked_out_at',
        order: 'id',
      ),
      _horizon.rows(
        'attendance_sessions',
        select: 'id,member_id',
        equals: filter,
        fromColumn: 'checked_in_at',
        fromValue: today,
        order: 'id',
      ),
      if (admin)
        _horizon.rows(
          'profiles',
          select: 'id',
          equals: {'active': true},
          order: 'id',
        )
      else
        _horizon.rows(
          'attendance_sessions',
          select: 'id,checked_in_at,checked_out_at',
          equals: filter,
          order: 'checked_in_at',
          ascending: false,
          limit: 3,
        ),
    ]);
    final active = admin ? results[2].map((row) => row.id).toSet() : {actor};
    final inside = results[0]
        .where((row) => active.contains(row.getStringValue('member_id')))
        .length;
    final todayCount = admin
        ? results[1]
              .map((row) => row.getStringValue('member_id'))
              .where(active.contains)
              .toSet()
              .length
        : results[1].length;
    return (
      inside: inside,
      total: active.length,
      today: todayCount,
      recent: admin ? const <HorizonRecord>[] : results[2],
    );
  }

  @override
  Widget build(BuildContext context) {
    final admin = _horizon.isAdmin;
    final stamp = DateFormat.MMMd().add_jm();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder(
          future: _overview,
          builder: (context, snapshot) {
            final data = snapshot.data;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    IconTile(Icons.how_to_reg_outlined, C.ok, size: 36),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text(
                          admin ? 'Team attendance' : 'My attendance',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  DateFormat.yMMMMEEEEd().format(DateTime.now()),
                  style: TextStyle(color: C.muted),
                ),
                const SizedBox(height: 10),
                if (data != null) ...[
                  if (admin)
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 16,
                      runSpacing: 8,
                      children: [
                        ExcludeSemantics(
                          child: CustomPaint(
                            painter: _AttendancePie(
                              data.inside,
                              data.total,
                              C.ok,
                              C.muted,
                              C.surface,
                            ),
                            child: SizedBox.square(
                              dimension: 96,
                              child: Center(
                                child: Text(
                                  '${data.inside}/${data.total}',
                                  style: mono.copyWith(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${data.total} active ${data.total == 1 ? 'member' : 'members'}',
                            ),
                            Text(
                              '${data.inside} checked in now',
                              style: TextStyle(color: C.ok),
                            ),
                            Text(
                              '${data.total - data.inside} not checked in',
                              style: TextStyle(color: C.muted),
                            ),
                            Text('${data.today} checked in today'),
                          ],
                        ),
                      ],
                    )
                  else ...[
                    StatusTag(
                      data.inside > 0 ? 'Checked in now' : 'Not checked in',
                      data.inside > 0 ? C.ok : C.muted,
                      icon: data.inside > 0 ? Icons.login : Icons.logout,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${data.today} ${data.today == 1 ? 'check-in' : 'check-ins'} today',
                    ),
                    const SizedBox(height: 12),
                    if (data.recent.isEmpty)
                      const Text('No attendance recorded yet.')
                    else ...[
                      Text(
                        'Recent sessions',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      for (final session in data.recent)
                        Padding(
                          padding: const EdgeInsets.only(top: 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Checked in ${stamp.format(DateTime.parse(session.getStringValue('checked_in_at')).toLocal())}',
                              ),
                              Text(
                                session.getStringValue('checked_out_at').isEmpty
                                    ? 'Still checked in'
                                    : 'Checked out ${stamp.format(DateTime.parse(session.getStringValue('checked_out_at')).toLocal())}',
                                style: TextStyle(color: C.muted),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ],
                ] else if (snapshot.hasError)
                  Text(
                    friendlyError(snapshot.error!),
                    style: TextStyle(color: C.danger),
                  )
                else
                  const LinearProgressIndicator(
                    semanticsLabel: 'Loading attendance overview',
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.event_available_outlined),
                  label: Text(admin ? 'Manage attendance' : 'View attendance'),
                  onPressed: () async {
                    await Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const AttendanceScreen(),
                      ),
                    );
                    _refresh();
                  },
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _AttendancePie extends CustomPainter {
  const _AttendancePie(
    this.inside,
    this.total,
    this.present,
    this.away,
    this.surface,
  );

  final int inside;
  final int total;
  final Color present;
  final Color away;
  final Color surface;

  @override
  void paint(Canvas canvas, Size size) {
    const stroke = 10.0;
    final bounds = (Offset.zero & size).deflate(stroke / 2);
    final ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = inside == total && total > 0 ? present : away;
    canvas.drawOval(bounds, ring);
    if (total == 0 || inside == 0 || inside == total) return;
    const start = -math.pi / 2;
    final sweep = 2 * math.pi * inside / total;
    canvas.drawArc(bounds, start, sweep, false, ring..color = present);
    final divider = Paint()
      ..color = surface
      ..strokeWidth = 2;
    for (final angle in [start, start + sweep]) {
      final direction = Offset(math.cos(angle), math.sin(angle));
      final radius = bounds.width / 2;
      canvas.drawLine(
        bounds.center + direction * (radius - stroke / 2),
        bounds.center + direction * (radius + stroke / 2),
        divider,
      );
    }
  }

  @override
  bool shouldRepaint(_AttendancePie oldDelegate) =>
      inside != oldDelegate.inside ||
      total != oldDelegate.total ||
      present != oldDelegate.present ||
      away != oldDelegate.away ||
      surface != oldDelegate.surface;
}
