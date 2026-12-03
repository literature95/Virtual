import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/providers/settings_provider.dart';
import 'package:virtual/providers/character_provider.dart';
import 'package:virtual/providers/chat_provider.dart';
import 'package:virtual/services/online_character_service.dart';
import 'package:virtual/views/desktop/desktop_home_view.dart';
import 'package:virtual/views/desktop/components/desktop_character_preview_drawer.dart';

void main() {
  Provider.debugCheckInvalidValueType = null;

  testWidgets('DesktopHomeView renders filter bar, search input, and category chips', (tester) async {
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
            body: DesktopHomeView(
              initialCharacters: [
                OnlineCharacter(
                  id: 'c1',
                  name: '测试角色',
                  description: '测试介绍',
                  tags: ['二次元'],
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopHomeView), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('全部'), findsOneWidget);
  });

  testWidgets('DesktopCharacterPreviewDrawer displays character details and buttons', (tester) async {
    bool chatClicked = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DesktopCharacterPreviewDrawer(
            name: '晓夜',
            summary: '24小时便利店店员',
            avatarUrl: null,
            greeting: '欢迎光临。',
            tags: const ['二次元', '治愈'],
            onStartChat: () => chatClicked = true,
            onClose: () {},
          ),
        ),
      ),
    );

    expect(find.text('晓夜'), findsOneWidget);
    expect(find.text('24小时便利店店员'), findsOneWidget);
    expect(find.text('立即对话'), findsOneWidget);

    await tester.tap(find.text('立即对话'));
    await tester.pump();
    expect(chatClicked, isTrue);
  });
}
