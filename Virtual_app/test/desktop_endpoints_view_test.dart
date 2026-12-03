import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/models/endpoint.dart';
import 'package:virtual/providers/endpoint_provider.dart';
import 'package:virtual/views/desktop/desktop_endpoints_view.dart';

void main() {
  Provider.debugCheckInvalidValueType = null;

  testWidgets('DesktopEndpointsView renders benchmark hub and provider list', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    SharedPreferences.setMockInitialValues({});
    final db = await AppDatabase.init();
    final endpointProv = EndpointProvider(db);

    // Save a sample endpoint
    final sample = LlmEndpoint(
      id: 'ep-test-1',
      name: 'DeepSeek Official',
      platform: 'deepseek',
      baseUrl: 'https://api.deepseek.com',
      apiKey: 'sk-test12345678',
      models: [
        LlmModelDescriptor(
          id: 'deepseek-chat',
          name: 'DeepSeek-V3',
          contextLength: 65536,
          reasoningSupported: false,
        ),
        LlmModelDescriptor(
          id: 'deepseek-reasoner',
          name: 'DeepSeek-R1',
          contextLength: 65536,
          reasoningSupported: true,
        ),
      ],
      defaultModelId: 'deepseek-chat',
      isDefault: true,
      enabled: true,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );
    await endpointProv.saveLlmEndpoint(sample);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<AppDatabase>.value(value: db),
          ChangeNotifierProvider<EndpointProvider>.value(value: endpointProv),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopEndpointsView(),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopEndpointsView), findsOneWidget);
    expect(find.text('端点与基准工坊'), findsOneWidget);
    expect(find.text('DeepSeek Official'), findsOneWidget);
    expect(find.text('一键测速'), findsOneWidget);
  });
}
