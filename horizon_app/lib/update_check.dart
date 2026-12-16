import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

const _repository = 'kavishraval8-RKT/Horizon_app';
const _apkName = 'Horizon.apk';
const _appInfo = MethodChannel('horizon/app_info');
final _stableVersion = RegExp(r'^v?(\d+)\.(\d+)(?:\.(\d+))?$');

bool get supportsApkUpdates =>
    !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

Future<String?> installedAppVersion() async {
  try {
    return await _appInfo.invokeMethod<String>('versionName');
  } on PlatformException {
    return null;
  } on MissingPluginException {
    return null;
  }
}

bool isNewer(String latest, String current) {
  final candidate = _stableVersion.firstMatch(latest);
  final installed = _stableVersion.firstMatch(current);
  if (candidate == null || installed == null) return false;
  for (var part = 1; part <= 3; part++) {
    final next = BigInt.parse(candidate[part] ?? '0');
    final previous = BigInt.parse(installed[part] ?? '0');
    if (next != previous) return next > previous;
  }
  return false;
}

class HorizonUpdate {
  const HorizonUpdate(this.tag, this.downloadUri);

  final String tag;
  final Uri downloadUri;
}

/// Returns a newer stable release only after its universal APK is uploaded.
Future<HorizonUpdate?> fetchHorizonUpdate(
  http.Client client,
  String installedVersion,
) async {
  try {
    final response = await client
        .get(
          Uri.https('api.github.com', '/repos/$_repository/releases/latest'),
          headers: {'Accept': 'application/vnd.github+json'},
        )
        .timeout(const Duration(seconds: 8));
    if (response.statusCode != 200) return null;

    final release = jsonDecode(response.body);
    if (release is! Map<String, dynamic> ||
        release['draft'] != false ||
        release['prerelease'] != false) {
      return null;
    }
    final tag = release['tag_name'];
    final assets = release['assets'];
    if (tag is! String || !isNewer(tag, installedVersion) || assets is! List) {
      return null;
    }

    // Only open the versioned universal APK on Horizon's own GitHub repository.
    final download = Uri.https(
      'github.com',
      '/$_repository/releases/download/$tag/$_apkName',
    );
    for (final asset in assets) {
      if (asset is Map<String, dynamic> &&
          asset['name'] == _apkName &&
          asset['state'] == 'uploaded' &&
          asset['browser_download_url'] == download.toString()) {
        return HorizonUpdate(tag, download);
      }
    }
  } on Exception {
    // A temporary GitHub or network failure should never interrupt app use.
  }
  return null;
}
