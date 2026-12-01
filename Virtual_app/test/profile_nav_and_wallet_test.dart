import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:virtual/data/app_database.dart';
import 'package:virtual/main.dart';
import 'package:virtual/route/app_router.dart';
import 'package:virtual/views/wallet/wallet_page.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  testWidgets('我的页面：五大核心功能金刚区（消息、委托、虚拟币、角色、API）全部渲染并存在对应入口', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final prefs = await SharedPreferences.getInstance();
    final db = await AppDatabase.init();

    await tester.pumpWidget(buildAppProviders(
      prefs: prefs,
      database: db,
      child: MaterialApp.router(routerConfig: AppRouter.router),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    // 导航到 /profile
    AppRouter.router.go('/profile');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 1. 验证五大核心快捷入口文字
    expect(find.text('消息'), findsWidgets);
    expect(find.text('委托'), findsWidgets);
    expect(find.text('虚拟币'), findsWidgets);
    expect(find.text('角色'), findsWidgets);
    expect(find.text('API'), findsWidgets);

    // 2. 验证钱包资产与消息对话中心列表项
    expect(find.text('虚拟币钱包'), findsOneWidget);
    expect(find.text('消息与对话中心'), findsOneWidget);
    expect(find.text('我的角色卡'), findsOneWidget);
    expect(find.text('我的 API'), findsOneWidget);
  });

  testWidgets('从我的页面点击「虚拟币」金刚区或钱包卡片，可成功跳转至 WalletPage 页面', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final prefs = await SharedPreferences.getInstance();
    final db = await AppDatabase.init();

    await tester.pumpWidget(buildAppProviders(
      prefs: prefs,
      database: db,
      child: MaterialApp.router(routerConfig: AppRouter.router),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    AppRouter.router.go('/profile');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 点击金刚区中的「虚拟币」
    final coinNavFinder = find.widgetWithText(InkWell, '虚拟币');
    expect(coinNavFinder, findsOneWidget);

    await tester.tap(coinNavFinder);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    // 验证当前已在 /wallet 路由，并且渲染了 WalletPage
    expect(AppRouter.router.state.uri.path, '/wallet');
    expect(find.byType(WalletPage), findsOneWidget);
    expect(find.text('我的钱包 · 虚拟币'), findsOneWidget);
  });

  testWidgets('WalletPage：展示总资产卡片、可用余额、委托托管冻结及安全保障机制', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final prefs = await SharedPreferences.getInstance();
    final db = await AppDatabase.init();

    await tester.pumpWidget(buildAppProviders(
      prefs: prefs,
      database: db,
      child: const MaterialApp(home: WalletPage()),
    ));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(WalletPage), findsOneWidget);
    expect(find.text('虚拟币总资产'), findsOneWidget);
    expect(find.text('平台资金托管保障'), findsOneWidget);
    expect(find.text('可用余额'), findsOneWidget);
    expect(find.text('委托托管中'), findsOneWidget);
    expect(find.text('充值虚拟币'), findsOneWidget);
    expect(find.text('发布委托'), findsOneWidget);
    expect(find.text('虚拟币与资金托管机制'), findsOneWidget);
    expect(find.text('我的委托与资金明细'), findsOneWidget);
  });
}
