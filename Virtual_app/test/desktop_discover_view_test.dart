import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/models/community_post.dart';
import 'package:virtual/providers/auth_provider.dart';
import 'package:virtual/providers/settings_provider.dart';
import 'package:virtual/views/desktop/desktop_discover_view.dart';

void main() {
  Provider.debugCheckInvalidValueType = null;

  testWidgets('DesktopDiscoverView renders category tabs and post feed container', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = await AppDatabase.init();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsProvider(prefs)),
          ChangeNotifierProvider(create: (_) => AuthProvider(prefs)),
          Provider<AppDatabase>.value(value: db),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: DesktopDiscoverView(
              initialPosts: [
                CommunityPost(
                  id: 'post_1',
                  author: Creator(id: 'u1', name: '测试创作者'),
                  title: '动态标题',
                  content: '这是桌面端社区的第一条测试动态！',
                  type: PostType.text,
                  likes: 42,
                  comments: 5,
                ),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopDiscoverView), findsOneWidget);
    expect(find.text('社区发现'), findsOneWidget);
    expect(find.text('发布动态'), findsOneWidget);
    expect(find.text('测试创作者'), findsOneWidget);
  });
}
