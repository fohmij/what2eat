import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:what2eat/dish_backup.dart';
import 'package:what2eat/models/dish.dart';
import 'package:what2eat/models/meal_plan.dart';
import 'package:what2eat/pages/dish_detail_page.dart';
import 'package:what2eat/pages/dishes_page.dart';
import 'package:what2eat/pages/planner_page.dart';
import 'package:what2eat/pages/settings_page.dart';
import 'package:what2eat/services/recipe_ocr.dart';
import 'package:what2eat/services/recipe_url_importer.dart';
import 'package:what2eat/widgets/hyphenated_text.dart';

void main() {
  test('Dish JSON and backup preserve isSaved, mealPlan, and backward compatibility', () async {
    final legacyDish = Dish.fromJson({
      'id': 'legacy-1',
      'title': 'Altes Gericht',
      'description': 'Ohne isSaved Feld',
      'imageUrl': '',
      'tags': ['Schnell'],
    });
    expect(legacyDish.isSaved, isFalse);

    final savedDish = legacyDish.copyWith(id: 'saved-1', isSaved: true);
    final backup = await DishBackup.collect(
      [legacyDish, savedDish],
      (_) async => null,
      mealPlan: const {
        '2026-12-27': ['saved-1', 'legacy-1'],
      },
    );
    final decoded = DishBackup.decode(backup.encode());

    expect(decoded.dishes.length, 2);
    expect(decoded.dishes[0].isSaved, isFalse);
    expect(decoded.dishes[1].isSaved, isTrue);
    expect(decoded.mealPlan['2026-12-27'], ['saved-1', 'legacy-1']);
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

  testWidgets('DishDetailSheet toggles bookmark icon, triggers Einplanen, and opens overflow menu for Bearbeiten/Löschen', (
    WidgetTester tester,
  ) async {
    bool savedState = false;
    var scheduledCalled = false;
    var confirmDeleteCalled = false;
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
            onConfirmDelete: (_) async {
              confirmDeleteCalled = true;
              return false;
            },
            onDelete: (_) async => deletedDish = true,
            onToggleSaved: (_, saved) async => savedState = saved,
            onScheduleDish: (_) async => scheduledCalled = true,
          ),
        ),
      ),
    );

    expect(find.text('🔖 Gespeichert'), findsNothing);
    expect(find.byIcon(Icons.bookmark_border), findsOneWidget);
    expect(find.byIcon(Icons.bookmark), findsNothing);

    final titleCenterY = tester.getCenter(find.text('Salat')).dy;
    final menuIconCenterY = tester.getCenter(find.byIcon(Icons.more_vert)).dy;
    expect(menuIconCenterY, closeTo(titleCenterY, 0.5));

    await tester.tap(find.byIcon(Icons.bookmark_border));
    await tester.pumpAndSettle();

    expect(savedState, isTrue);
    expect(find.byIcon(Icons.bookmark), findsOneWidget);
    expect(find.byIcon(Icons.bookmark_border), findsNothing);

    await tester.scrollUntilVisible(
      find.text('Einplanen'),
      150,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Einplanen'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Einplanen'));
    await tester.pump();
    expect(scheduledCalled, isTrue);

    await tester.tap(find.byIcon(Icons.bookmark));
    await tester.pumpAndSettle();

    expect(savedState, isFalse);
    expect(find.byIcon(Icons.bookmark_border), findsOneWidget);

    await tester.tap(find.byIcon(Icons.more_vert));
    await tester.pumpAndSettle();

    expect(find.text('Bearbeiten'), findsOneWidget);
    expect(find.text('Löschen'), findsOneWidget);

    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();

    expect(confirmDeleteCalled, isTrue);
    expect(deletedDish, isFalse);
  });

  testWidgets('PlannerPage switches between week and month view and shows planned dishes', (
    WidgetTester tester,
  ) async {
    final today = MealPlanUtils.dateOnly(DateTime.now());
    final dish = Dish(
      id: 'd1',
      title: 'Pasta al Pomodoro',
      description: 'Tomaten',
      imageUrl: '',
    );
    String? removedDishId;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlannerPage(
            dishes: [dish],
            mealPlan: {
              MealPlanUtils.dateKey(today): ['d1'],
            },
            onAddDishToDate: (_, __) async {},
            onRemoveDishFromDate: (id, _) async => removedDishId = id,
            onOpenDishDetail: (_) {},
          ),
        ),
      ),
    );

    expect(find.text('Woche'), findsOneWidget);
    expect(find.text('Monat'), findsOneWidget);

    await tester.tap(find.text('Monat'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Pasta al Pomodoro'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Pasta al Pomodoro'));
    await tester.pumpAndSettle();
    expect(find.text('Pasta al Pomodoro'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pump();
    expect(removedDishId, 'd1');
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

  testWidgets('HyphenatedText applies ellipsis when title exceeds maxLines', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 140,
            child: HyphenatedText(
              'Sehr langer Gerichtstitel mit vielen Wörtern für die Kartenrückseite',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
            ),
          ),
        ),
      ),
    );

    final textWidget = tester.widget<Text>(find.byType(Text));
    expect(textWidget.maxLines, 2);
    expect(textWidget.overflow, TextOverflow.ellipsis);
  });

  test('RecipeOcr formats blocks and appends to existing description', () {
    final formatted = RecipeOcr.formatRecognizedBlocks([
      '  200g Nudeln \n  1 Dose Tomaten  ',
      '   ',
      'Alles 15 Minuten kochen.',
    ]);
    expect(formatted, '200g Nudeln\n1 Dose Tomaten\n\nAlles 15 Minuten kochen.');

    expect(RecipeOcr.appendDescription('', formatted), formatted);
    expect(
      RecipeOcr.appendDescription('Zutaten:', formatted),
      'Zutaten:\n\n200g Nudeln\n1 Dose Tomaten\n\nAlles 15 Minuten kochen.',
    );
  });

  test('RecipeUrlImporter parses schema.org JSON-LD and formats description', () {
    const html = '''
      <html>
        <head>
          <script type="application/ld+json">
          {
            "@context": "https://schema.org",
            "@graph": [
              {
                "@type": "Recipe",
                "name": "K&uuml;rbis-Suppe",
                "image": ["https://example.com/suppe.jpg"],
                "recipeIngredient": ["1 Hokkaido K&uuml;rbis", "500 ml Br&uuml;he"],
                "recipeInstructions": [
                  {"@type": "HowToStep", "text": "K&uuml;rbis w&uuml;rfeln."},
                  {"@type": "HowToStep", "text": "20 Minuten kochen &amp; p&uuml;rieren."}
                ]
              }
            ]
          }
          </script>
        </head>
      </html>
    ''';

    final recipe = RecipeUrlImporter.parseHtml(
      html,
      'https://example.com/kuerbis-suppe',
    );
    expect(recipe.title, 'Kürbis-Suppe');
    expect(recipe.imageUrl, 'https://example.com/suppe.jpg');
    expect(recipe.ingredients, ['1 Hokkaido Kürbis', '500 ml Brühe']);
    expect(recipe.instructions, [
      'Kürbis würfeln.',
      '20 Minuten kochen & pürieren.',
    ]);

    final description = recipe.formatDescription();
    expect(description, contains('*Zutaten*'));
    expect(description, contains('- 1 Hokkaido Kürbis'));
    expect(description, contains('*Zubereitung*'));
    expect(description, contains('1. Kürbis würfeln.'));
    expect(description, contains('Quelle: https://example.com/kuerbis-suppe'));
  });

  test('RecipeUrlImporter falls back to OpenGraph metadata when no JSON-LD exists', () {
    const html = '''
      <html>
        <head>
          <meta property="og:title" content="Omas Pfannkuchen" />
          <meta property="og:image" content="https://example.com/pfannkuchen.jpg" />
          <meta property="og:description" content="Schnell und fluffig." />
        </head>
      </html>
    ''';

    final recipe = RecipeUrlImporter.parseHtml(
      html,
      'https://example.com/pfannkuchen',
    );
    expect(recipe.title, 'Omas Pfannkuchen');
    expect(recipe.imageUrl, 'https://example.com/pfannkuchen.jpg');
    expect(
      recipe.formatDescription(),
      'Schnell und fluffig.\n\nQuelle: https://example.com/pfannkuchen',
    );
  });
}
