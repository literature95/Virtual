import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:virtual/views/desktop/desktop_secondary_page_host.dart';

void main() {
  testWidgets('DesktopSecondaryPageHost displays title, breadcrumb, and content', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DesktopSecondaryPageHost(
            title: '正则表达式',
            breadcrumb: '工具 / 正则规则',
            child: Text('Regex Body Content'),
          ),
        ),
      ),
    );

    expect(find.text('正则表达式'), findsOneWidget);
    expect(find.text('工具 / 正则规则'), findsOneWidget);
    expect(find.text('Regex Body Content'), findsOneWidget);
  });
}
