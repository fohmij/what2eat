import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:what2eat/dish_backup.dart';
import 'package:what2eat/models/dish.dart';
import 'package:what2eat/pages/dish_detail_page.dart';
import 'package:what2eat/pages/dishes_page.dart';
import 'package:what2eat/pages/settings_page.dart';
import 'package:what2eat/widgets/dish_description.dart';
import 'package:what2eat/widgets/hyphenated_text.dart';

void main() {
  test('Dish JSON and backup preserve isSaved and stay backward compatible', () async {
    final legacyDish = Dish.fromJson({
      'id': 'legacy-1',
      'title': 'Altes Gericht',
      'description': 'Ohne isSaved Feld',
      'imageUrl': '',
      'tags': ['Schnell'],
    });
    expect(legacyDish.isSaved, isFalse);

    final savedDish = legacyDish.copyWith(id: 'saved-1', isSaved: true);
    final backup = await DishBackup.collect([legacyDish, savedDish], (_) async => null);
    final decoded = DishBackup.decode(backup.encode());

    expect(decoded.dishes.length, 2);
    expect(decoded.dishes[0].isSaved, isFalse);
    expect(decoded.dishes[1].isSaved, isTrue);
  });

  testWidgets('DishesPage shows disabled saved chip when empty, info hint on tap, and clear button', (
    WidgetTester tester,
  ) async {
    final unsaved = Dish(
      id: '1',
      title: 'Pasta',
      description: 'Lecker',
      imageUrl: '',
      tags: const ['Italienisch'],
    );
    final saved = Dish(
      id: '2',
      title: 'Salat',
      description: 'Frisch',
      imageUrl: '',
      tags: const ['Gesund'],
      isSaved: true,
    );

    // 1. Empty saved state -> chip disabled
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DishesPage(
            dishes: [unsaved],
            onTap: (_) {},
            onDelete: (_) {},
            onEdit: (_) {},
            onConfirmDelete: (_) async => false,
            onAdd: () {},
            allTags: const ['Italienisch'],
            activeTags: const {},
            onTagToggled: (_) {},
            isSavedFilterActive: false,
            onSavedFilterToggled: () {},
            onClearSavedDishes: () {},
            isSearchVisible: false,
            searchQuery: '',
            onSearchChanged: (_) {},
            onSearchCleared: () {},
          ),
        ),
      ),
    );

    final disabledChip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, '🔖 Gespeichert (0)'),
    );
    expect(disabledChip.onSelected, isNull);
    expect(find.text('Info'), findsNothing);

    // 2. Active saved filter -> info button visible, hint only after tap, clear button present
    var clearCalled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DishesPage(
            dishes: [unsaved, saved],
            onTap: (_) {},
            onDelete: (_) {},
            onEdit: (_) {},
            onConfirmDelete: (_) async => false,
            onAdd: () {},
            allTags: const ['Gesund', 'Italienisch'],
            activeTags: const {},
            onTagToggled: (_) {},
            isSavedFilterActive: true,
            onSavedFilterToggled: () {},
            onClearSavedDishes: () => clearCalled = true,
            isSearchVisible: false,
            searchQuery: '',
            onSearchChanged: (_) {},
            onSearchCleared: () {},
          ),
        ),
      ),
    );

    expect(find.text('🔖 Gespeichert (1)'), findsOneWidget);
    expect(find.text('Salat'), findsOneWidget);
    expect(find.text('Pasta'), findsNothing);

    const hintText =
        'Einzelne Gerichte kannst du durch Antippen des Tags ‚Gespeichert‘ in den Gerichtsdetails entfernen. Über den Button am Listenende kannst du alle gespeicherten Gerichte gleichzeitig entfernen.';
    expect(find.text(hintText), findsNothing);

    await tester.tap(find.text('Info'));
    await tester.pumpAndSettle();
    expect(find.text(hintText), findsOneWidget);

    await tester.scrollUntilVisible(
      find.text('Gespeicherte Liste leeren'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Gespeicherte Liste leeren'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gespeicherte Liste leeren'));
    await tester.pump();
    expect(clearCalled, isTrue);
  });

  testWidgets('DishDetailSheet toggles saved via Speichern/Entspeichern button and tag', (
    WidgetTester tester,
  ) async {
    bool savedState = false;
    var deletedDish = false;
    final dish = Dish(
      id: '2',
      title: 'Salat',
      description: 'Frisch',
      imageUrl: '',
      tags: const ['Gesund'],
      isSaved: false,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DishDetailSheet(
            dish: dish,
            onConfirmDelete: (_) async => false,
            onDelete: (_) async => deletedDish = true,
            onToggleSaved: (_, saved) async => savedState = saved,
          ),
        ),
      ),
    );

    expect(find.text('🔖 Gespeichert'), findsNothing);
    await tester.scrollUntilVisible(
      find.text('Speichern'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Speichern'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Speichern'));
    await tester.pumpAndSettle();

    expect(savedState, isTrue);
    expect(find.text('Entspeichern'), findsOneWidget);

    await tester.tap(find.text('Entspeichern'));
    await tester.pumpAndSettle();

    expect(savedState, isFalse);
    expect(deletedDish, isFalse);
    expect(find.text('Speichern'), findsOneWidget);
  });

  testWidgets('SettingsPage renders swipe-left-to-skip toggle', (
    WidgetTester tester,
  ) async {
    var toggledValue = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            onBackup: () {},
            themeMode: ThemeMode.system,
            onThemeModeChanged: (_) {},
            swipeLeftToSkip: false,
            onSwipeLeftToSkipChanged: (v) => toggledValue = v,
            dishCount: 3,
            swipeIndex: 0,
            hasMoreCards: true,
          ),
        ),
      ),
    );

    expect(find.text('Nach links wischen zum Überspringen'), findsOneWidget);
    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(toggledValue, isTrue);
  });

  test('HyphenatedText inserts hyphen for long words on narrow card width', () {
    final formatted = HyphenatedText.formatWithHyphens(
      text: 'Kartoffelauflauf',
      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
      maxWidth: 110,
      maxLines: 2,
    );
    expect(formatted, contains('-\n'));
  });

  testWidgets('DishDescription with truncateToFit uses TextOverflow.ellipsis', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 220,
            height: 60,
            child: DishDescription(
              description:
                  'Sehr lange Beschreibung mit vielen Zutaten und Schritten, die definitiv nicht komplett auf die kleine Kartenrückseite passen wird.',
              truncateToFit: true,
              style: TextStyle(fontSize: 16),
            ),
          ),
        ),
      ),
    );

    final richText = tester.widget<Text>(find.byType(Text));
    expect(richText.overflow, TextOverflow.ellipsis);
    expect(richText.maxLines, isNotNull);
  });
}
