# Desktop Native Workbench Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build a cohesive, high-density, desktop-native multi-pane workbench for `Virtual_app` covering all core features (Square, Character Studio, Discover, Lorebook Studio, Endpoints Benchmark Hub, Settings Console, Profile Center, and Dual Arena) with zero mobile-wrapping anti-patterns, desktop keyboard/mouse interactions, and 100% test pass rate.

**Architecture:** Extend `DesktopTheme` into a comprehensive `DesktopTokens` design system. Replace `_buildGenericDesktopCanvas` in `DesktopWorkbenchShell` with route-aware native desktop builders (`DesktopHomeView`, `DesktopCharactersView`, `DesktopDiscoverView`, `DesktopLorebookView`, `DesktopEndpointsView`, `DesktopSettingsView`, `DesktopProfileView`, `DesktopArenaView`) and host secondary standalone pages with `DesktopSecondaryPageHost`.

**Tech Stack:** Flutter 3.x, Dart 3.13.1, Provider, GoRouter, SQLite (`AppDatabase`), `DesktopTheme` / `DesktopTokens`.

**Spec:** `docs/superpowers/specs/2026-12-04-desktop-native-workbench-design.md`

## Global Constraints

- Platform threshold: `screenWidth >= 900` activates `DesktopWorkbenchShell`.
- Narrow screens (<900px): must remain 100% unaffected with existing mobile navigation and views.
- No heavy external UI framework dependencies (pure Dart/Flutter zero-dependency desktop widgets).
- 0 issues on `flutter analyze` / `dart analyze`.
- Zero test regressions across existing 445 unit and widget tests.

## Review Focus

1. **Unsaved Draft Loss on Navigation**: Switching characters/lorebooks via mouse click or arrow keys while dirty must prompt a save confirmation dialog.
2. **Keyboard Traversal & Focus**: Arrow navigation in lists, `Ctrl+S` to save, `Ctrl+K` for command palette, `Escape` to close drawers/drawers.
3. **Empty & Error States**: Cyber dark styled empty states when database or network returns no items, preventing null-pointer crashes.
4. **Large Text Field Scroll Insets**: Prompt and Markdown editors must not cause RenderFlex overflow when resizing window.
5. **Window Resize Boundary**: Grid columns must smoothly transition (3 to 5 columns in Square/Discover) between 900px and 4K resolutions without overflowing.

---

### Task 1: Desktop Design Tokens & Shared Primitives

**Files:**
- Modify: `Virtual_app/lib/views/desktop/desktop_theme.dart`
- Create: `Virtual_app/lib/views/desktop/components/desktop_context_menu.dart`
- Test: `Virtual_app/test/desktop_theme_test.dart`

**Interfaces:**
- Consumes: Flutter `ThemeData`, `TavoColors`
- Produces: `DesktopTokens` (spacing, radius, typography, durations, surface gradients), `showDesktopContextMenu(context, position, items)`

- [ ] **Step 1: Write the failing test for DesktopTokens and DesktopContextMenu**

```dart
// Virtual_app/test/desktop_theme_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:virtual/views/desktop/desktop_theme.dart';
import 'package:virtual/views/desktop/components/desktop_context_menu.dart';

void main() {
  test('DesktopTokens provides unified spacing and radius constants', () {
    expect(DesktopTokens.space4, 4.0);
    expect(DesktopTokens.space8, 8.0);
    expect(DesktopTokens.space12, 12.0);
    expect(DesktopTokens.space16, 16.0);
    expect(DesktopTokens.space24, 24.0);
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_theme_test.dart`
Expected: FAIL (missing `DesktopTokens` and `DesktopContextMenu`)

- [ ] **Step 3: Implement `DesktopTokens` and `DesktopContextMenu`**

Add `DesktopTokens` definition inside `desktop_theme.dart` with standard spacing (4, 8, 12, 16, 20, 24, 32), radii (6, 10, 14, 999), colors, and animations. Implement `DesktopContextMenu` in `lib/views/desktop/components/desktop_context_menu.dart` using `showGeneralDialog` with frosted glass styling and keyboard support.

