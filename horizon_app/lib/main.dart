import 'dart:async';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:url_launcher/url_launcher.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'services/horizon_service.dart';
import 'theme.dart';
import 'update_check.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await HorizonService().init();
  await loadThemeMode();

  runApp(const HorizonApp());
}

class HorizonApp extends StatefulWidget {
  const HorizonApp({super.key});

  @override
  State<HorizonApp> createState() => _HorizonAppState();
}

class _HorizonAppState extends State<HorizonApp> with WidgetsBindingObserver {
  final _updateClock = Stopwatch()..start();
  Duration? _lastUpdateCheck;
  HorizonUpdate? _update;
  String? _dismissedUpdate;
  bool _downloadFailed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    themeMode.addListener(_rebuild);
    HorizonService().signedIn.addListener(_rebuild);
    unawaited(_checkForUpdate());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    themeMode.removeListener(_rebuild);
    HorizonService().signedIn.removeListener(_rebuild);
    super.dispose();
  }

  void _rebuild() => setState(() {});

  // Phone switched light/dark: matters when the setting is "System"
  @override
  void didChangePlatformBrightness() => _rebuild();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_checkForUpdate());
  }

  Future<void> _checkForUpdate() async {
    if (!supportsApkUpdates) return;
    final now = _updateClock.elapsed;
    final lastCheck = _lastUpdateCheck;
    if (lastCheck != null && now - lastCheck < const Duration(hours: 1)) {
      return;
    }
    _lastUpdateCheck = now;
    final installed = await installedAppVersion();
    if (!mounted || installed == null) return;

    final client = http.Client();
    try {
      final update = await fetchHorizonUpdate(client, installed);
      if (!mounted || update == null || update.tag == _dismissedUpdate) return;
      setState(() => _update = update);
    } finally {
      client.close();
    }
  }

  Future<void> _downloadUpdate(HorizonUpdate update) async {
    if (_downloadFailed) setState(() => _downloadFailed = false);
    var opened = false;
    try {
      opened = await launchUrl(
        update.downloadUri,
        mode: LaunchMode.externalApplication,
      );
    } on Exception {
      // The banner remains available for another attempt.
    }
    if (mounted && !opened && _update == update) {
      setState(() => _downloadFailed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final systemDark =
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
        Brightness.dark;
    final dark = switch (themeMode.value) {
      ThemeMode.dark => true,
      ThemeMode.light => false,
      ThemeMode.system => systemDark,
    };
    C.p = dark ? darkPalette : lightPalette;
    final update = _update;

    return MaterialApp(
      // Screens read colours from C directly, so rebuild the whole tree when they change.
      key: ValueKey((dark, HorizonService().signedIn.value)),
      title: 'Horizon',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(C.p),
      builder: (context, child) => Column(
        children: [
          if (update != null)
            SafeArea(
              bottom: false,
              child: MaterialBanner(
                content: Semantics(
                  liveRegion: true,
                  child: Text(
                    _downloadFailed
                        ? 'Could not open GitHub. Try downloading again.'
                        : 'Horizon ${update.tag} is available.',
                  ),
                ),
                actions: [
                  TextButton(
                    onPressed: () => setState(() {
                      _dismissedUpdate = update.tag;
                      _update = null;
                      _downloadFailed = false;
                    }),
                    child: const Text('Later'),
                  ),
                  TextButton(
                    onPressed: () => _downloadUpdate(update),
                    child: const Text('Download APK'),
                  ),
                ],
              ),
            ),
          Expanded(key: const ValueKey('app-content'), child: child!),
        ],
      ),
      home: HorizonService().signedIn.value
          ? const HomeScreen()
          : const LoginScreen(),
    );
  }
}
