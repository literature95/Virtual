import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:virtual/views/desktop/desktop_theme.dart';
import 'package:virtual/views/desktop/components/desktop_context_menu.dart';

void main() {
  test('DesktopTokens provides unified spacing, radius, and duration constants', () {
    expect(DesktopTokens.space4, 4.0);
    expect(DesktopTokens.space8, 8.0);
    expect(DesktopTokens.space12, 12.0);
    expect(DesktopTokens.space16, 16.0);
    expect(DesktopTokens.space20, 20.0);
    expect(DesktopTokens.space24, 24.0);
    expect(DesktopTokens.space32, 32.0);
    expect(DesktopTokens.radiusS, 6.0);
    expect(DesktopTokens.radiusM, 10.0);
    expect(DesktopTokens.radiusL, 14.0);
    expect(DesktopTokens.durationNormal, const Duration(milliseconds: 200));
  });

  testWidgets('DesktopContextMenu renders action items on trigger', (tester) async {
    bool clicked = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => ElevatedButton(
              onPressed: () {
                showDesktopContextMenu(
                  context: context,
                  position: const Offset(100, 100),
                  items: [
                    DesktopContextMenuItem(
                      title: '测试操作',
                      icon: Icons.check,
                      onTap: () => clicked = true,
                    ),
                  ],
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('测试操作'), findsOneWidget);
    await tester.tap(find.text('测试操作'));
    await tester.pumpAndSettle();
    expect(clicked, isTrue);
  });
}
