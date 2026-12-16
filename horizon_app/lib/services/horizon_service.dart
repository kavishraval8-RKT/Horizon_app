import 'dart:async';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class HorizonRecord {
  const HorizonRecord(this.data);

  final Map<String, dynamic> data;

  String get id => getStringValue('id');
  String getStringValue(String field) => data[field]?.toString() ?? '';
  int getIntValue(String field) => (data[field] as num?)?.toInt() ?? 0;

  HorizonRecord? related(String field) {
    final value = data[field];
    return value is Map<String, dynamic> ? HorizonRecord(value) : null;
  }
}

class StockLine {
  const StockLine(
    this.itemId,
    this.action,
    this.quantity, {
    this.notes,
    this.photo,
  });

  final String itemId;
  final String action;
  final int quantity;
  final String? notes;
  final XFile? photo;
}

class HorizonService {
  factory HorizonService() => _instance;
  HorizonService._();
  static final _instance = HorizonService._();

  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _key = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
  static const _bucket = 'ledger-photos';

  final signedIn = ValueNotifier(false);
  SupabaseClient? _client;
  HorizonRecord? currentUser;

  SupabaseClient get _db =>
      _client ??
      (throw const HorizonError(
        'Set SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY to connect Horizon.',
      ));

  bool get isAdmin => currentUser?.getStringValue('role') == 'admin';

  Future<void> init() async {
    if (_client != null || _url.isEmpty || _key.isEmpty) return;
    final uri = Uri.tryParse(_url);
    if (uri == null ||
        uri.scheme != 'https' ||
        !uri.hasAuthority ||
        !_key.startsWith('sb_publishable_')) {
      throw const HorizonError(
        'Supply a Supabase HTTPS project URL and its publishable key.',
      );
    }
    await Supabase.initialize(
      url: _url,
      publishableKey: _key,
      authOptions: const FlutterAuthClientOptions(detectSessionInUri: false),
    );
    _client = Supabase.instance.client;
    _db.auth.onAuthStateChange.listen(
      (change) {
        if (change.event == AuthChangeEvent.signedOut) _setUser(null);
      },
      onError: (Object _) {
        // A temporary refresh error does not invalidate a usable session.
      },
    );

    final restored = _db.auth.currentUser;
    if (restored != null) {
      try {
        await _loadProfile(restored).timeout(const Duration(seconds: 8));
      } catch (_) {
        // A fresh sign-in can restore access when the service is reachable.
      }
    }
  }

  Future<void> login(String email, String password) async {
    final response = await _db.auth.signInWithPassword(
      email: email,
      password: password,
    );
    final user = response.user;
    if (user == null) {
      throw const HorizonError('Horizon could not sign you in.');
    }
    try {
      await _loadProfile(user);
    } catch (_) {
      await logout();
      rethrow;
    }
  }

  Future<void> _loadProfile(User user) async {
    final row = await _db
        .from('profiles')
        .select('id,name,role,active')
        .eq('id', user.id)
        .maybeSingle();
    if (_db.auth.currentUser?.id != user.id) return;
    if (row == null || row['active'] != true) {
      throw const HorizonError('Ask a Horizon admin to activate your account.');
    }
    _setUser(HorizonRecord({...row, 'email': user.email}));
  }

  void _setUser(HorizonRecord? user) {
    currentUser = user;
    signedIn.value = user != null;
  }

  Future<void> logout() async {
    _setUser(null);
    try {
      await _db.auth.signOut();
    } on AuthRetryableFetchException {
      // The SDK discards the local session before the remote sign-out request.
    }
  }

  Future<void> changeName(String name) async {
    final user = currentUser;
    if (user == null) throw const HorizonError('Your login has expired.');
    await _db
        .from('profiles')
        .update({'name': name})
        .eq('id', user.id)
        .select('id')
        .single();
    if (currentUser?.id == user.id) {
      _setUser(HorizonRecord({...user.data, 'name': name}));
    }
  }

  Future<void> changePassword(
    String currentPassword,
    String newPassword,
  ) async {
    await _db.auth.updateUser(
      UserAttributes(currentPassword: currentPassword, password: newPassword),
    );
  }

  Future<List<HorizonRecord>> rows(
    String table, {
    String select = '*',
    Map<String, Object> equals = const {},
    String? fromColumn,
    String? fromValue,
    String? nullColumn,
    required String order,
    String idColumn = 'id',
    bool ascending = true,
    int offset = 0,
    int? limit,
  }) async {
    const pageSize = 500;
    final records = <HorizonRecord>[];
    for (var start = offset; ; start += pageSize) {
      final count = limit == null
          ? pageSize
          : min(pageSize, limit - records.length);
      if (count <= 0) return records;
      var query = _db.from(table).select(select).match(equals);
      if (nullColumn != null) query = query.isFilter(nullColumn, null);
      if (fromColumn != null && fromValue != null) {
        query = query.gte(fromColumn, fromValue);
      }
      var ordered = query.order(order, ascending: ascending);
      if (order != idColumn) ordered = ordered.order(idColumn);
      final page = await ordered.range(start, start + count - 1);
      records.addAll(page.map(HorizonRecord.new));
      if (page.length < count) return records;
    }
  }

