import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/models/endpoint.dart';
import 'package:virtual/providers/endpoint_provider.dart';
import 'package:virtual/views/desktop/desktop_arena_view.dart';

void main() {
  Provider.debugCheckInvalidValueType = null;

  testWidgets('DesktopArenaView renders dual-model split arena and broadcast bar',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final db = await AppDatabase.init();
    final endpointProv = EndpointProvider(db);

    final ep1 = LlmEndpoint(
      id: 'ep-deepseek',
      name: 'DeepSeek Official',
      platform: 'deepseek',
      baseUrl: 'https://api.deepseek.com',
      apiKey: 'sk-111',
      models: [
        LlmModelDescriptor(id: 'deepseek-chat', name: 'DeepSeek-V3', contextLength: 64000),
      ],
      defaultModelId: 'deepseek-chat',
      isDefault: true,
      enabled: true,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    final ep2 = LlmEndpoint(
      id: 'ep-openai',
      name: 'OpenAI Cloud',
      platform: 'openai',
      baseUrl: 'https://api.openai.com/v1',
      apiKey: 'sk-222',
      models: [
        LlmModelDescriptor(id: 'gpt-4o', name: 'GPT-4o', contextLength: 128000),
      ],
      defaultModelId: 'gpt-4o',
      isDefault: false,
      enabled: true,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    await endpointProv.saveLlmEndpoint(ep1);
    await endpointProv.saveLlmEndpoint(ep2);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<EndpointProvider>.value(value: endpointProv),
          ChangeNotifierProvider<AppDatabase>.value(value: db),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopArenaView(),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopArenaView), findsOneWidget);
    expect(find.text('双模型对比竞技场'), findsOneWidget);
    expect(find.text('模型 A'), findsOneWidget);
    expect(find.text('模型 B'), findsOneWidget);
    expect(find.text('并发广播'), findsOneWidget);
  });
}
