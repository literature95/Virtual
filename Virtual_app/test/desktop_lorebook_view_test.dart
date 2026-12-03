import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/views/desktop/desktop_lorebook_view.dart';

void main() {
  Provider.debugCheckInvalidValueType = null;

  testWidgets('DesktopLorebookView renders dual-pane IDE layout', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = await AppDatabase.init();

    await tester.pumpWidget(
      ChangeNotifierProvider<AppDatabase>.value(
        value: db,
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopLorebookView(),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopLorebookView), findsOneWidget);
    expect(find.text('世界书工坊'), findsOneWidget);
    expect(find.text('新建世界书'), findsOneWidget);
  });
}