  Future<void> create(
    String table,
    Map<String, dynamic> fields, {
    String? id,
  }) async {
    if (id == null) {
      await _db.from(table).insert(fields);
    } else {
      await _db
          .from(table)
          .upsert(
            {...fields, 'id': id},
            onConflict: 'id',
            ignoreDuplicates: true,
          );
    }
  }

  Future<void> update(
    String table,
    String id,
    Map<String, dynamic> fields,
  ) async {
    await _db.from(table).update(fields).eq('id', id).select('id').single();
  }

  Future<void> delete(String table, String id) async {
    await _db.from(table).delete().eq('id', id).select('id').single();
  }

  Future<void> editInventory(String id, String name, int total) async {
    await _db.rpc(
      'edit_inventory',
      params: {'item_id': id, 'item_name': name, 'new_total': total},
    );
  }

  Future<void> archiveInventory(String id) async {
    await _db.rpc('archive_inventory', params: {'item_id': id});
  }

  Future<void> checkInAttendance(String sessionId, String memberId) async {
    await _db.rpc(
      'attendance_check_in',
      params: {'session_id': sessionId, 'target_member': memberId},
    );
  }

  Future<void> assignAttendanceCard(String uid, String memberId) async {
    await _db.rpc(
      'assign_attendance_card',
      params: {'card_id': uid, 'target_member': memberId},
    );
  }

  Future<List<HorizonRecord>> teamProfiles() async {
    const pageSize = 500;
    final records = <HorizonRecord>[];
    for (var offset = 0; ; offset += pageSize) {
      final page = await _db
          .rpc('list_team_profiles')
          .order('name')
          .order('id')
          .range(offset, offset + pageSize - 1);
      records.addAll(PostgrestList.from(page as List).map(HorizonRecord.new));
      if (records.length < offset + pageSize) return records;
    }
  }

  Future<void> setTeamProfileActive(String memberId, bool active) async {
    await _db.rpc(
      'set_team_profile_active',
      params: {'member_id': memberId, 'profile_active': active},
    );
    final current = currentUser;
    if (!active && current?.id == memberId) await logout();
  }

  Future<String> addTeamMember({
    required String name,
    required String email,
    required String role,
    required bool active,
    String? cardId,
  }) async {
    try {
      final response = await _db.functions.invoke(
        'add-team-member',
        body: {
          'name': name,
          'email': email,
          'role': role,
          'active': active,
          'card_uid': ?cardId,
        },
      );
      final data = response.data;
      if (data is Map && data['initial_password'] is String) {
        return data['initial_password'] as String;
      }
      throw const HorizonError('Horizon did not return the initial password.');
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['message'] is String) {
        throw HorizonError(details['message'] as String);
      }
      throw const HorizonError(
        'Could not add the team member. Please try again.',
      );
    }
  }

  Future<void> resetTeamMemberPassword(String memberId, String password) async {
    try {
      final response = await _db.functions.invoke(
        'add-team-member',
        body: {
          'action': 'reset_password',
          'member_id': memberId,
          'password': password,
        },
      );
      final data = response.data;
      if (data is Map && data['updated'] == true) return;
      throw const HorizonError('Horizon could not confirm the password reset.');
    } on FunctionException catch (error) {
      final details = error.details;
      if (details is Map && details['message'] is String) {
        throw HorizonError(details['message'] as String);
      }
      throw const HorizonError(
        'Could not reset the password. Please try again.',
      );
    }
  }

  Future<void> unlinkAttendanceCard(String uid) async {
    await _db.from('attendance_cards').delete().eq('card_uid', uid);
  }

  VoidCallback watchAttendance(VoidCallback refresh) {
    final client = _client;
    if (client == null) return () {};
    final channel = client
        .channel('attendance-overview-${newId()}')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'attendance_sessions',
          callback: (_) => refresh(),
        )
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) refresh();
        });
    return () => unawaited(client.removeChannel(channel));
  }

  Future<void> checkOutAttendance(String sessionId) async {
    await _db.rpc('attendance_check_out', params: {'session_id': sessionId});
  }

  Future<List<({HorizonRecord item, int quantity})>> currentHoldings() async {
    final user = currentUser;
    if (user == null) return [];
    final logs = await rows(
      'inventory_logs',
      equals: {'user': user.id},
      select:
          'id,item,action,quantity,created,item_record:inventory(id,name,category,department)',
      order: 'created',
    );
    final items = {
      for (final log in logs)
        log.getStringValue('item'): ?log.related('item_record'),
    };
    return [
      for (final entry in holdings(logs).entries)
        if (entry.value > 0 && items.containsKey(entry.key))
          (item: items[entry.key]!, quantity: entry.value),
    ]..sort(
      (a, b) => a.item
          .getStringValue('name')
          .compareTo(b.item.getStringValue('name')),
    );
  }

  Future<void> applyStock(String operationId, List<StockLine> lines) async {
    final actor = currentUser?.id;
    if (actor == null) {
      throw const HorizonError('Your login has expired. Sign in again.');
    }
    if (lines.isEmpty) return;
    final payload = <Map<String, dynamic>>[];
    for (final line in lines) {
      final photo = line.photo;
      payload.add({
        'item': line.itemId,
        'action': line.action,
        'quantity': line.quantity,
        'notes': line.notes ?? '',
        if (photo != null)
          'photo': await _uploadPhoto(actor, operationId, photo),
      });
    }
    if (currentUser?.id != actor) {
      throw const HorizonError('Your login has changed. Try again.');
    }
    try {
      await _db.rpc(
        'apply_stock',
        params: {'operation_id': operationId, 'lines': payload},
      );
    } on PostgrestException catch (error) {
      if (error.code != 'P0001') rethrow;
      final detail = error.details;
      throw StockRejected(error.message, detail is String ? detail : null);
    }
  }

  Future<String> _uploadPhoto(
    String actor,
    String operationId,
    XFile photo,
  ) async {
    if (await photo.length() > 5 * 1024 * 1024) {
      throw const HorizonError('Choose a photo smaller than 5 MB.');
    }
    final bytes = await photo.readAsBytes();
    final extension = photo.name.split('.').last.toLowerCase();
    final (suffix, mime) = switch (extension) {
      'png' => ('png', 'image/png'),
      'webp' => ('webp', 'image/webp'),
      _ => ('jpg', 'image/jpeg'),
    };
    final path = '$actor/$operationId/${sha256.convert(bytes)}.$suffix';
    final shouldUpload = await _db.rpc<bool>(
      'reserve_ledger_photo',
      params: {'photo_path': path},
    );
    if (!shouldUpload) return path;
    try {
      await _db.storage
          .from(_bucket)
          .uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: mime),
          );
    } on StorageException catch (e) {
      // Retry with the same content-addressed photo after an ambiguous response.
      if (e.statusCode != '409' && e.error?.toLowerCase() != 'duplicate') {
        rethrow;
      }
    }
    return path;
  }

  Future<String> photoUrl(String path) =>
      _db.storage.from(_bucket).createSignedUrl(path, 300);

  Future<List<String>> expiredLedgerPhotoPaths() async {
    final paths = await _db.rpc<List<dynamic>>('expired_ledger_photo_paths');
    return paths.cast<String>();
  }

  Future<int> removeExpiredLedgerPhotos(List<String> paths) async {
    final removed = await _db.storage.from(_bucket).remove(paths);
    return removed.length;
  }

  static String newId() {
    final random = Random.secure();
    final bytes = List.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 15) | 64;
    bytes[8] = (bytes[8] & 63) | 128;
    final hex = bytes
        .map((byte) => byte.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
  }
}

