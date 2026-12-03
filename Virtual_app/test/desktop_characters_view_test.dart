import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/providers/character_provider.dart';
import 'package:virtual/providers/chat_provider.dart';
import 'package:virtual/providers/settings_provider.dart';
import 'package:virtual/views/desktop/desktop_characters_view.dart';

void main() {
  Provider.debugCheckInvalidValueType = null;

  testWidgets('DesktopCharactersView renders master list and studio inspector', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = await AppDatabase.init();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsProvider(prefs)),
          ChangeNotifierProvider(create: (_) => CharacterProvider(db)),
          ChangeNotifierProvider(create: (_) => ChatProvider(db)),
          Provider<AppDatabase>.value(value: db),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopCharactersView(),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopCharactersView), findsOneWidget);
    expect(find.text('角色工坊'), findsOneWidget);
    expect(find.text('新建角色'), findsOneWidget);
  });
}
