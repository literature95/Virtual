import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:virtual/views/chat/roleplay_message_view.dart';

void main() {
  testWidgets('RoleplayMessageView parses speaker badge, dialogue, action, and thought',
      (tester) async {
    const rawSample = '''
［情境背景 / 故事开场］
晚上九点，写字楼的绝大部分办公室都已经熄灯。

［小叶］
“ 表……表哥…… ”
{ 眼眶泛红、泪光盈盈地怯怯仰头望着你 }
（ 太好了……表哥真的来了……只要在表哥身边，就什么都不用怕了…… ）

［张强］
{ 听到身后传来冰冷低沉的声音，原本洋洋得意的张强浑身猛地一哆嗦 }
“ 董……董事长！您、您怎么突然回公司了？！ ”
''';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: RoleplayMessageView(
            content: rawSample,
            characterName: '小叶',
          ),
        ),
      ),
    );

    // Verify badges are rendered
    expect(find.text('情境背景 / 故事开场'), findsOneWidget);
    expect(find.text('小叶'), findsOneWidget);
    expect(find.text('张强'), findsOneWidget);

    // Verify SelectableText widgets exist
    expect(find.byType(SelectableText), findsWidgets);
  });
}