class HorizonError implements Exception {
  const HorizonError(this.message);
  final String message;
}

class StockRejected extends HorizonError {
  const StockRejected(super.message, this.itemId);
  final String? itemId;
}

String normalizeRfidCardId(String uid) =>
    uid.replaceAll(RegExp(r'[\s:-]'), '').toUpperCase();

final _rfidCardIdPattern = RegExp(
  r'^(?:[0-9A-F]{8}|[0-9A-F]{14}|[0-9A-F]{20})$',
);

bool isRfidCardId(String uid) => _rfidCardIdPattern.hasMatch(uid);

String friendlyError(Object error) {
  if (error is HorizonError) return error.message;
  if (error is http.ClientException ||
      error is AuthRetryableFetchException ||
      error is TimeoutException) {
    return 'Could not reach Horizon. Check your connection and try again.';
  }
  if (error is AuthException) {
    if (error.code == 'invalid_credentials') {
      return 'The email or password is incorrect.';
    }
    if (error.code == 'over_request_rate_limit') {
      return 'Too many requests. Try again in a moment.';
    }
    if (error.statusCode == '401') {
      return 'Your login has expired. Sign in again.';
    }
    return error.message;
  }
  if (error is StorageException) {
    return 'Could not open or upload the ledger photo. Try again.';
  }
  if (error is PostgrestException) {
    return switch (error.code) {
      'P0001' => error.message,
      '23P01' => 'That slot overlaps an existing booking.',
      '23514' => 'One or more values are outside the allowed limits.',
      '42501' => 'You do not have permission for this action.',
      'PGRST116' => 'This record is unavailable or you do not have permission.',
      'PGRST202' => 'This Horizon database feature has not been set up yet.',
      'PGRST205' => 'The Horizon database has not been set up yet.',
      _ => 'Horizon could not save or load this information. Try again.',
    };
  }
  return 'Something went wrong. Please try again.';
}

/// Parts checked out to one member, calculated from their ledger in time order.
Map<String, int> holdings(Iterable<HorizonRecord> logsOldestFirst) {
  final out = <String, int>{};
  for (final log in logsOldestFirst) {
    final item = log.getStringValue('item');
    final quantity = log.getIntValue('quantity');
    switch (log.getStringValue('action')) {
      case 'Checked Out':
        out[item] = (out[item] ?? 0) + quantity;
      case 'Returned' || 'Returned Damaged':
        out[item] = max(0, (out[item] ?? 0) - quantity);
    }
  }
  return out;
}
