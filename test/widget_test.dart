import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:what2eat/dish_backup.dart';
import 'package:what2eat/home_page.dart';
import 'package:what2eat/models/dish.dart';
import 'package:what2eat/models/meal_plan.dart';
import 'package:what2eat/models/skip_swipe_direction.dart';
import 'package:what2eat/pages/dish_detail_page.dart';
import 'package:what2eat/pages/dishes_page.dart';
import 'package:what2eat/pages/planner_page.dart';
import 'package:what2eat/pages/settings_page.dart';
import 'package:what2eat/pages/swipe_page.dart';
import 'package:what2eat/services/recipe_ocr.dart';
import 'package:what2eat/services/recipe_url_importer.dart';
import 'package:what2eat/services/shopping_list_parser.dart';
import 'package:what2eat/widgets/dish_description.dart';
import 'package:what2eat/widgets/dish_image_picker_sheet.dart';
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

  testWidgets('DishesPage filters saved dishes without saved tag chip, shows info hint on tap, and clear button', (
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

    // 1. Saved filter inactive -> no saved chip, no Info button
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
            onClearSavedDishes: () {},
            isSearchVisible: false,
            searchQuery: '',
            onSearchChanged: (_) {},
            onSearchCleared: () {},
          ),
        ),
      ),
    );

    expect(find.textContaining('Gespeichert'), findsNothing);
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
            onClearSavedDishes: () => clearCalled = true,
            isSearchVisible: false,
            searchQuery: '',
            onSearchChanged: (_) {},
            onSearchCleared: () {},
          ),
        ),
      ),
    );

    expect(find.text('Salat'), findsOneWidget);
    expect(find.text('Pasta'), findsNothing);

    const hintText =
        'Einzelne Gerichte kannst du über das Lesezeichen-Symbol in den Gerichtsdetails entfernen. Über den Button am Listenende kannst du alle gespeicherten Gerichte gleichzeitig entfernen.';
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

  testWidgets('SettingsPage renders skip-direction dropdown and offline URL image toggle', (
    WidgetTester tester,
  ) async {
    var selectedDirection = SkipSwipeDirection.up;
    var offlineToggledValue = true;
    var downloadExistingCalled = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            onBackup: () {},
            themeMode: ThemeMode.system,
            onThemeModeChanged: (_) {},
            skipSwipeDirection: selectedDirection,
            onSkipSwipeDirectionChanged: (d) => selectedDirection = d,
            cacheUrlImagesOffline: true,
            onCacheUrlImagesOfflineChanged: (v) => offlineToggledValue = v,
            uncachedUrlImageCount: 2,
            onCacheExistingUrlImages: () => downloadExistingCalled = true,
            dishCount: 3,
            swipeIndex: 0,
            hasMoreCards: true,
          ),
        ),
      ),
    );

    expect(find.text('Überspringen beim Swipen'), findsOneWidget);
    expect(find.text('Nach oben'), findsOneWidget);
    await tester.tap(find.text('Nach oben'));
    await tester.pumpAndSettle();

    expect(find.text('Nach links'), findsOneWidget);
    expect(find.text('Beides'), findsOneWidget);
    await tester.tap(find.text('Nach links'));
    await tester.pumpAndSettle();
    expect(selectedDirection, SkipSwipeDirection.left);

    expect(find.text('URL-Bilder offline speichern'), findsOneWidget);
    await tester.tap(find.text('URL-Bilder offline speichern'));
    await tester.pump();
    expect(offlineToggledValue, isFalse);

    expect(find.text('Bestehende URL-Bilder herunterladen'), findsOneWidget);
    expect(find.text('2 Bilder noch nicht offline gespeichert'), findsOneWidget);
    await tester.tap(find.text('Bestehende URL-Bilder herunterladen'));
    await tester.pump();
    expect(downloadExistingCalled, isTrue);

    // When disabled, the bulk-download tile is hidden
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SettingsPage(
            onBackup: () {},
            themeMode: ThemeMode.system,
            onThemeModeChanged: (_) {},
            skipSwipeDirection: SkipSwipeDirection.both,
            onSkipSwipeDirectionChanged: (_) {},
            cacheUrlImagesOffline: false,
            onCacheUrlImagesOfflineChanged: (_) {},
            uncachedUrlImageCount: 2,
            onCacheExistingUrlImages: () {},
            dishCount: 3,
            swipeIndex: 0,
            hasMoreCards: true,
          ),
        ),
      ),
    );
    expect(find.text('Bestehende URL-Bilder herunterladen'), findsNothing);

    // Verify legacy bool migration
    expect(
      SkipSwipeDirection.fromStorage(null, legacySwipeLeftToSkip: false),
      SkipSwipeDirection.up,
    );
    expect(
      SkipSwipeDirection.fromStorage(null, legacySwipeLeftToSkip: true),
      SkipSwipeDirection.both,
    );
    expect(
      SkipSwipeDirection.fromStorage('left', legacySwipeLeftToSkip: false),
      SkipSwipeDirection.left,
    );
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

  test('RecipeUrlImporter detects bot challenges, resolves relative images, and parses microdata', () {
    expect(
      RecipeUrlImporter.isBotChallengeHtml(
        '<html><head><title>Just a moment...</title></head><body></body></html>',
      ),
      isTrue,
    );
    expect(
      RecipeUrlImporter.isBotChallengeHtml(
        '<html><head><title>Lasagne ohne Fleisch</title></head><body></body></html>',
      ),
      isFalse,
    );

    const microdataHtml = '''
      <html>
        <head>
          <meta property="og:title" content="Lasagne ohne Fleisch" />
          <meta property="og:image" content="//img.rewe-static.de/lasagne.jpg" />
        </head>
        <body>
          <li itemprop="recipeIngredient">250 g Lasagneplatten</li>
          <li itemprop="recipeIngredient">400 g Spinat</li>
          <p itemprop="recipeInstructions">Alles schichten und 35 Minuten backen.</p>
        </body>
      </html>
    ''';

    final recipe = RecipeUrlImporter.parseHtml(
      microdataHtml,
      'https://www.rewe.de/rezepte/lasagne-ohne-fleisch/',
    );
    expect(recipe.title, 'Lasagne ohne Fleisch');
    expect(recipe.imageUrl, 'https://img.rewe-static.de/lasagne.jpg');
    expect(recipe.hasStructuredRecipe, isTrue);
    expect(recipe.ingredients, ['250 g Lasagneplatten', '400 g Spinat']);
    expect(recipe.instructions, ['Alles schichten und 35 Minuten backen.']);
  });

  testWidgets('SwipePage keeps filter chips visible when active filters match no dishes', (
    WidgetTester tester,
  ) async {
    final toggledTags = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SwipePage(
            dishes: const [],
            swipeIndex: 0,
            isSwipeCardFlipped: false,
            swipeVerticalOffset: 0,
            swipeHorizontalOffset: 0,
            isRejecting: false,
            isAnimatingHorizontal: false,
            skipSwipeDirection: SkipSwipeDirection.up,
            onReset: () {},
            onRejectSwipe: ({bool animate = true}) {},
            onSaveSwipe: (_) {},
            onSkipLeftSwipe: () {},
            onScheduleDish: (_) async {},
            onPreviousDish: () {},
            onFlipCard: () {},
            onVerticalDragUpdate: (_) {},
            onVerticalDragEnd: (_) {},
            onVerticalDragCancel: () {},
            onHorizontalDragUpdate: (_) {},
            onHorizontalDragEnd: (_) {},
            onHorizontalDragCancel: () {},
            allTags: const ['Vegetarisch', 'Schnell', 'Ofen'],
            activeTags: const {'Vegetarisch', 'Schnell'},
            onTagToggled: toggledTags.add,
          ),
        ),
      ),
    );

    expect(find.text('Alle'), findsOneWidget);
    expect(find.text('Vegetarisch'), findsOneWidget);
    expect(find.text('Schnell'), findsOneWidget);
    expect(
      find.text('Keine Gerichte passen zu den ausgewählten Filtern.'),
      findsOneWidget,
    );
    expect(find.text('Filter zurücksetzen'), findsOneWidget);

    await tester.tap(find.text('Schnell'));
    await tester.pump();
    expect(toggledTags, ['Schnell']);

    await tester.tap(find.text('Filter zurücksetzen'));
    await tester.pump();
    expect(toggledTags, ['Schnell', '__clear__']);
  });

  testWidgets('Back navigation disables saved filter instead of exiting app', (
    WidgetTester tester,
  ) async {
    final unsaved = Dish(
      id: '1',
      title: 'Pasta',
      description: 'Lecker',
      imageUrl: '',
    );
    final saved = Dish(
      id: '2',
      title: 'Salat',
      description: 'Frisch',
      imageUrl: '',
      isSaved: true,
    );

    SharedPreferences.setMockInitialValues({
      'saved_dishes': [
        jsonEncode(unsaved.toJson()),
        jsonEncode(saved.toJson()),
      ],
    });

    await tester.pumpWidget(const What2EatApp());
    await tester.pumpAndSettle();

    expect(find.text('Pasta'), findsOneWidget);
    expect(find.text('Salat'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.bookmark_border));
    await tester.pumpAndSettle();

    expect(find.text('Salat'), findsOneWidget);
    expect(find.text('Pasta'), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();

    expect(find.text('Pasta'), findsOneWidget);
    expect(find.text('Salat'), findsOneWidget);
  });

  testWidgets('Fast drag-down on DishDetailSheet closes modal without popping root route', (
    WidgetTester tester,
  ) async {
    final dish = Dish(
      id: 'd-drag',
      title: 'Lasagne',
      description: 'Lecker aus dem Ofen',
      imageUrl: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  showModalBottomSheet<DishDetailResult>(
                    context: context,
                    isScrollControlled: true,
                    useSafeArea: true,
                    backgroundColor: Colors.transparent,
                    elevation: 0,
                    showDragHandle: false,
                    enableDrag: false,
                    isDismissible: false,
                    builder: (_) => DishDetailSheet(
                      dish: dish,
                      onConfirmDelete: (_) async => false,
                      onDelete: (_) async {},
                      onToggleSaved: (_, __) async {},
                      onScheduleDish: (_) async {},
                    ),
                  );
                },
                child: const Text('Open Dish'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open Dish'));
    await tester.pumpAndSettle();
    expect(find.text('Lasagne'), findsOneWidget);

    await tester.fling(find.text('Lasagne'), const Offset(0, 700), 3000);
    await tester.pumpAndSettle();

    expect(find.text('Lasagne'), findsNothing);
    expect(find.text('Open Dish'), findsOneWidget);
  });

  testWidgets('PlannerPage week view renders empty days as compact single-line rows', (
    WidgetTester tester,
  ) async {
    final today = MealPlanUtils.dateOnly(DateTime.now());
    final weekStart = MealPlanUtils.weekStart(today);
    final sunday = weekStart.add(const Duration(days: 6));
    final dish = Dish(
      id: 'd-sun',
      title: 'Sonntagsbraten',
      description: 'Festlich',
      imageUrl: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlannerPage(
            dishes: [dish],
            mealPlan: {
              MealPlanUtils.dateKey(sunday): ['d-sun'],
            },
            onAddDishToDate: (_, __) async {},
            onRemoveDishFromDate: (_, __) async {},
            onOpenDishDetail: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Empty days in week view should be compact single-line rows without the old placeholder text.
    expect(find.text('Noch nichts geplant'), findsNothing);
    // Planned Sunday dish should be reachable directly in the week view without scrolling.
    expect(find.text('Sonntagsbraten'), findsOneWidget);

    // Every + icon (empty & planned days) and the × remove icon must align on the same X axis.
    final closeCenterX = tester.getCenter(find.byIcon(Icons.close)).dx;
    final addIcons = find.byIcon(Icons.add_circle_outline);
    expect(addIcons, findsNWidgets(7));
    for (int i = 0; i < 7; i++) {
      expect(tester.getCenter(addIcons.at(i)).dx, closeTo(closeCenterX, 0.5));
    }
  });

  testWidgets('Long-press multi-select on DishesPage supports bulk save, bulk delete, and back cancel', (
    WidgetTester tester,
  ) async {
    final dishA = Dish(
      id: 'a',
      title: 'Pasta',
      description: 'Lecker',
      imageUrl: '',
    );
    final dishB = Dish(
      id: 'b',
      title: 'Curry',
      description: 'Würzig',
      imageUrl: '',
    );

    SharedPreferences.setMockInitialValues({
      'saved_dishes': [
        jsonEncode(dishA.toJson()),
        jsonEncode(dishB.toJson()),
      ],
    });

    await tester.pumpWidget(const What2EatApp());
    await tester.pumpAndSettle();

    final pastaCard = find.ancestor(
      of: find.text('Pasta'),
      matching: find.byType(Card),
    );
    final curryCard = find.ancestor(
      of: find.text('Curry'),
      matching: find.byType(Card),
    );

    // Long-press enters selection mode
    await tester.longPress(pastaCard);
    await tester.pumpAndSettle();
    expect(find.text('1 ausgewählt'), findsOneWidget);

    // Tap selects a second dish
    await tester.tap(curryCard);
    await tester.pumpAndSettle();
    expect(find.text('2 ausgewählt'), findsOneWidget);

    // Back swipe exits selection mode
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('2 ausgewählt'), findsNothing);
    expect(find.text('Gerichte'), findsWidgets);

    // Select both and bulk-save
    await tester.longPress(pastaCard);
    await tester.pumpAndSettle();
    await tester.tap(curryCard);
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.bookmark_add_outlined));
    await tester.pumpAndSettle();

    expect(find.text('2 ausgewählt'), findsNothing);
    expect(find.text('2'), findsOneWidget); // Saved badge count

    // Long-press a saved dish -> shows unsave icon, then bulk-delete it
    await tester.longPress(pastaCard);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.bookmark_remove_outlined), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text('Gericht löschen'), findsOneWidget);
    expect(find.text('• Pasta'), findsOneWidget);

    await tester.tap(find.text('Löschen'));
    await tester.pumpAndSettle();

    expect(find.text('Pasta'), findsNothing);
    expect(find.text('Curry'), findsOneWidget);
  });

  testWidgets('Multi-select on DishesPage assigns known and new tags to selected dishes', (
    WidgetTester tester,
  ) async {
    final dishA = Dish(
      id: 'a',
      title: 'Pasta',
      description: 'Lecker',
      imageUrl: '',
      tags: const ['Italienisch'],
    );
    final dishB = Dish(
      id: 'b',
      title: 'Curry',
      description: 'Würzig',
      imageUrl: '',
    );

    SharedPreferences.setMockInitialValues({
      'saved_dishes': [
        jsonEncode(dishA.toJson()),
        jsonEncode(dishB.toJson()),
      ],
    });

    await tester.pumpWidget(const What2EatApp());
    await tester.pumpAndSettle();

    final pastaCard = find.ancestor(
      of: find.text('Pasta'),
      matching: find.byType(Card),
    );
    final curryCard = find.ancestor(
      of: find.text('Curry'),
      matching: find.byType(Card),
    );

    // Select both dishes and open Tag zuweisen dialog
    await tester.longPress(pastaCard);
    await tester.pumpAndSettle();
    await tester.tap(curryCard);
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.label_outline));
    await tester.pumpAndSettle();
    expect(find.text('Tag zuweisen (2 Gerichte)'), findsOneWidget);

    // Pick known tag 'Italienisch' inside the dialog and also type a new tag 'Favorit'
    final dialogTagChip = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.text('Italienisch'),
    );
    await tester.tap(dialogTagChip);
    await tester.pumpAndSettle();

    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      'Favorit',
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Zuweisen'));
    await tester.pumpAndSettle();

    // Selection mode ended and new tag 'Favorit' appears in the filter bar
    expect(find.text('2 ausgewählt'), findsNothing);
    expect(find.text('Favorit'), findsOneWidget);

    // Filtering by 'Favorit' shows both dishes
    await tester.tap(find.text('Favorit'));
    await tester.pumpAndSettle();
    expect(find.text('Pasta'), findsOneWidget);
    expect(find.text('Curry'), findsOneWidget);
  });

  testWidgets('New dish dialog uses image icon button and full-width save button', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({'saved_dishes': <String>[]});

    await tester.pumpWidget(const What2EatApp());
    await tester.pumpAndSettle();

    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();

    expect(find.text('Neues Gericht'), findsOneWidget);
    expect(find.byIcon(Icons.image_outlined), findsOneWidget);
    expect(find.byIcon(Icons.add_a_photo_outlined), findsNothing);
    expect(find.text('Gericht speichern'), findsOneWidget);
    expect(find.text('Tags'), findsOneWidget);
  });

  testWidgets('DishImagePickerSheet shows Foto aufnehmen and Rezept scannen above Galerie', (
    WidgetTester tester,
  ) async {
    DishImagePickerResult? result;

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  result = await showDishImagePickerSheet(
                    context,
                    autoLoadGallery: false,
                  );
                },
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();

    expect(find.text('Bild hinzufügen'), findsOneWidget);
    expect(find.text('Foto aufnehmen'), findsOneWidget);
    expect(find.text('Rezept scannen'), findsOneWidget);
    expect(find.text('Galerie'), findsOneWidget);

    // Quick actions are above the Galerie section
    final cameraY = tester.getCenter(find.text('Foto aufnehmen')).dy;
    final scanY = tester.getCenter(find.text('Rezept scannen')).dy;
    final galleryY = tester.getCenter(find.text('Galerie')).dy;
    expect(cameraY, lessThan(galleryY));
    expect(scanY, lessThan(galleryY));

    await tester.tap(find.text('Rezept scannen'));
    await tester.pumpAndSettle();
    expect(result?.action, DishImagePickerAction.scanRecipe);

    // Open again and tap Foto aufnehmen
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Foto aufnehmen'));
    await tester.pumpAndSettle();
    expect(result?.action, DishImagePickerAction.camera);
  });

  testWidgets('DishDescription renders #, ##, and ### headings with hierarchy', (
    WidgetTester tester,
  ) async {
    const description =
        '# Haupttitel\n'
        '## Zutaten\n'
        '- 200 g Nudeln\n'
        '### Tipps\n'
        'Normaler Text\n'
        '#vegan\n'
        '#### Keine Überschrift';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DishDescription(
            description: description,
            style: TextStyle(fontSize: 16),
          ),
        ),
      ),
    );

    final h1Text = tester.widget<Text>(find.text('Haupttitel'));
    final h2Text = tester.widget<Text>(find.text('Zutaten'));
    final h3Text = tester.widget<Text>(find.text('Tipps'));
    final bodyText = tester.widget<Text>(find.text('Normaler Text'));
    final hashtagText = tester.widget<Text>(find.text('#vegan'));
    final h4Text = tester.widget<Text>(find.text('#### Keine Überschrift'));

    final h1Style = h1Text.textSpan!.style!;
    final h2Style = h2Text.textSpan!.style!;
    final h3Style = h3Text.textSpan!.style!;
    final bodyStyle = bodyText.textSpan!.style!;

    expect(h1Style.fontSize!, greaterThan(h2Style.fontSize!));
    expect(h2Style.fontSize!, greaterThan(h3Style.fontSize!));
    expect(h3Style.fontSize!, greaterThan(bodyStyle.fontSize!));
    expect(h1Style.fontWeight, FontWeight.w700);
    expect(h2Style.fontWeight, FontWeight.w700);
    expect(h3Style.fontWeight, FontWeight.w600);

    // Bullet item, hashtag without space, and #### stay regular body text
    expect(find.text('200 g Nudeln'), findsOneWidget);
    expect(hashtagText.textSpan!.style!.fontSize, 16);
    expect(h4Text.textSpan!.style!.fontSize, 16);
  });

  testWidgets('DishDescription renders single heading and truncateToFit headings', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Column(
            children: [
              DishDescription(
                description: '# Einzeltitel',
                style: TextStyle(fontSize: 16),
              ),
              SizedBox(
                height: 100,
                child: DishDescription(
                  description: '## Kurz\nText darunter',
                  style: TextStyle(fontSize: 16),
                  truncateToFit: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final singleHeading = tester.widget<Text>(find.text('Einzeltitel'));
    expect(singleHeading.textSpan!.style!.fontSize!, greaterThan(16));
    expect(singleHeading.textSpan!.style!.fontWeight, FontWeight.w700);

    final truncated = tester.widget<Text>(find.textContaining('Kurz'));
    expect(truncated.textSpan!.toPlainText(), 'Kurz\nText darunter');
  });

  testWidgets('DishDetailSheet shows direct edit button at top-right of description', (
    WidgetTester tester,
  ) async {
    DishDetailResult? sheetResult;
    final dish = Dish(
      id: 'edit-desc-1',
      title: 'Pasta',
      description: 'Leckere Pasta mit Tomatensauce',
      imageUrl: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  sheetResult = await showModalBottomSheet<DishDetailResult>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) => DishDetailSheet(
                      dish: dish,
                      onConfirmDelete: (_) async => false,
                      onDelete: (_) async {},
                      onToggleSaved: (_, __) async {},
                      onScheduleDish: (_) async {},
                    ),
                  );
                },
                child: const Text('Details öffnen'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Details öffnen'));
    await tester.pumpAndSettle();

    final editIcon = find.byIcon(Icons.edit_outlined);
    expect(editIcon, findsOneWidget);

    final descriptionRect = tester.getRect(
      find.text('Leckere Pasta mit Tomatensauce'),
    );
    final editRect = tester.getRect(editIcon);
    expect(editRect.left, greaterThan(descriptionRect.left));

    await tester.tap(editIcon);
    await tester.pumpAndSettle();
    expect(sheetResult, DishDetailResult.edit);
  });

  testWidgets('DishDescription supports * bullets with tighter vertical spacing and keeps *bold*', (
    WidgetTester tester,
  ) async {
    const description =
        '*Zutaten*\n'
        '* 200 g Nudeln\n'
        '* 1 Dose Tomaten\n'
        '- Basilikum\n'
        'Guten Appetit!';

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: DishDescription(
            description: description,
            style: TextStyle(fontSize: 16),
          ),
        ),
      ),
    );

    // Three bullet markers for the three bullet lines (*, *, -)
    expect(find.text('• '), findsNWidgets(3));
    expect(find.text('200 g Nudeln'), findsOneWidget);
    expect(find.text('1 Dose Tomaten'), findsOneWidget);
    expect(find.text('Basilikum'), findsOneWidget);

    // *Zutaten* without space after * stays bold non-bullet text
    final boldHeading = tester.widget<Text>(find.text('Zutaten'));
    final boldChild =
        (boldHeading.textSpan! as TextSpan).children!.first as TextSpan;
    expect(boldChild.style?.fontWeight, FontWeight.bold);

    // Vertical gap between consecutive bullets is tighter than after the list
    final bullet1Bottom = tester.getRect(find.text('200 g Nudeln')).bottom;
    final bullet2Top = tester.getRect(find.text('1 Dose Tomaten')).top;
    final bullet3Bottom = tester.getRect(find.text('Basilikum')).bottom;
    final footerTop = tester.getRect(find.text('Guten Appetit!')).top;

    expect(bullet2Top - bullet1Bottom, closeTo(2.0, 0.5));
    expect(footerTop - bullet3Bottom, greaterThan(bullet2Top - bullet1Bottom));
  });

  test('RecipeUrlImporter.downloadImage sends browser headers and saves image locally', () async {
    final previousOverrides = HttpOverrides.current;
    HttpOverrides.global = null;
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final tempDir = await Directory.systemTemp.createTemp('what2eat_img_test_');
    try {
      String? capturedUserAgent;
      String? capturedReferer;
      server.listen((request) {
        capturedUserAgent = request.headers.value(HttpHeaders.userAgentHeader);
        capturedReferer = request.headers.value(HttpHeaders.refererHeader);
        if (capturedUserAgent == null || capturedUserAgent!.contains('Dart/')) {
          request.response.statusCode = HttpStatus.forbidden;
          request.response.close();
          return;
        }
        if (request.uri.path == '/photo.jpg') {
          request.response.headers.contentType = ContentType('image', 'jpeg');
          request.response.add(const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
          request.response.close();
        } else {
          request.response.headers.contentType = ContentType.html;
          request.response.write('<html>Forbidden</html>');
          request.response.close();
        }
      });

      final imageUrl = 'http://127.0.0.1:${server.port}/photo.jpg';
      final savedPath = await RecipeUrlImporter.downloadImage(
        imageUrl,
        tempDir,
        refererUrl: 'https://www.gaumenfreundin.de/kartoffel-lauch-suppe/',
      );

      expect(savedPath, isNotNull);
      expect(savedPath!.endsWith('.jpg'), isTrue);
      expect(File(savedPath).existsSync(), isTrue);
      expect(File(savedPath).readAsBytesSync(), const [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10]);
      expect(capturedUserAgent, RecipeUrlImporter.browserUserAgent);
      expect(capturedReferer, 'https://www.gaumenfreundin.de/kartoffel-lauch-suppe/');

      // Non-image HTML responses must not be saved
      final htmlPath = await RecipeUrlImporter.downloadImage(
        'http://127.0.0.1:${server.port}/error.html',
        tempDir,
      );
      expect(htmlPath, isNull);
    } finally {
      HttpOverrides.global = previousOverrides;
      await server.close(force: true);
      if (tempDir.existsSync()) {
        await tempDir.delete(recursive: true);
      }
    }
  });

  testWidgets('3-state tag filter cycles include -> exclude -> reset and narrows visible tags', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final pasta = Dish(
      id: '1',
      title: 'Pasta',
      description: 'Lecker',
      imageUrl: '',
      tags: const ['Italienisch', 'Vegetarisch'],
    );
    final pizza = Dish(
      id: '2',
      title: 'Pizza',
      description: 'Knusprig',
      imageUrl: '',
      tags: const ['Italienisch', 'Ofen'],
    );
    final curry = Dish(
      id: '3',
      title: 'Curry',
      description: 'Würzig',
      imageUrl: '',
      tags: const ['Asiatisch', 'Schnell'],
    );

    SharedPreferences.setMockInitialValues({
      'saved_dishes': [
        jsonEncode(pasta.toJson()),
        jsonEncode(pizza.toJson()),
        jsonEncode(curry.toJson()),
      ],
    });

    await tester.pumpWidget(const What2EatApp());
    await tester.pumpAndSettle();

    // Initially all dishes and all tags are visible
    expect(find.text('Pasta'), findsOneWidget);
    expect(find.text('Pizza'), findsOneWidget);
    expect(find.text('Curry'), findsOneWidget);
    expect(find.text('Italienisch'), findsOneWidget);
    expect(find.text('Vegetarisch'), findsOneWidget);
    expect(find.text('Ofen'), findsOneWidget);
    expect(find.text('Asiatisch'), findsOneWidget);
    expect(find.text('Schnell'), findsOneWidget);

    // 1st tap on 'Italienisch': include -> only Italian dishes and tags that can narrow further
    await tester.tap(find.text('Italienisch'));
    await tester.pumpAndSettle();

    expect(find.text('Pasta'), findsOneWidget);
    expect(find.text('Pizza'), findsOneWidget);
    expect(find.text('Curry'), findsNothing);
    expect(find.text('Italienisch'), findsOneWidget);
    expect(find.text('Vegetarisch'), findsOneWidget);
    expect(find.text('Ofen'), findsOneWidget);
    expect(find.text('Asiatisch'), findsNothing);
    expect(find.text('Schnell'), findsNothing);
    expect(find.byIcon(Icons.block), findsNothing);

    // 2nd tap on 'Italienisch': exclude -> only non-Italian dishes and tags from those dishes
    await tester.tap(find.text('Italienisch'));
    await tester.pumpAndSettle();

    expect(find.text('Pasta'), findsNothing);
    expect(find.text('Pizza'), findsNothing);
    expect(find.text('Curry'), findsOneWidget);
    expect(find.text('Italienisch'), findsOneWidget);
    expect(find.byIcon(Icons.block), findsOneWidget);
    expect(find.text('Asiatisch'), findsOneWidget);
    expect(find.text('Schnell'), findsOneWidget);
    expect(find.text('Vegetarisch'), findsNothing);
    expect(find.text('Ofen'), findsNothing);

    // 3rd tap on 'Italienisch': reset -> all dishes and all tags visible again
    await tester.tap(find.text('Italienisch'));
    await tester.pumpAndSettle();

    expect(find.text('Pasta'), findsOneWidget);
    expect(find.text('Pizza'), findsOneWidget);
    expect(find.text('Curry'), findsOneWidget);
    expect(find.byIcon(Icons.block), findsNothing);
    expect(find.text('Italienisch'), findsOneWidget);
    expect(find.text('Vegetarisch'), findsOneWidget);
    expect(find.text('Ofen'), findsOneWidget);
    expect(find.text('Asiatisch'), findsOneWidget);
    expect(find.text('Schnell'), findsOneWidget);
  });

  testWidgets('SwipePage displays excluded tag chip and reset button when all dishes are excluded', (
    WidgetTester tester,
  ) async {
    final toggledTags = <String>[];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SwipePage(
            dishes: const [],
            swipeIndex: 0,
            isSwipeCardFlipped: false,
            swipeVerticalOffset: 0,
            swipeHorizontalOffset: 0,
            isRejecting: false,
            isAnimatingHorizontal: false,
            skipSwipeDirection: SkipSwipeDirection.up,
            onReset: () {},
            onRejectSwipe: ({bool animate = true}) {},
            onSaveSwipe: (_) {},
            onSkipLeftSwipe: () {},
            onScheduleDish: (_) async {},
            onPreviousDish: () {},
            onFlipCard: () {},
            onVerticalDragUpdate: (_) {},
            onVerticalDragEnd: (_) {},
            onVerticalDragCancel: () {},
            onHorizontalDragUpdate: (_) {},
            onHorizontalDragEnd: (_) {},
            onHorizontalDragCancel: () {},
            allTags: const ['Vegetarisch', 'Schnell'],
            activeTags: const {},
            excludedTags: const {'Vegetarisch'},
            onTagToggled: toggledTags.add,
          ),
        ),
      ),
    );

    expect(find.text('Vegetarisch'), findsOneWidget);
    expect(find.byIcon(Icons.block), findsOneWidget);
    expect(find.text('Schnell'), findsNothing);
    expect(
      find.text('Keine Gerichte passen zu den ausgewählten Filtern.'),
      findsOneWidget,
    );
    expect(find.text('Filter zurücksetzen'), findsOneWidget);

    await tester.tap(find.text('Filter zurücksetzen'));
    await tester.pump();
    expect(toggledTags, ['__clear__']);
  });

  testWidgets('TagFilterBar expands to multi-line Wrap on arrow tap and collapses back to horizontal ListView', (
    WidgetTester tester,
  ) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final toggledTags = <String>[];
    final manyTags = const [
      'Asiatisch',
      'Frühstück',
      'Gesund',
      'Italienisch',
      'Low Carb',
      'Ofen',
      'Pasta',
      'Schnell',
      'Suppe',
      'Vegetarisch',
    ];

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: DishesPage(
            dishes: [
              Dish(
                id: '1',
                title: 'Testgericht',
                description: 'Beschreibung',
                imageUrl: '',
                tags: manyTags,
              ),
            ],
            onTap: (_) {},
            onDelete: (_) {},
            onEdit: (_) {},
            onConfirmDelete: (_) async => false,
            onAdd: () {},
            allTags: manyTags,
            activeTags: const {},
            onTagToggled: toggledTags.add,
            isSavedFilterActive: false,
            onClearSavedDishes: () {},
            isSearchVisible: false,
            searchQuery: '',
            onSearchChanged: (_) {},
            onSearchCleared: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Collapsed: horizontal ListView present, Wrap absent, expand button visible
    expect(find.byType(ListView), findsOneWidget);
    expect(find.byType(Wrap), findsNothing);
    expect(find.byTooltip('Tags ausklappen'), findsOneWidget);

    // Tap arrow to expand into multi-line Wrap
    await tester.tap(find.byTooltip('Tags ausklappen'));
    await tester.pumpAndSettle();

    expect(find.byType(Wrap), findsOneWidget);
    expect(find.byTooltip('Tags einklappen'), findsOneWidget);
    expect(find.text('Vegetarisch'), findsOneWidget);

    // Verify chips actually wrapped onto multiple rows (different Y coordinates)
    final firstChipY = tester.getTopLeft(find.text('Alle')).dy;
    final lastChipY = tester.getTopLeft(find.text('Vegetarisch')).dy;
    expect(lastChipY, greaterThan(firstChipY));

    // Tapping a tag in expanded view still triggers onTagToggled
    await tester.ensureVisible(find.text('Vegetarisch'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vegetarisch'));
    await tester.pump();
    expect(toggledTags, ['Vegetarisch']);

    // Tap arrow again to collapse back to horizontal ListView
    await tester.tap(find.byTooltip('Tags einklappen'));
    await tester.pumpAndSettle();

    expect(find.byType(Wrap), findsNothing);
    expect(find.byType(ListView), findsOneWidget);
    expect(find.byTooltip('Tags ausklappen'), findsOneWidget);
  });

  test('ShoppingListParser extracts Zutaten sections and merges matching quantities', () {
    final pasta = Dish(
      id: 'p1',
      title: 'Pasta',
      description: '*Zutaten*\n- 200 g Nudeln\n- 1 Dose Tomaten\n- Salz\n\n*Zubereitung*\n1. Nudeln kochen.',
      imageUrl: '',
    );
    final auflauf = Dish(
      id: 'p2',
      title: 'Auflauf',
      description: '## Zutaten\n* 300 g Nudeln\n* 2 Dosen Tomaten\n* Salz\n\n## Zubereitung\nAlles backen.',
      imageUrl: '',
    );
    final noIngredients = Dish(
      id: 'p3',
      title: 'Brötchen',
      description: 'Einfach beim Bäcker holen.',
      imageUrl: '',
    );

    final result = ShoppingListParser.buildShoppingList([
      pasta,
      auflauf,
      noIngredients,
    ]);

    expect(result.items.map((e) => e.displayText).toList(), [
      '500 g Nudeln',
      '3 Dose Tomaten',
      'Salz',
    ]);
    expect(result.items[0].dishTitles, ['Pasta', 'Auflauf']);
    expect(result.dishesWithoutIngredients, ['Brötchen']);

    final clipboardText = ShoppingListParser.formatForClipboard(
      result.items,
      checkedKeys: {result.items[2].key},
    );
    expect(clipboardText, contains('[ ] 500 g Nudeln'));
    expect(clipboardText, contains('[x] Salz'));
  });

  testWidgets('PlannerPage shows shopping list under week planner and toggles checkmarks', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final today = MealPlanUtils.dateOnly(DateTime.now());
    final weekStart = MealPlanUtils.weekStart(today);
    final monday = weekStart;
    final wednesday = weekStart.add(const Duration(days: 2));

    final pasta = Dish(
      id: 'd1',
      title: 'Pasta',
      description: '*Zutaten*\n- 200 g Nudeln\n- 1 Zwiebel\n\n*Zubereitung*\n1. Kochen.',
      imageUrl: '',
    );
    final curry = Dish(
      id: 'd2',
      title: 'Curry',
      description: '# Zutaten\n- 2 Zwiebel\n- 400 ml Kokosmilch\n\n# Zubereitung\nKöcheln lassen.',
      imageUrl: '',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PlannerPage(
            dishes: [pasta, curry],
            mealPlan: {
              MealPlanUtils.dateKey(monday): ['d1'],
              MealPlanUtils.dateKey(wednesday): ['d2'],
            },
            onAddDishToDate: (_, __) async {},
            onRemoveDishFromDate: (_, __) async {},
            onOpenDishDetail: (_) {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.scrollUntilVisible(
      find.text('Einkaufsliste'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();

    expect(find.text('Einkaufsliste'), findsOneWidget);
    expect(find.text('200 g Nudeln'), findsOneWidget);
    expect(find.text('3 Zwiebel'), findsOneWidget);
    expect(find.text('400 ml Kokosmilch'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);

    // Tick first item
    await tester.tap(find.text('200 g Nudeln'));
    await tester.pumpAndSettle();
    expect(find.text('1/3'), findsOneWidget);
    expect(find.byTooltip('Alle Häkchen entfernen'), findsOneWidget);

    // Reset all checkmarks
    await tester.tap(find.byTooltip('Alle Häkchen entfernen'));
    await tester.pumpAndSettle();
    expect(find.text('1/3'), findsNothing);
    expect(find.text('3'), findsOneWidget);
  });
}



