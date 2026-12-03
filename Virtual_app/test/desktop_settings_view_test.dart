import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/providers/settings_provider.dart';
import 'package:virtual/views/desktop/desktop_settings_view.dart';

void main() {
  Provider.debugCheckInvalidValueType = null;

  testWidgets('DesktopSettingsView renders two-column console and switches tabs',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final settingsProv = SettingsProvider(prefs);
    final db = await AppDatabase.init();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<SettingsProvider>.value(value: settingsProv),
          ChangeNotifierProvider<AppDatabase>.value(value: db),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopSettingsView(),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopSettingsView), findsOneWidget);
    expect(find.text('系统控制台'), findsOneWidget);
    expect(find.text('通用外观'), findsWidgets);
    expect(find.text('对话与推理'), findsWidgets);
    expect(find.text('快捷键与关于'), findsWidgets);

    // Switch to shortcuts tab
    await tester.tap(find.text('快捷键与关于').first);
    await tester.pumpAndSettle();

    expect(find.text('Ctrl + K'), findsOneWidget);
  });
}
