import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:horizon_app/main.dart';
import 'package:horizon_app/screens/home_screen.dart';
import 'package:horizon_app/screens/inventory_screen.dart';
import 'package:horizon_app/services/horizon_service.dart';
import 'package:horizon_app/theme.dart';

void main() {
  testWidgets('App starts with login screen', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    await HorizonService().init();

    await tester.pumpWidget(const HorizonApp());

    expect(find.text('Horizon'), findsOneWidget);
    expect(find.text('Rocketry Team Portal'), findsOneWidget);
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Login'), findsOneWidget);
  });

  testWidgets('Login is reachable on a narrow display with large text', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await HorizonService().init();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 480);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(const HorizonApp());
    await tester.ensureVisible(find.text('Login'));
    await tester.pumpAndSettle();

    expect(find.text('Login').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('A newer APK is offered before sign-in and can be dismissed', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await HorizonService().init();
    const appInfo = MethodChannel('horizon/app_info');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      appInfo,
      (call) async => call.method == 'versionName' ? '2.0.0' : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        appInfo,
        null,
      ),
    );

    await http.runWithClient(
      () async {
        await tester.pumpWidget(const HorizonApp());
        await tester.pumpAndSettle();
        expect(find.text('Horizon v2.1.0 is available.'), findsOneWidget);
        expect(find.text('Download APK').hitTestable(), findsOneWidget);
        expect(find.text('Login'), findsOneWidget);
        await tester.tap(find.text('Later'));
        await tester.pumpAndSettle();
        expect(find.text('Download APK'), findsNothing);
        expect(find.text('Login'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      () => MockClient(
        (_) async => http.Response('''
          {
            "tag_name": "v2.1.0",
            "draft": false,
            "prerelease": false,
            "assets": [{
              "name": "Horizon.apk",
              "state": "uploaded",
              "browser_download_url": "https://github.com/kavishraval8-RKT/Horizon_app/releases/download/v2.1.0/Horizon.apk"
            }]
          }
          ''', 200),
      ),
    );
  });

  testWidgets('Navigation keeps the selected destination when resized', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    await HorizonService().init();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);

    await tester.pumpWidget(
      MaterialApp(theme: buildTheme(lightPalette), home: const HomeScreen()),
    );
    await tester.pumpAndSettle();
    expect(find.text('My profile'), findsOneWidget);
    expect(find.text('My attendance'), findsOneWidget);
    expect(find.text('Checked out to me'), findsOneWidget);
    expect(find.text('My requests'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('My progress'), 180);
    expect(find.text('My progress'), findsOneWidget);
    final inventory = find.widgetWithText(NavigationDestination, 'Inventory');
    expect(inventory, findsOneWidget);
    await tester.tap(inventory);
    await tester.pumpAndSettle();
    expect(find.byType(InventoryScreen), findsOneWidget);
    expect(find.text('My attendance'), findsNothing);
    expect(find.text('Checked out to me'), findsNothing);
    final more = find.widgetWithText(NavigationDestination, 'More');
    await tester.tap(more);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
    expect(find.text('Appearance'), findsOneWidget);

    tester.view.physicalSize = const Size(1100, 800);
    await tester.pump();

    expect(find.byType(NavigationBar), findsNothing);
    expect(
      tester.widget<NavigationRail>(find.byType(NavigationRail)).selectedIndex,
      4,
    );
    expect(find.text('Appearance'), findsOneWidget);
    expect(tester.takeException(), isNull);

    expect(find.text('Attendance'), findsNothing);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    final attendance = find.text('My attendance');
    final holdings = find.text('Checked out to me');
    expect(
      tester.getTopLeft(attendance).dx,
      lessThan(tester.getTopLeft(holdings).dx),
    );

    tester.view.physicalSize = const Size(320, 640);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(find.byTooltip('Edit profile'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