- [ ] **Step 4: Run test to verify it passes**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_theme_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Virtual_app/lib/views/desktop/desktop_theme.dart Virtual_app/lib/views/desktop/components/desktop_context_menu.dart Virtual_app/test/desktop_theme_test.dart
git commit -m "feat(desktop): add DesktopTokens design system and DesktopContextMenu component"
```

---

### Task 2: Secondary Tool Host & Desktop Shell Route Dispatcher

**Files:**
- Create: `Virtual_app/lib/views/desktop/desktop_secondary_page_host.dart`
- Modify: `Virtual_app/lib/views/desktop/desktop_workbench_shell.dart`
- Test: `Virtual_app/test/desktop_secondary_page_host_test.dart`

**Interfaces:**
- Consumes: `DesktopTokens`, `DesktopTheme`, `GoRouter`
- Produces: `DesktopSecondaryPageHost(title, breadcrumb, child)`, updated `DesktopWorkbenchShell` body dispatcher

- [ ] **Step 1: Write the failing test for DesktopSecondaryPageHost**

```dart
// Virtual_app/test/desktop_secondary_page_host_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:virtual/views/desktop/desktop_secondary_page_host.dart';

void main() {
  testWidgets('DesktopSecondaryPageHost displays title, breadcrumb and content', (tester) async {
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_secondary_page_host_test.dart`
Expected: FAIL (`DesktopSecondaryPageHost` does not exist)

- [ ] **Step 3: Implement `DesktopSecondaryPageHost` and update `DesktopWorkbenchShell`**

In `desktop_secondary_page_host.dart`, build a clean desktop header with back button, breadcrumb, page title, and a wide content stage with max width constraint. In `desktop_workbench_shell.dart`, replace `_buildGenericDesktopCanvas` with a switch/routing structure:
- `/home` -> `DesktopHomeView`
- `/characters` -> `DesktopCharactersView`
- `/discover` -> `DesktopDiscoverView`
- `/lorebook` -> `DesktopLorebookView`
- `/endpoints` -> `DesktopEndpointsView`
- `/settings` -> `DesktopSettingsView`
- `/profile` -> `DesktopProfileView`
- `/arena` -> `DesktopArenaView`
- Other secondary routes -> wrapped in `DesktopSecondaryPageHost`.

- [ ] **Step 4: Run test to verify it passes**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_secondary_page_host_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Virtual_app/lib/views/desktop/desktop_secondary_page_host.dart Virtual_app/lib/views/desktop/desktop_workbench_shell.dart Virtual_app/test/desktop_secondary_page_host_test.dart
git commit -m "feat(desktop): add DesktopSecondaryPageHost and wire route dispatcher in workbench shell"
```

---

### Task 3: Desktop Square & Marketplace (`DesktopHomeView`)

**Files:**
- Create: `Virtual_app/lib/views/desktop/desktop_home_view.dart`
- Create: `Virtual_app/lib/views/desktop/components/desktop_character_preview_drawer.dart`
- Test: `Virtual_app/test/desktop_home_view_test.dart`

**Interfaces:**
- Consumes: `OnlineCharacterService`, `BannerService`, `CharacterProvider`, `DesktopTokens`
- Produces: `DesktopHomeView()`, `DesktopCharacterPreviewDrawer()`

- [ ] **Step 1: Write the failing test for DesktopHomeView**

```dart
// Virtual_app/test/desktop_home_view_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/providers/settings_provider.dart';
import 'package:virtual/providers/character_provider.dart';
import 'package:virtual/views/desktop/desktop_home_view.dart';

void main() {
  testWidgets('DesktopHomeView renders filter bar and search input', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = await AppDatabase.init();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsProvider(prefs)),
          ChangeNotifierProvider(create: (_) => CharacterProvider(db)),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopHomeView(),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopHomeView), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_home_view_test.dart`
Expected: FAIL (`DesktopHomeView` does not exist)

- [ ] **Step 3: Implement `DesktopHomeView` and `DesktopCharacterPreviewDrawer`**

Implement high-density 3-5 column responsive card grid in `desktop_home_view.dart`, with hover elevation, live search filtering, tag category chips, and a right slide-over `DesktopCharacterPreviewDrawer` displaying avatar, introduction, greeting, and "Start Chat" / "Add to Library" buttons.

- [ ] **Step 4: Run test to verify it passes**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_home_view_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Virtual_app/lib/views/desktop/desktop_home_view.dart Virtual_app/lib/views/desktop/components/desktop_character_preview_drawer.dart Virtual_app/test/desktop_home_view_test.dart
git commit -m "feat(desktop): implement DesktopHomeView with responsive card grid and preview drawer"
```

---

### Task 4: Desktop Character Studio (`DesktopCharactersView`)

**Files:**
- Create: `Virtual_app/lib/views/desktop/desktop_characters_view.dart`
- Test: `Virtual_app/test/desktop_characters_view_test.dart`

**Interfaces:**
- Consumes: `CharacterProvider`, `ChatProvider`, `AppDatabase`, `DesktopTokens`
- Produces: `DesktopCharactersView()` with Master-Detail Studio layout, Prompt editor, greetings, lorebook bindings, voice preview, Ctrl+S save

- [ ] **Step 1: Write the failing test for DesktopCharactersView**

```dart
// Virtual_app/test/desktop_characters_view_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/providers/character_provider.dart';
import 'package:virtual/providers/chat_provider.dart';
import 'package:virtual/views/desktop/desktop_characters_view.dart';

void main() {
  testWidgets('DesktopCharactersView renders master list and studio inspector', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final db = await AppDatabase.init();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => CharacterProvider(db)),
          ChangeNotifierProvider(create: (_) => ChatProvider(db)),
          Provider<AppDatabase>.value(value: db),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopCharactersView(),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopCharactersView), findsOneWidget);
    expect(find.text('角色工坊'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_characters_view_test.dart`
Expected: FAIL (`DesktopCharactersView` does not exist)

- [ ] **Step 3: Implement `DesktopCharactersView`**

Build the Master-Detail Character Studio:
- Left pane (340px): Search bar, character list items with avatar, tags, quick actions, batch selection, "New Character" button.
- Right pane (Flex): Character Studio Inspector with tabs for:
  - Persona & System Prompt with token count;
  - Greetings & Example dialogues;
  - Lorebook bindings;
  - TTS voice synthesis preview;
  - Action bar with `Ctrl+S` save and "Start Chat" button.
- Add Dirty Guard popup when navigating away with unsaved edits.

- [ ] **Step 4: Run test to verify it passes**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_characters_view_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Virtual_app/lib/views/desktop/desktop_characters_view.dart Virtual_app/test/desktop_characters_view_test.dart
git commit -m "feat(desktop): implement DesktopCharactersView master-detail character studio"
```

---

### Task 5: Desktop Discover Community (`DesktopDiscoverView`)

**Files:**
- Create: `Virtual_app/lib/views/desktop/desktop_discover_view.dart`
- Test: `Virtual_app/test/desktop_discover_view_test.dart`

**Interfaces:**
- Consumes: `SettingsProvider`, `AuthProvider`, `DesktopTokens`
- Produces: `DesktopDiscoverView()` with multi-column masonry feed and slide-over comment drawer

- [ ] **Step 1: Write the failing test for DesktopDiscoverView**

```dart
// Virtual_app/test/desktop_discover_view_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/providers/settings_provider.dart';
import 'package:virtual/providers/auth_provider.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/views/desktop/desktop_discover_view.dart';

void main() {
  testWidgets('DesktopDiscoverView renders category tabs and post feed container', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = await AppDatabase.init();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsProvider(prefs)),
          ChangeNotifierProvider(create: (_) => AuthProvider(db, prefs)),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopDiscoverView(),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopDiscoverView), findsOneWidget);
    expect(find.text('社区发现'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_discover_view_test.dart`
Expected: FAIL (`DesktopDiscoverView` does not exist)

- [ ] **Step 3: Implement `DesktopDiscoverView`**

Implement wide multi-column post feed in `desktop_discover_view.dart` with category tabs (Recommend, Hot, Prompts, Roleplay), interactive post cards (like, comment, character badge), and side-drawer post reader/comment panel.

- [ ] **Step 4: Run test to verify it passes**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_discover_view_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Virtual_app/lib/views/desktop/desktop_discover_view.dart Virtual_app/test/desktop_discover_view_test.dart
git commit -m "feat(desktop): implement DesktopDiscoverView with wide-screen feed and comment reader"
```

---

### Task 6: Desktop Lorebook Studio (`DesktopLorebookView`)

**Files:**
- Create: `Virtual_app/lib/views/desktop/desktop_lorebook_view.dart`
- Test: `Virtual_app/test/desktop_lorebook_view_test.dart`

**Interfaces:**
- Consumes: `AppDatabase`, `DesktopTokens`
- Produces: `DesktopLorebookView()` with dual-pane outline tree, regex tester, token budget, and markdown editor

- [ ] **Step 1: Write the failing test for DesktopLorebookView**

```dart
// Virtual_app/test/desktop_lorebook_view_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/views/desktop/desktop_lorebook_view.dart';

void main() {
  testWidgets('DesktopLorebookView renders dual-pane IDE layout', (tester) async {
    final db = await AppDatabase.init();

    await tester.pumpWidget(
      Provider<AppDatabase>.value(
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
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_lorebook_view_test.dart`
Expected: FAIL (`DesktopLorebookView` does not exist)

- [ ] **Step 3: Implement `DesktopLorebookView`**

Build the IDE-style dual-pane Lorebook Studio:
- Left pane (320px): Worldbook selector, entry outline tree with active toggles, token count badges, search filter, and "Add Entry" button.
- Right pane: Full entry editor with keys/secondary keys chips, insertion order slider, regex trigger playground with live matching highlights, and full-screen markdown text editor with `Ctrl+S` save support.

- [ ] **Step 4: Run test to verify it passes**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_lorebook_view_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Virtual_app/lib/views/desktop/desktop_lorebook_view.dart Virtual_app/test/desktop_lorebook_view_test.dart
git commit -m "feat(desktop): implement DesktopLorebookView dual-pane IDE editor"
```

---

### Task 7: Desktop Endpoint Benchmark Hub (`DesktopEndpointsView`)

**Files:**
- Create: `Virtual_app/lib/views/desktop/desktop_endpoints_view.dart`
- Test: `Virtual_app/test/desktop_endpoints_view_test.dart`

**Interfaces:**
- Consumes: `EndpointProvider`, `DesktopTokens`
- Produces: `DesktopEndpointsView()` with provider card grid, live ping latency badges, and connectivity test bench

- [ ] **Step 1: Write the failing test for DesktopEndpointsView**

```dart
// Virtual_app/test/desktop_endpoints_view_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/providers/endpoint_provider.dart';
import 'package:virtual/views/desktop/desktop_endpoints_view.dart';

void main() {
  testWidgets('DesktopEndpointsView renders provider grid and test button', (tester) async {
    final db = await AppDatabase.init();

    await tester.pumpWidget(
      ChangeNotifierProvider(
        create: (_) => EndpointProvider(db),
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopEndpointsView(),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopEndpointsView), findsOneWidget);
    expect(find.text('模型接口与测速中心'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_endpoints_view_test.dart`
Expected: FAIL (`DesktopEndpointsView` does not exist)

- [ ] **Step 3: Implement `DesktopEndpointsView`**

Build the desktop AI model endpoint hub:
- Card grid of endpoints with provider badges (OpenAI, DeepSeek, Ollama, Anthropic);
- One-click "Ping All" latency test with color-coded latency tags (`85ms 🟢`, `210ms 🟡`, `Timeout 🔴`);
- Quick add/edit slide-over drawer with Base URL, API Key, Model selector, and real-time connectivity validation.

- [ ] **Step 4: Run test to verify it passes**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_endpoints_view_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Virtual_app/lib/views/desktop/desktop_endpoints_view.dart Virtual_app/test/desktop_endpoints_view_test.dart
git commit -m "feat(desktop): implement DesktopEndpointsView provider hub and latency benchmark"
```

---

### Task 8: Desktop System Settings Console (`DesktopSettingsView`)

**Files:**
- Create: `Virtual_app/lib/views/desktop/desktop_settings_view.dart`
- Test: `Virtual_app/test/desktop_settings_view_test.dart`

**Interfaces:**
- Consumes: `SettingsProvider`, `MetadataProvider`, `DesktopTokens`
- Produces: `DesktopSettingsView()` with two-column categorized preferences console

- [ ] **Step 1: Write the failing test for DesktopSettingsView**

```dart
// Virtual_app/test/desktop_settings_view_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/providers/settings_provider.dart';
import 'package:virtual/providers/metadata_provider.dart';
import 'package:virtual/views/desktop/desktop_settings_view.dart';

void main() {
  testWidgets('DesktopSettingsView renders categories and setting sections', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsProvider(prefs)),
          ChangeNotifierProvider(create: (_) => MetadataProvider()),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopSettingsView(),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopSettingsView), findsOneWidget);
    expect(find.text('系统偏好设置'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_settings_view_test.dart`
Expected: FAIL (`DesktopSettingsView` does not exist)

- [ ] **Step 3: Implement `DesktopSettingsView`**

Build the macOS / VS Code style two-column settings console:
- Left pane (220px): Category navigation: General, Appearance & Themes, Model & LLM Defaults, Audio & TTS, Speech & ASR, Storage & Backup, Network & Server, About & Updates.
- Right pane: Structured settings cards with inline switches, dropdowns, sliders, and backup import/export actions.

- [ ] **Step 4: Run test to verify it passes**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_settings_view_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Virtual_app/lib/views/desktop/desktop_settings_view.dart Virtual_app/test/desktop_settings_view_test.dart
git commit -m "feat(desktop): implement DesktopSettingsView categorized two-column preferences"
```

---

### Task 9: Desktop Profile & Asset Center (`DesktopProfileView`)

**Files:**
- Create: `Virtual_app/lib/views/desktop/desktop_profile_view.dart`
- Test: `Virtual_app/test/desktop_profile_view_test.dart`

**Interfaces:**
- Consumes: `AuthProvider`, `SettingsProvider`, `AppDatabase`, `DesktopTokens`
- Produces: `DesktopProfileView()` with user info banner, wallet balance, orders table, and security tabs

- [ ] **Step 1: Write the failing test for DesktopProfileView**

```dart
// Virtual_app/test/desktop_profile_view_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/providers/auth_provider.dart';
import 'package:virtual/providers/settings_provider.dart';
import 'package:virtual/views/desktop/desktop_profile_view.dart';

void main() {
  testWidgets('DesktopProfileView renders user profile hero card and tabs', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = await AppDatabase.init();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsProvider(prefs)),
          ChangeNotifierProvider(create: (_) => AuthProvider(db, prefs)),
          Provider<AppDatabase>.value(value: db),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopProfileView(),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopProfileView), findsOneWidget);
    expect(find.text('个人工作台'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_profile_view_test.dart`
Expected: FAIL (`DesktopProfileView` does not exist)

- [ ] **Step 3: Implement `DesktopProfileView`**

Implement wide desktop user profile workbench:
- Top hero card with avatar, nickname, email/UID, edit profile modal, and logout button.
- Three multi-tab panels:
  1. *Wallet & Tokens*: balance, transaction list;
  2. *My Commissions & Orders*: desktop table with status chips, detail slide-over, and "Create Order" button;
  3. *Account Security*: password change form and session info.

- [ ] **Step 4: Run test to verify it passes**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_profile_view_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Virtual_app/lib/views/desktop/desktop_profile_view.dart Virtual_app/test/desktop_profile_view_test.dart
git commit -m "feat(desktop): implement DesktopProfileView user assets and commissions console"
```

---

### Task 10: Desktop Dual-Model Arena (`DesktopArenaView`)

**Files:**
- Create: `Virtual_app/lib/views/desktop/desktop_arena_view.dart`
- Modify: `Virtual_app/lib/views/desktop/desktop_workbench_shell.dart` (add Arena item to ActivityBar and route `/arena`)
- Test: `Virtual_app/test/desktop_arena_view_test.dart`

**Interfaces:**
- Consumes: `EndpointProvider`, `SettingsProvider`, `DesktopTokens`
- Produces: `DesktopArenaView()` with split-canvas, latency TTFT, tokens/s gauges, prompt broadcast, and winner rating

- [ ] **Step 1: Write the failing test for DesktopArenaView**

```dart
// Virtual_app/test/desktop_arena_view_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:virtual/data/app_database.dart';
import 'package:virtual/providers/endpoint_provider.dart';
import 'package:virtual/providers/settings_provider.dart';
import 'package:virtual/views/desktop/desktop_arena_view.dart';

void main() {
  testWidgets('DesktopArenaView renders dual split canvas and prompt bar', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final db = await AppDatabase.init();

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsProvider(prefs)),
          ChangeNotifierProvider(create: (_) => EndpointProvider(db)),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: DesktopArenaView(),
          ),
        ),
      ),
    );

    expect(find.byType(DesktopArenaView), findsOneWidget);
    expect(find.text('双模型竞技场'), findsOneWidget);
    expect(find.text('Model A'), findsOneWidget);
    expect(find.text('Model B'), findsOneWidget);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_arena_view_test.dart`
Expected: FAIL (`DesktopArenaView` does not exist)

- [ ] **Step 3: Implement `DesktopArenaView` and wire into `DesktopWorkbenchShell`**

Build the ephemeral dual-stream comparison workbench:
- Split-screen layout (Left: Model A container, Right: Model B container);
- Independent endpoint and model dropdown selectors;
- Central prompt broadcaster input at bottom;
- Real-time speedometer gauges for Time-To-First-Token (TTFT) and throughput (tokens/s);
- Winner selection buttons ("Model A 胜出", "Model B 胜出", "平局") with celebratory animation;
- Add "竞技场" to ActivityBar navigation items in `desktop_workbench_shell.dart`.

- [ ] **Step 4: Run test to verify it passes**

Run: `D:\flutter_sdk\flutter\bin\dart.bat test Virtual_app/test/desktop_arena_view_test.dart`
Expected: PASS

- [ ] **Step 5: Commit**

```bash
git add Virtual_app/lib/views/desktop/desktop_arena_view.dart Virtual_app/lib/views/desktop/desktop_workbench_shell.dart Virtual_app/test/desktop_arena_view_test.dart
git commit -m "feat(desktop): implement DesktopArenaView dual model stream benchmarking arena"
```

---

### Task 11: End-to-End Regression Verification & Windows Desktop Installer Build

**Files:**
- Test: All test suites in `Virtual_app` and `Virtual_background`

- [ ] **Step 1: Run Dart static analysis across the entire project**

Run:
```powershell
cd Virtual_app; D:\flutter_sdk\flutter\bin\dart.bat analyze; cd ..\Virtual_background; dart analyze; cd ..
```
Expected: `No issues found!` in both packages.

- [ ] **Step 2: Run all unit and widget tests**

Run:
```powershell
cd Virtual_app; D:\flutter_sdk\flutter\bin\flutter.bat test; cd ..\Virtual_background; dart test; cd ..
```
Expected: All 445+ tests pass with 0 failures.

- [ ] **Step 3: Build Windows desktop executable and setup installer**

Run:
```powershell
powershell -ExecutionPolicy Bypass -File Virtual_win\scripts\build.ps1
```
Expected: Clean build of `Virtual_Setup_v1.0.0.exe` in `Virtual_win\release\`.

- [ ] **Step 4: Final commit and synchronization**

```bash
git add .
git commit -m "feat(desktop): complete all-around desktop native workbench overhaul"
```
