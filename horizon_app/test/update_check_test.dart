import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:horizon_app/update_check.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _url =
    'https://github.com/kavishraval8-RKT/Horizon_app/releases/download/v2.1.0/Horizon.apk';
const _apk = {
  'name': 'Horizon.apk',
  'state': 'uploaded',
  'browser_download_url': _url,
};

Map<String, dynamic> _release() => {
  'tag_name': 'v2.1.0',
  'draft': false,
  'prerelease': false,
  'assets': [_apk],
};

Future<HorizonUpdate?> _check(
  Object payload, {
  int statusCode = 200,
  String installed = '2.0.0',
}) async {
  final client = MockClient((request) async {
    expect(
      request.url.toString(),
      'https://api.github.com/repos/kavishraval8-RKT/Horizon_app/releases/latest',
    );
    return http.Response(jsonEncode(payload), statusCode);
  });
  try {
    return await fetchHorizonUpdate(client, installed);
  } finally {
    client.close();
  }
}

void main() {
  test('version comparison', () {
    expect(isNewer('v1.2.0', '1.1.0'), isTrue);
    expect(isNewer('v1.10.0', '1.9.9'), isTrue); // numeric, not alphabetical
    expect(isNewer('v2.0', '1.9.9'), isTrue);
    expect(isNewer('v1.1.0', '1.1.0'), isFalse);
    expect(isNewer('v1.0.9', '1.1.0'), isFalse);
    expect(isNewer('garbage', '1.1.0'), isFalse);
    expect(isNewer('v2.1.0-beta.1', '2.0.0'), isFalse);
    expect(isNewer('v2.1.0', 'unknown'), isFalse);
  });

  test(
    'returns the uploaded universal APK for a newer stable release',
    () async {
      final update = await _check(_release());
      expect(update?.tag, 'v2.1.0');
      expect(update?.downloadUri.toString(), _url);
      expect(await _check(_release(), installed: '2.1.0'), isNull);
    },
  );

  test('skips releases when the exact universal APK is unavailable', () async {
    for (final asset in [
      {..._apk, 'state': 'starter'},
      {..._apk, 'name': 'Horizon-arm64.apk'},
      {..._apk, 'browser_download_url': 'https://example.org/Horizon.apk'},
      {..._apk, 'browser_download_url': _url.replaceFirst('2.1.0', '2.0.0')},
    ]) {
      expect(
        await _check({
          ..._release(),
          'assets': [asset],
        }),
        isNull,
      );
    }
    expect(await _check({..._release(), 'draft': true}), isNull);
    expect(await _check({..._release(), 'prerelease': true}), isNull);
    expect(await _check(['malformed release']), isNull);
    expect(await _check(_release(), statusCode: 403), isNull);
  });
}
