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
    // 发现页竖屏卡片舞台按产品默认窗口尺寸（WindowOptions size 1280x820）设计
    tester.view.physicalSize = const Size(1280, 820);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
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

    // 执行 addPostFrameCallback 的数据加载，并冲刷网络失败/退避产生的定时器
    await tester.pump();
    await tester.pump(const Duration(seconds: 60));

    expect(find.byType(DesktopDiscoverView), findsOneWidget);
    // 发现视图已重构为竖屏卡片舞台：断言分类 Tab 与「换一批」刷新按钮仍在
    expect(find.text('全部'), findsOneWidget);
    expect(find.byTooltip('换一批内容'), findsOneWidget);
  });
}
