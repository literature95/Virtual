import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/models/order_item.dart';
import 'package:virtual/providers/auth_provider.dart';
import 'package:virtual/providers/character_provider.dart';
import 'package:virtual/providers/chat_provider.dart';
import 'package:virtual/providers/endpoint_provider.dart';
import 'package:virtual/providers/settings_provider.dart';
import 'package:virtual/views/desktop/desktop_profile_view.dart';

void main() {
  Provider.debugCheckInvalidValueType = null;

  testWidgets('DesktopProfileView renders user hero banner, wallet card, and order table',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final authProv = AuthProvider(prefs);
    final settingsProv = SettingsProvider(prefs);
    final db = await AppDatabase.init();
    final charProv = CharacterProvider(db);
    final endpointProv = EndpointProvider(db);
    final chatProv = ChatProvider(db);

    final mockOrders = [
      OrderItem(
        id: 'ord-test-101',
        status: 'pending',
        title: '定制赛博朋克黑客少女角色卡',
        description: '要求完整设定和破冰开场白',
        budget: 50,
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
        buyer: const OrderParty(id: 'user-1', name: '测试买家'),
      ),
    ];

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: authProv),
          ChangeNotifierProvider<SettingsProvider>.value(value: settingsProv),
          ChangeNotifierProvider<CharacterProvider>.value(value: charProv),
          ChangeNotifierProvider<EndpointProvider>.value(value: endpointProv),
          ChangeNotifierProvider<ChatProvider>.value(value: chatProv),
          ChangeNotifierProvider<AppDatabase>.value(value: db),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: DesktopProfileView(initialOrders: mockOrders),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopProfileView), findsOneWidget);
    expect(find.text('资产与个人中心'), findsOneWidget);
    expect(find.text('虚拟币资产'), findsOneWidget);
    expect(find.text('定制赛博朋克黑客少女角色卡'), findsOneWidget);
  });
}
