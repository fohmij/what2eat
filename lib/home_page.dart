import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:what2eat/pages/dish_detail_page.dart';
import 'dart:convert';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:what2eat/pages/dishes_page.dart';
import 'package:what2eat/pages/planner_page.dart';
import 'package:what2eat/pages/recipe_webview_import_page.dart';
import 'package:what2eat/pages/swipe_page.dart';
import 'package:what2eat/pages/settings_page.dart';
import 'package:what2eat/pages/backup_page.dart';
import 'package:what2eat/models/dish.dart';
import 'package:what2eat/models/meal_plan.dart';
import 'package:what2eat/models/skip_swipe_direction.dart';
import 'package:what2eat/services/recipe_ocr.dart';
import 'package:what2eat/services/recipe_url_importer.dart';
import 'package:what2eat/theme/app_theme.dart';
import 'package:what2eat/widgets/dish_image_picker_sheet.dart';
import 'package:what2eat/widgets/tag_filter_bar.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

enum _DescriptionImportAction { scanRecipe, importFromUrl }

class What2EatApp extends StatefulWidget {
  const What2EatApp({super.key});

  @override
  State<What2EatApp> createState() => _What2EatAppState();
}

class _What2EatAppState extends State<What2EatApp> {
  ThemeMode _themeMode = ThemeMode.system;

  void _updateThemeMode(ThemeMode mode) {
    setState(() {
      _themeMode = mode;
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false, // 🔥 hinzufügen
      title: 'What2Eat',
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: _themeMode,
      home: MetaHomePage(
        themeMode: _themeMode,
        onThemeModeChanged: _updateThemeMode,
      ),
    );
  }
}

class MetaHomePage extends StatefulWidget {
  const MetaHomePage({
    super.key,
    required this.themeMode,
    required this.onThemeModeChanged,
  });

  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  State<MetaHomePage> createState() => _MetaHomePageState();
}

class _MetaHomePageState extends State<MetaHomePage> {
  static const String _storageKey = 'saved_dishes';
  static const String _swipeLeftToSkipKey = 'swipe_left_to_skip';
  static const String _skipSwipeDirectionKey = 'skip_swipe_direction';
  static const String _cacheUrlImagesOfflineKey = 'cache_url_images_offline';
  static const String _mealPlanStorageKey = 'meal_plan_v1';

  final ImagePicker _picker = ImagePicker();
  final List<Dish> _dishes = [];
  final List<String> _swipeOrder = [];
  MealPlanMap _mealPlan = {};
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final TextEditingController _tagController = TextEditingController();
  final _imageUrlController = TextEditingController();
  final _descriptionController = TextEditingController();
  final List<String> _allTags = [];
  final Set<String> _selectedTags = {};

  String? _selectedImagePath;
  Dish? _editingDish;
  bool _isEditing = false;
  int _selectedIndex = 0;
  int _swipeIndex = 0;
  bool _isSwipeCardFlipped = false;
  double _swipeVerticalOffset = 0.0;
  double _swipeHorizontalOffset = 0.0;
  bool _isRejecting = false;
  bool _isAnimatingHorizontal = false;
  SkipSwipeDirection _skipSwipeDirection = SkipSwipeDirection.up;
  bool _cacheUrlImagesOffline = true;
  bool _isCachingUrlImages = false;
  bool _isSavedFilterActive = false;
  bool _isScanningRecipe = false;
  bool _isImportingRecipeUrl = false;
  bool _isDishSearchVisible = false;
  String _dishSearchQuery = '';
  final Set<String> _activeTags = {};
  final Set<String> _excludedTags = {};
  final Set<String> _selectedDishIds = {};

  bool get isOnSwipePage => _selectedIndex == 1;
  bool get _hasMoreCards => _swipeIndex < _dishes.length;

  @override
  void initState() {
    super.initState();
    _ready = _loadData();
  }

  late final Future<void> _ready;

  Future<void> _openBackup() async {
    await _ready;
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => BackupPage(
          dishes: _dishes,
          mealPlan: _mealPlan,
          onRestore: _restoreDishes,
        ),
      ),
    );
  }

  Future<void> _openSettings() async {
    await _ready;
    if (!mounted) return;
    var currentThemeMode = widget.themeMode;
    var currentSkipSwipeDirection = _skipSwipeDirection;
    var currentCacheUrlImagesOffline = _cacheUrlImagesOffline;
    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (routeContext) => StatefulBuilder(
          builder: (context, setRouteState) {
            return Scaffold(
              appBar: AppBar(
                title: const Text(
                  'Einstellungen',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 24),
                ),
                surfaceTintColor:
                    Theme.of(context).brightness == Brightness.light
                    ? const Color.fromARGB(255, 210, 214, 211)
                    : const Color.fromARGB(255, 50, 50, 60),
              ),
              body: SettingsPage(
                onBackup: _openBackup,
                themeMode: currentThemeMode,
                onThemeModeChanged: (mode) {
                  setRouteState(() => currentThemeMode = mode);
                  widget.onThemeModeChanged(mode);
                },
                skipSwipeDirection: currentSkipSwipeDirection,
                onSkipSwipeDirectionChanged: (direction) {
                  setRouteState(() => currentSkipSwipeDirection = direction);
                  _setSkipSwipeDirection(direction);
                },
                cacheUrlImagesOffline: currentCacheUrlImagesOffline,
                onCacheUrlImagesOfflineChanged: (value) {
                  setRouteState(() => currentCacheUrlImagesOffline = value);
                  _setCacheUrlImagesOffline(value);
                },
                uncachedUrlImageCount: _countUncachedUrlImages(),
                isCachingUrlImages: _isCachingUrlImages,
                onCacheExistingUrlImages: () {
                  _cacheExistingUrlImages(
                    routeContext,
                    () {
                      if (routeContext.mounted) {
                        setRouteState(() {});
                      }
                    },
                  );
                },
                dishCount: _dishes.length,
                swipeIndex: _swipeIndex,
                hasMoreCards: _swipeIndex < _dishes.length,
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _restoreDishes(
    List<Dish> restored,
    MealPlanMap restoredPlan,
  ) async {
    final ids = restored.map((dish) => dish.id).toSet();
    final merged = [...restored, ..._dishes.where((d) => !ids.contains(d.id))];
    final mergedPlan = MealPlanUtils.mergePlans(_mealPlan, restoredPlan);
    final prefs = await SharedPreferences.getInstance();
    try {
      if (!await prefs.setStringList(
        _storageKey,
        merged.map((d) => jsonEncode(d.toJson())).toList(),
      )) {
        throw StateError('Backup konnte nicht gespeichert werden.');
      }
      await prefs.setString(
        _mealPlanStorageKey,
        MealPlanUtils.encodeToString(mergedPlan),
      );
    } catch (_) {
      await prefs.reload();
      rethrow;
    }
    if (!mounted) return;
    setState(() {
      _dishes
        ..clear()
        ..addAll(merged);
      _mealPlan = mergedPlan;
      _activeTags.clear();
      _excludedTags.clear();
      _isSavedFilterActive = false;
      _dishSearchQuery = '';
    });
    _extractTags();
    await _resetSwipeStack();
  }

  Future<void> _loadData() async {
    await _loadSettings();
    await _loadDishes();
  }

  Future<void> _loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _skipSwipeDirection = SkipSwipeDirection.fromStorage(
        prefs.getString(_skipSwipeDirectionKey),
        legacySwipeLeftToSkip: prefs.getBool(_swipeLeftToSkipKey) ?? false,
      );
      _cacheUrlImagesOffline =
          prefs.getBool(_cacheUrlImagesOfflineKey) ?? true;
      _mealPlan = MealPlanUtils.decodeFromString(
        prefs.getString(_mealPlanStorageKey),
      );
    });
  }

  Future<void> _saveMealPlan() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _mealPlanStorageKey,
      MealPlanUtils.encodeToString(_mealPlan),
    );
  }

  Future<void> _addDishToDate(Dish dish, DateTime date) async {
    final key = MealPlanUtils.dateKey(date);
    final current = List<String>.from(_mealPlan[key] ?? const []);
    final alreadyPlanned = current.contains(dish.id);

    if (!alreadyPlanned) {
      current.add(dish.id);
      setState(() {
        _mealPlan = {..._mealPlan, key: current};
      });
      await _saveMealPlan();
    }

    if (!mounted) return;
    final formattedDate = MealPlanUtils.formatShortDate(date);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          alreadyPlanned
              ? '„${dish.title}“ ist bereits für $formattedDate eingeplant'
              : '„${dish.title}“ für $formattedDate eingeplant',
        ),
      ),
    );
  }

  Future<void> _removeDishFromDate(String dishId, DateTime date) async {
    final key = MealPlanUtils.dateKey(date);
    final current = List<String>.from(_mealPlan[key] ?? const []);
    if (!current.remove(dishId)) return;

    setState(() {
      final updated = Map<String, List<String>>.from(_mealPlan);
      if (current.isEmpty) {
        updated.remove(key);
      } else {
        updated[key] = current;
      }
      _mealPlan = updated;
    });
    await _saveMealPlan();
  }

  Future<void> _scheduleDishWithPicker(Dish dish) async {
    final today = MealPlanUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: today,
      firstDate: today.subtract(const Duration(days: 365)),
      lastDate: today.add(const Duration(days: 365 * 2)),
      helpText: 'Datum für „${dish.title}“ wählen',
      cancelText: 'Abbrechen',
      confirmText: 'Einplanen',
    );
    if (picked == null || !mounted) return;
    await _addDishToDate(dish, picked);
  }

  Future<void> _setSkipSwipeDirection(SkipSwipeDirection direction) async {
    setState(() {
      _skipSwipeDirection = direction;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_skipSwipeDirectionKey, direction.name);
  }

  Future<void> _setCacheUrlImagesOffline(bool value) async {
    setState(() {
      _cacheUrlImagesOffline = value;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_cacheUrlImagesOfflineKey, value);
  }

  bool _needsOfflineImageCache(Dish dish) {
    if (dish.imageUrl.trim().isEmpty) return false;
    final localPath = dish.localImagePath;
    if (localPath != null && File(localPath).existsSync()) return false;
    return true;
  }

  int _countUncachedUrlImages() {
    return _dishes.where(_needsOfflineImageCache).length;
  }

  Future<void> _cacheDishImageInBackground(
    String dishId,
    String imageUrl,
  ) async {
    if (!_cacheUrlImagesOffline || imageUrl.trim().isEmpty) return;
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final imagesDir = Directory('${appDir.path}/images');
      final savedPath = await RecipeUrlImporter.downloadImage(
        imageUrl,
        imagesDir,
      );
      if (savedPath == null || !mounted) return;
      final index = _dishes.indexWhere((d) => d.id == dishId);
      if (index == -1) return;
      final current = _dishes[index];
      if (current.imageUrl.trim() != imageUrl.trim() ||
          (current.localImagePath != null &&
              File(current.localImagePath!).existsSync())) {
        return;
      }
      setState(() {
        _dishes[index] = current.copyWith(localImagePath: savedPath);
      });
      await _saveDishes();
    } catch (_) {
      // Keep remote imageUrl as fallback.
    }
  }

  Future<void> _cacheExistingUrlImages(
    BuildContext feedbackContext,
    VoidCallback onProgress,
  ) async {
    if (_isCachingUrlImages) return;
    final targets = _dishes.where(_needsOfflineImageCache).toList();
    if (targets.isEmpty) return;

    setState(() {
      _isCachingUrlImages = true;
    });
    onProgress();

    var downloadedCount = 0;
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final imagesDir = Directory('${appDir.path}/images');

      for (final target in targets) {
        final savedPath = await RecipeUrlImporter.downloadImage(
          target.imageUrl.trim(),
          imagesDir,
        );
        if (savedPath == null || !mounted) continue;
        final index = _dishes.indexWhere((d) => d.id == target.id);
        if (index == -1) continue;
        setState(() {
          _dishes[index] = _dishes[index].copyWith(localImagePath: savedPath);
        });
        downloadedCount++;
        onProgress();
      }

      if (downloadedCount > 0) {
        await _saveDishes();
      }
    } finally {
      if (mounted) {
        setState(() {
          _isCachingUrlImages = false;
        });
      }
      onProgress();
    }

    if (!feedbackContext.mounted) return;
    final message = downloadedCount == 0
        ? 'Keine URL-Bilder konnten heruntergeladen werden'
        : downloadedCount == targets.length
        ? '$downloadedCount ${downloadedCount == 1 ? 'Bild' : 'Bilder'} offline gespeichert'
        : '$downloadedCount von ${targets.length} Bildern offline gespeichert';
    ScaffoldMessenger.of(
      feedbackContext,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _loadDishes() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    final stored = prefs.getStringList(_storageKey);
    if (stored != null) {
      final savedDishes = stored
          .map(
            (jsonString) =>
                Dish.fromJson(jsonDecode(jsonString) as Map<String, dynamic>),
          )
          .toList();
      setState(() {
        _dishes
          ..clear()
          ..addAll(savedDishes);
        _swipeIndex = 0;
      });
    } else {
      setState(() {
        _dishes.addAll([
          Dish(
            id: '1',
            title: 'Caprese-Salat',
            description:
                'Frischer Mozzarella, Tomaten und Basilikum mit Olivenöl.',
            imageUrl: 'https://loremflickr.com/800/600/caprese-salad',
          ),
          Dish(
            id: '2',
            title: 'Pasta al Pomodoro',
            description: 'Klassische Pasta mit Tomatensauce und Parmesan.',
            imageUrl: 'https://loremflickr.com/800/600/pasta',
          ),
          Dish(
            id: '3',
            title: 'Avocado-Bowl',
            description:
                'Sättigende Bowl mit Avocado, Quinoa und knackigem Gemüse.',
            imageUrl: 'https://loremflickr.com/800/600/avocado-bowl',
          ),
        ]);
      });
      await _saveDishes();
    }
    _extractTags();
  }

  Future<void> _saveDishes() async {
    final prefs = await SharedPreferences.getInstance();
    final stringList = _dishes
        .map((dish) => jsonEncode(dish.toJson()))
        .toList();
    await prefs.setStringList(_storageKey, stringList);
  }

  @override
  void dispose() {
    _titleController.dispose();
    _tagController.dispose();
    _imageUrlController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _saveSelectedImageFile(
    String sourcePath,
    void Function(void Function()) setModalState,
  ) async {
    final appDir = await getApplicationDocumentsDirectory();
    final imagesDir = Directory('${appDir.path}/images');
    if (!await imagesDir.exists()) {
      await imagesDir.create(recursive: true);
    }

    final ext = p.extension(sourcePath).isNotEmpty
        ? p.extension(sourcePath)
        : '.jpg';
    final fileName = '${DateTime.now().microsecondsSinceEpoch}$ext';

    final savedImage = await File(
      sourcePath,
    ).copy('${imagesDir.path}/$fileName');

    if (!mounted) return;
    setModalState(() {
      _selectedImagePath = savedImage.path;
      _imageUrlController.clear();
    });
  }

  Future<void> _pickImage(
    ImageSource source,
    void Function(void Function()) setModalState,
  ) async {
    final picked = await _picker.pickImage(
      source: source,
      maxWidth: 1200,
      maxHeight: 1200,
    );

    if (picked == null) return;
    await _saveSelectedImageFile(picked.path, setModalState);
  }

  Future<void> _openDishImagePicker(
    void Function(void Function()) setModalState,
  ) async {
    if (_isScanningRecipe || _isImportingRecipeUrl) return;

    final result = await showDishImagePickerSheet(
      context,
      title: 'Bild hinzufügen',
      showScanRecipeOption: true,
    );
    if (result == null || !mounted) return;

    switch (result.action) {
      case DishImagePickerAction.file:
        if (result.filePath != null) {
          await _saveSelectedImageFile(result.filePath!, setModalState);
        }
      case DishImagePickerAction.camera:
        await _pickImage(ImageSource.camera, setModalState);
      case DishImagePickerAction.systemGallery:
        await _pickImage(ImageSource.gallery, setModalState);
      case DishImagePickerAction.scanRecipe:
        await _scanRecipeDescription(setModalState);
    }
  }

  Future<void> _scanRecipeDescription(
    void Function(void Function()) setModalState,
  ) async {
    if (_isScanningRecipe) return;

    final result = await showDishImagePickerSheet(
      context,
      title: 'Rezept scannen',
      showScanRecipeOption: false,
    );

    if (result == null || !mounted) return;

    String? imagePath;
    switch (result.action) {
      case DishImagePickerAction.file:
        imagePath = result.filePath;
      case DishImagePickerAction.camera:
        final picked = await _picker.pickImage(
          source: ImageSource.camera,
          maxWidth: 2400,
          maxHeight: 2400,
        );
        imagePath = picked?.path;
      case DishImagePickerAction.systemGallery:
        final picked = await _picker.pickImage(
          source: ImageSource.gallery,
          maxWidth: 2400,
          maxHeight: 2400,
        );
        imagePath = picked?.path;
      case DishImagePickerAction.scanRecipe:
        return;
    }

    if (imagePath == null || !mounted) return;

    setModalState(() => _isScanningRecipe = true);
    try {
      final scannedText = await RecipeOcr.recognizeFromFile(imagePath);
      if (!mounted) return;
      if (scannedText.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Kein Text auf dem Foto erkannt.')),
        );
        return;
      }

      setModalState(() {
        final updated = RecipeOcr.appendDescription(
          _descriptionController.text,
          scannedText,
        );
        _descriptionController.text = updated;
        _descriptionController.selection = TextSelection.collapsed(
          offset: updated.length,
        );
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Rezepttext zur Beschreibung hinzugefügt'),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Texterkennung fehlgeschlagen. Bitte versuche es erneut.',
          ),
        ),
      );
    } finally {
      if (mounted) {
        setModalState(() => _isScanningRecipe = false);
      }
    }
  }

  void _applyImportedRecipe(
    ImportedRecipe imported,
    void Function(void Function()) setModalState,
  ) {
    String? imageUrlToDownload;
    setModalState(() {
      if (_titleController.text.trim().isEmpty &&
          imported.title != null &&
          imported.title!.trim().isNotEmpty) {
        _titleController.text = imported.title!.trim();
      }
      if (_selectedImagePath == null &&
          _imageUrlController.text.trim().isEmpty &&
          imported.imageUrl != null &&
          imported.imageUrl!.trim().isNotEmpty) {
        imageUrlToDownload = imported.imageUrl!.trim();
        _imageUrlController.text = imageUrlToDownload!;
      }

      final updatedDescription = RecipeOcr.appendDescription(
        _descriptionController.text,
        imported.formatDescription(),
      );
      _descriptionController.text = updatedDescription;
      _descriptionController.selection = TextSelection.collapsed(
        offset: updatedDescription.length,
      );
    });

    if (imageUrlToDownload != null && _cacheUrlImagesOffline) {
      _cacheImportedImageLocally(
        imageUrlToDownload!,
        imported.sourceUrl,
        setModalState,
      );
    }
  }

  Future<void> _cacheImportedImageLocally(
    String imageUrl,
    String sourceUrl,
    void Function(void Function()) setModalState,
  ) async {
    try {
      final appDir = await getApplicationDocumentsDirectory();
      final imagesDir = Directory('${appDir.path}/images');
      final savedPath = await RecipeUrlImporter.downloadImage(
        imageUrl,
        imagesDir,
        refererUrl: sourceUrl,
      );
      if (savedPath == null || !mounted) return;
      if (_selectedImagePath == null &&
          _imageUrlController.text.trim() == imageUrl) {
        setModalState(() {
          _selectedImagePath = savedPath;
          _imageUrlController.clear();
        });
      }
    } catch (_) {
      // Keep the remote image URL as fallback if local caching fails.
    }
  }

  Future<void> _showModalErrorDialog(String title, String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  Future<void> _importRecipeFromUrl(
    void Function(void Function()) setModalState,
  ) async {
    if (_isImportingRecipeUrl || _isScanningRecipe) return;

    final controller = TextEditingController();
    final rawUrl = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        title: const Text('Rezept aus URL importieren'),
        content: SizedBox(
          width: double.maxFinite,
          child: TextField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.url,
            textInputAction: TextInputAction.done,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              hintText: 'https://...',
              labelText: 'Rezept-URL',
              alignLabelWithHint: true,
              prefixIcon: Icon(Icons.link),
              border: OutlineInputBorder(),
            ),
            onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Abbrechen'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(controller.text),
            child: const Text('Importieren'),
          ),
        ],
      ),
    );
    controller.dispose();

    if (rawUrl == null || rawUrl.trim().isEmpty || !mounted) return;

    late final Uri normalizedUri;
    try {
      normalizedUri = RecipeUrlImporter.normalizeUri(rawUrl);
    } on RecipeImportException catch (error) {
      await _showModalErrorDialog('URL-Import fehlgeschlagen', error.message);
      return;
    }

    setModalState(() => _isImportingRecipeUrl = true);
    try {
      final imported = await RecipeUrlImporter.fetchFromUrl(
        normalizedUri.toString(),
      );
      if (!mounted) return;
      _applyImportedRecipe(imported, setModalState);
    } on RecipeImportException catch (error) {
      if (!mounted) return;
      if (error.canRetryInBrowser) {
        setModalState(() => _isImportingRecipeUrl = false);
        final browserImported = await Navigator.of(context).push<ImportedRecipe>(
          MaterialPageRoute(
            builder: (_) =>
                RecipeWebViewImportPage(initialUrl: normalizedUri),
          ),
        );
        if (!mounted || browserImported == null) return;
        _applyImportedRecipe(browserImported, setModalState);
        return;
      }
      await _showModalErrorDialog('URL-Import fehlgeschlagen', error.message);
    } catch (_) {
      if (!mounted) return;
      await _showModalErrorDialog(
        'URL-Import fehlgeschlagen',
        'Rezept konnte nicht aus der URL geladen werden.',
      );
    } finally {
      if (mounted) {
        setModalState(() => _isImportingRecipeUrl = false);
      }
    }
  }

  void _prepareDishForm([Dish? dish]) {
    _editingDish = dish;
    _selectedTags.clear();
    _isEditing = dish != null;
    if (dish != null) {
      _titleController.text = dish.title;
      _imageUrlController.text = dish.localImagePath == null
          ? dish.imageUrl
          : '';
      _descriptionController.text = dish.description;
      if (dish.localImagePath != null &&
          File(dish.localImagePath!).existsSync()) {
        _selectedImagePath = dish.localImagePath;
      } else {
        _selectedImagePath = null;
      }
      _selectedTags.addAll(dish.tags);
    } else {
      _titleController.clear();
      _imageUrlController.clear();
      _descriptionController.clear();
      _selectedImagePath = null;
    }
  }

  Future<void> _showDishDialog([Dish? dish]) async {
    _prepareDishForm(dish);
    await showModalBottomSheet<void>(
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final colors = Theme.of(context).colorScheme;
            return Padding(
              padding: EdgeInsets.only(
                bottom: MediaQuery.of(context).viewInsets.bottom,
              ),
              child: ClipRRect(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(24),
                ),
                child: Material(
                  color: colors.surface,
                  child: SafeArea(
                    top: false,
                    child: SingleChildScrollView(
                      child: _buildAddDishForm(setModalState),
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    if (mounted) {
      setState(() {
        _isEditing = false;
        _editingDish = null;
        _prepareDishForm();
      });
    }
  }

  Future<void> _saveDish() async {
    if (!_formKey.currentState!.validate()) return;

    final title = _titleController.text.trim();
    final imageUrl = _selectedImagePath != null
        ? ''
        : _imageUrlController.text.trim();

    final dish = Dish(
      id: _editingDish?.id ?? DateTime.now().microsecondsSinceEpoch.toString(),
      title: title,
      description: _descriptionController.text.trim(),
      imageUrl: imageUrl,
      localImagePath: _selectedImagePath,
      tags: _selectedTags.toList(),
      isSaved: _editingDish?.isSaved ?? false,
    );

    setState(() {
      if (_isEditing && _editingDish != null) {
        final index = _dishes.indexWhere(
          (element) => element.id == _editingDish!.id,
        );
        if (index != -1) {
          _dishes[index] = dish;
        }
      } else {
        _dishes.insert(0, dish);
      }
      _selectedImagePath = null;
      _titleController.clear();
      _imageUrlController.clear();
      _descriptionController.clear();
      _swipeIndex = 0;
    });

    await _saveDishes();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _isEditing ? 'Gericht aktualisiert' : 'Gericht gespeichert',
        ),
      ),
    );
    Navigator.of(context).pop();

    _extractTags();

    if (_cacheUrlImagesOffline &&
        dish.localImagePath == null &&
        dish.imageUrl.isNotEmpty) {
      _cacheDishImageInBackground(dish.id, dish.imageUrl);
    }
  }

  Future<bool> _confirmDelete(Dish dish) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('Löschen bestätigen'),
              content: Text(
                'Soll das Gericht "${dish.title}" wirklich gelöscht werden?',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Abbrechen'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Löschen'),
                ),
              ],
            );
          },
        ) ??
        false;
  }

  Future<void> _removeDish(Dish dish) async {
    var mealPlanChanged = false;
    final updatedPlan = <String, List<String>>{};
    for (final entry in _mealPlan.entries) {
      final filtered = entry.value.where((id) => id != dish.id).toList();
      if (filtered.length != entry.value.length) {
        mealPlanChanged = true;
      }
      if (filtered.isNotEmpty) {
        updatedPlan[entry.key] = filtered;
      }
    }

    setState(() {
      _dishes.removeWhere((d) => d.id == dish.id);
      if (mealPlanChanged) {
        _mealPlan = updatedPlan;
      }
      if (!_dishes.any((d) => d.isSaved)) {
        _isSavedFilterActive = false;
      }
      if (_swipeIndex > _dishes.length) {
        _swipeIndex = _dishes.length;
      }
      _swipeIndex = _swipeIndex.clamp(
        0,
        _dishes.isEmpty ? 0 : _dishes.length - 1,
      );
    });
    await _saveDishes();
    if (mealPlanChanged) {
      await _saveMealPlan();
    }
    if (!mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Gericht gelöscht: ${dish.title}')));
  }

  Future<void> _setDishSaved(Dish dish, bool saved) async {
    final index = _dishes.indexWhere((element) => element.id == dish.id);
    if (index == -1 || _dishes[index].isSaved == saved) return;

    setState(() {
      _dishes[index] = _dishes[index].copyWith(isSaved: saved);
      if (!saved && !_dishes.any((d) => d.isSaved)) {
        _isSavedFilterActive = false;
      }
    });
    await _saveDishes();
  }

  Future<void> _confirmAndClearSavedDishes() async {
    if (!_dishes.any((d) => d.isSaved)) return;

    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (context) {
            return AlertDialog(
              title: const Text('Gespeicherte Liste leeren'),
              content: const Text(
                'Möchtest du alle gespeicherten Gerichte aus der Liste entfernen? Die eigentlichen Gerichte werden dabei nicht gelöscht.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('Abbrechen'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Leeren'),
                ),
              ],
            );
          },
        ) ??
        false;

    if (!confirmed || !mounted) return;

    setState(() {
      for (int i = 0; i < _dishes.length; i++) {
        if (_dishes[i].isSaved) {
          _dishes[i] = _dishes[i].copyWith(isSaved: false);
        }
      }
      _isSavedFilterActive = false;
    });
    await _saveDishes();
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Gespeicherte Liste geleert')),
    );
  }

  void _startDishSelection(Dish dish) {
    HapticFeedback.mediumImpact();
    setState(() {
      _selectedDishIds.add(dish.id);
    });
  }

  void _toggleDishSelection(Dish dish) {
    setState(() {
      if (_selectedDishIds.contains(dish.id)) {
        _selectedDishIds.remove(dish.id);
      } else {
        _selectedDishIds.add(dish.id);
      }
    });
  }

  void _clearDishSelection() {
    if (_selectedDishIds.isEmpty) return;
    setState(() {
      _selectedDishIds.clear();
    });
  }

  Future<void> _setSelectedDishesSaved(bool saved) async {
    if (_selectedDishIds.isEmpty) return;
    final ids = Set<String>.from(_selectedDishIds);
    var changedCount = 0;

    setState(() {
      for (int i = 0; i < _dishes.length; i++) {
        if (ids.contains(_dishes[i].id) && _dishes[i].isSaved != saved) {
          _dishes[i] = _dishes[i].copyWith(isSaved: saved);
          changedCount++;
        }
      }
      if (!saved && !_dishes.any((d) => d.isSaved)) {
        _isSavedFilterActive = false;
      }
      _selectedDishIds.clear();
    });

    if (changedCount > 0) {
      await _saveDishes();
    }
    if (!mounted) return;

    final label = saved
        ? (ids.length == 1
              ? '1 Gericht gespeichert'
              : '${ids.length} Gerichte gespeichert')
        : (ids.length == 1
              ? '1 Gericht aus Gespeichert entfernt'
              : '${ids.length} Gerichte aus Gespeichert entfernt');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(label)));
  }

  Future<void> _confirmAndDeleteSelectedDishes() async {
    if (_selectedDishIds.isEmpty) return;
    final selectedDishes = _dishes
        .where((d) => _selectedDishIds.contains(d.id))
        .toList();
    final count = selectedDishes.length;
    if (count == 0) return;

    final confirmed =
        await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(
              count == 1 ? 'Gericht löschen' : '$count Gerichte löschen',
            ),
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      count == 1
                          ? 'Möchtest du folgendes Gericht wirklich löschen?'
                          : 'Möchtest du folgende $count Gerichte wirklich löschen?',
                    ),
                    const SizedBox(height: 12),
                    ...selectedDishes.map(
                      (dish) => Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Text(
                          '• ${dish.title}',
                          style: const TextStyle(fontWeight: FontWeight.w500),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Abbrechen'),
              ),
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: const Text('Löschen'),
              ),
            ],
          ),
        ) ??
        false;

    if (!confirmed || !mounted) return;

    final ids = Set<String>.from(_selectedDishIds);
    var mealPlanChanged = false;
    final updatedPlan = <String, List<String>>{};
    for (final entry in _mealPlan.entries) {
      final filtered = entry.value.where((id) => !ids.contains(id)).toList();
      if (filtered.length != entry.value.length) {
        mealPlanChanged = true;
      }
      if (filtered.isNotEmpty) {
        updatedPlan[entry.key] = filtered;
      }
    }

    setState(() {
      _dishes.removeWhere((d) => ids.contains(d.id));
      _selectedDishIds.clear();
      if (mealPlanChanged) {
        _mealPlan = updatedPlan;
      }
      if (!_dishes.any((d) => d.isSaved)) {
        _isSavedFilterActive = false;
      }
      if (_swipeIndex > _dishes.length) {
        _swipeIndex = _dishes.length;
      }
      _swipeIndex = _swipeIndex.clamp(
        0,
        _dishes.isEmpty ? 0 : _dishes.length - 1,
      );
    });
    _extractTags();
    await _saveDishes();
    if (mealPlanChanged) {
      await _saveMealPlan();
    }
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          count == 1 ? '1 Gericht gelöscht' : '$count Gerichte gelöscht',
        ),
      ),
    );
  }

  Future<void> _showAssignTagDialogForSelectedDishes() async {
    if (_selectedDishIds.isEmpty) return;
    final selectedCount = _selectedDishIds.length;

    final tagsToAssign = await showDialog<List<String>>(
      context: context,
      builder: (_) => _AssignTagDialog(
        selectedCount: selectedCount,
        existingTags: List<String>.from(_allTags),
      ),
    );

    if (tagsToAssign == null || tagsToAssign.isEmpty || !mounted) return;

    final ids = Set<String>.from(_selectedDishIds);
    var updatedDishes = 0;

    setState(() {
      for (int i = 0; i < _dishes.length; i++) {
        if (!ids.contains(_dishes[i].id)) continue;
        final mergedTags = List<String>.from(_dishes[i].tags);
        var dishChanged = false;
        for (final tag in tagsToAssign) {
          if (!mergedTags.contains(tag)) {
            mergedTags.add(tag);
            dishChanged = true;
          }
        }
        if (dishChanged) {
          _dishes[i] = _dishes[i].copyWith(tags: mergedTags);
          updatedDishes++;
        }
      }
      _selectedDishIds.clear();
    });

    _extractTags();
    if (updatedDishes > 0) {
      await _saveDishes();
    }
    if (!mounted) return;

    final tagSummary = tagsToAssign.length == 1
        ? 'Tag „${tagsToAssign.first}“'
        : '${tagsToAssign.length} Tags';
    final dishSummary = ids.length == 1
        ? '1 Gericht'
        : '${ids.length} Gerichten';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$tagSummary zu $dishSummary zugewiesen')),
    );
  }

  Future<void> _showDishDetail(Dish dish) async {
    // Use a real DraggableScrollableSheet with ONE scroll controller.
    // A vertical swipe first resizes the sheet. Only when fully extended
    // can oversized content scroll within the same CustomScrollView.
    final result = await showModalBottomSheet<DishDetailResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      elevation: 0,
      showDragHandle: false,
      // Don't let the modal route compete for the same vertical drag.
      enableDrag: false,
      // Dismiss only by dragging the sheet down or using Android Back.
      isDismissible: false,
      builder: (_) => DishDetailSheet(
        dish: dish,
        onConfirmDelete: _confirmDelete,
        onDelete: _removeDish,
        onToggleSaved: _setDishSaved,
        onScheduleDish: _scheduleDishWithPicker,
      ),
    );

    if (!mounted) return;
    if (result == DishDetailResult.edit) {
      final currentDish = _dishes.firstWhere(
        (d) => d.id == dish.id,
        orElse: () => dish,
      );
      await _showDishDialog(currentDish);
    }
  }

  bool _isRejectAnimationRunning = false;

  void _rejectSwipe({bool animate = false}) {
    if (!_hasMoreCards || _isRejectAnimationRunning) return;

    if (animate) {
      _isRejectAnimationRunning = true;
      setState(() {
        _swipeVerticalOffset = -MediaQuery.of(context).size.height;
        _swipeHorizontalOffset = 0.0;
        _isRejecting = true;
        _isAnimatingHorizontal = false;
      });
      Future.delayed(const Duration(milliseconds: 240), () {
        if (!mounted) return;
        setState(() {
          _swipeIndex = (_swipeIndex + 1).clamp(0, _dishes.length);
          _isSwipeCardFlipped = false;
          _swipeVerticalOffset = 0.0;
          _swipeHorizontalOffset = 0.0;
          _isRejecting = false;
          _isAnimatingHorizontal = false;
          _isRejectAnimationRunning = false;
        });
      });
      return;
    }

    setState(() {
      _swipeIndex = (_swipeIndex + 1).clamp(0, _dishes.length);
      _isSwipeCardFlipped = false;
      _swipeVerticalOffset = 0.0;
      _swipeHorizontalOffset = 0.0;
      _isRejecting = false;
      _isAnimatingHorizontal = false;
    });
  }

  void _saveSwipe(Dish dish) {
    if (!_hasMoreCards || _isRejectAnimationRunning) return;

    _isRejectAnimationRunning = true;
    _setDishSaved(dish, true);
    setState(() {
      _swipeHorizontalOffset = MediaQuery.of(context).size.width * 1.25;
      _swipeVerticalOffset = 0.0;
      _isAnimatingHorizontal = true;
      _isRejecting = false;
    });
    Future.delayed(const Duration(milliseconds: 240), () {
      if (!mounted) return;
      setState(() {
        _swipeIndex = (_swipeIndex + 1).clamp(0, _dishes.length);
        _isSwipeCardFlipped = false;
        _swipeVerticalOffset = 0.0;
        _swipeHorizontalOffset = 0.0;
        _isRejecting = false;
        _isAnimatingHorizontal = false;
        _isRejectAnimationRunning = false;
      });
    });
  }

  void _skipLeftSwipe() {
    if (!_hasMoreCards || _isRejectAnimationRunning) return;

    _isRejectAnimationRunning = true;
    setState(() {
      _swipeHorizontalOffset = -MediaQuery.of(context).size.width * 1.25;
      _swipeVerticalOffset = 0.0;
      _isAnimatingHorizontal = true;
      _isRejecting = false;
    });
    Future.delayed(const Duration(milliseconds: 240), () {
      if (!mounted) return;
      setState(() {
        _swipeIndex = (_swipeIndex + 1).clamp(0, _dishes.length);
        _isSwipeCardFlipped = false;
        _swipeVerticalOffset = 0.0;
        _swipeHorizontalOffset = 0.0;
        _isRejecting = false;
        _isAnimatingHorizontal = false;
        _isRejectAnimationRunning = false;
      });
    });
  }

  Future<void> _resetSwipeStack() async {
    setState(() {
      _swipeIndex = 0;
      _isSwipeCardFlipped = false;
      _swipeVerticalOffset = 0;
      _swipeHorizontalOffset = 0;
      _isRejecting = false;
      _isAnimatingHorizontal = false;
    });
  }

  void _extractTags() {
    final tags = <String>{};
    for (final dish in _dishes) {
      tags.addAll(dish.tags);
    }

    setState(() {
      _allTags
        ..clear()
        ..addAll(tags.toList()..sort());
      _activeTags.removeWhere((tag) => !tags.contains(tag));
      _excludedTags.removeWhere((tag) => !tags.contains(tag));
    });
  }

  Future<void> _showAddTagDialog(
    void Function(void Function()) setModalState,
  ) async {
    final controller = TextEditingController();

    final result = await showDialog<String>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Neuer Tag'),
          content: TextField(
            controller: controller,
            autofocus: true,
            decoration: const InputDecoration(hintText: 'Tag eingeben...'),
            onSubmitted: (value) {
              Navigator.pop(context, value);
            },
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Abbrechen'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(context, controller.text);
              },
              child: const Text('Hinzufügen'),
            ),
          ],
        );
      },
    );

    if (result == null) return;

    final tag = result.trim();
    if (tag.isEmpty) return;

    setModalState(() {
      if (!_allTags.contains(tag)) {
        _allTags.add(tag);
      }
      _selectedTags.add(tag);
    });
  }

  Future<bool> _confirmDeleteTag(String tag) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text('"$tag" löschen'),
            content: Text('Möchtest du den Tag "$tag" wirklich löschen?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Abbrechen'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Löschen'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Widget _buildAddDishForm(void Function(void Function()) setModalState) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final hasImage =
        _selectedImagePath != null ||
        _imageUrlController.text.trim().isNotEmpty;
    final fieldFillColor = isDark
        ? const Color(0xFF222230)
        : const Color(0xFFF6F7F9);
    final fieldBorderColor = isDark
        ? const Color(0xFF3A3A4A)
        : const Color(0xFFDADEE4);
    final mutedLabelColor = isDark
        ? const Color(0xFFA8A8B8)
        : const Color(0xFF666B73);

    InputDecoration buildFieldDecoration({
      required String labelText,
      bool alignLabelWithHint = false,
      EdgeInsetsGeometry? contentPadding,
    }) {
      return InputDecoration(
        labelText: labelText,
        alignLabelWithHint: alignLabelWithHint,
        filled: true,
        fillColor: fieldFillColor,
        contentPadding:
            contentPadding ??
            const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: fieldBorderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: fieldBorderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: colors.primary, width: 1.8),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Form(
        key: _formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 6),
                child: Container(
                  height: 4,
                  width: 44,
                  decoration: BoxDecoration(
                    color: colors.onSurfaceVariant.withAlpha(120),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
            Row(
              children: [
                Expanded(
                  child: Text(
                    _isEditing ? 'Gericht bearbeiten' : 'Neues Gericht',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Schließen',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            Divider(
              height: 16,
              color: isDark ? const Color(0xFF343444) : const Color(0xFFE6E9EE),
            ),
            const SizedBox(height: 8),
            if (hasImage) ...[
              Stack(
                children: [
                  GestureDetector(
                    onTap: () => _openDishImagePicker(setModalState),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child:
                          _selectedImagePath != null &&
                              File(_selectedImagePath!).existsSync()
                          ? Image.file(
                              File(_selectedImagePath!),
                              height: 190,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            )
                          : Image.network(
                              _imageUrlController.text.trim(),
                              headers: RecipeUrlImporter.imageRequestHeaders,
                              height: 190,
                              width: double.infinity,
                              fit: BoxFit.cover,
                              errorBuilder: (context, error, stackTrace) =>
                                  Container(
                                    height: 190,
                                    width: double.infinity,
                                    color: fieldFillColor,
                                    child: const Center(
                                      child: Icon(
                                        Icons.broken_image_outlined,
                                        size: 48,
                                      ),
                                    ),
                                  ),
                            ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.55),
                      shape: const CircleBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: IconButton(
                        tooltip: 'Bild entfernen',
                        visualDensity: VisualDensity.compact,
                        onPressed: () {
                          setModalState(() {
                            _selectedImagePath = null;
                            _imageUrlController.clear();
                          });
                        },
                        icon: const Icon(
                          Icons.close,
                          size: 18,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
            ],
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextFormField(
                    controller: _titleController,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: buildFieldDecoration(labelText: 'Titel'),
                    validator: (value) {
                      if (value == null || value.trim().isEmpty) {
                        return 'Bitte gib einen Titel ein.';
                      }
                      return null;
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Tooltip(
                  message: 'Bild hinzufügen',
                  child: Material(
                    color: hasImage
                        ? colors.primary.withValues(alpha: isDark ? 0.28 : 0.16)
                        : fieldFillColor,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: hasImage
                            ? colors.primary.withValues(alpha: 0.55)
                            : fieldBorderColor,
                      ),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: _isScanningRecipe || _isImportingRecipeUrl
                          ? null
                          : () => _openDishImagePicker(setModalState),
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: _isScanningRecipe
                            ? const Padding(
                                padding: EdgeInsets.all(14),
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                ),
                              )
                            : Icon(
                                Icons.image_outlined,
                                size: 24,
                                color: hasImage
                                    ? colors.primary
                                    : (isDark
                                          ? const Color(0xFFD8D8E4)
                                          : const Color(0xFF424242)),
                              ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'Tags',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: mutedLabelColor,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ..._allTags.map((tag) {
                  final isSelected = _selectedTags.contains(tag);

                  return GestureDetector(
                    onLongPress: () async {
                      final confirm = await _confirmDeleteTag(tag);
                      if (!confirm) return;

                      setModalState(() {
                        _allTags.remove(tag);
                        _selectedTags.remove(tag);
                      });
                    },
                    child: FilterChip(
                      label: Text(tag),
                      selected: isSelected,
                      showCheckmark: false,
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      onSelected: (selected) {
                        setModalState(() {
                          if (selected) {
                            _selectedTags.add(tag);
                          } else {
                            _selectedTags.remove(tag);
                          }
                        });
                      },
                    ),
                  );
                }),
                ActionChip(
                  avatar: Icon(Icons.add, size: 16, color: colors.primary),
                  label: Text(
                    'Tag',
                    style: TextStyle(
                      color: colors.primary,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                  side: BorderSide(
                    color: colors.primary.withValues(alpha: 0.4),
                  ),
                  backgroundColor: colors.primary.withValues(
                    alpha: isDark ? 0.14 : 0.08,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20),
                  ),
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onPressed: () => _showAddTagDialog(setModalState),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Stack(
              children: [
                TextFormField(
                  controller: _descriptionController,
                  decoration: buildFieldDecoration(
                    labelText: 'Beschreibung (optional)',
                    alignLabelWithHint: true,
                    contentPadding: const EdgeInsets.fromLTRB(14, 14, 52, 14),
                  ),
                  minLines: 4,
                  maxLines: 10,
                ),
                Positioned(
                  top: 6,
                  right: 6,
                  child: PopupMenuButton<_DescriptionImportAction>(
                    tooltip: 'Rezept importieren',
                    enabled: !_isScanningRecipe && !_isImportingRecipeUrl,
                    onSelected: (action) {
                      switch (action) {
                        case _DescriptionImportAction.scanRecipe:
                          _scanRecipeDescription(setModalState);
                        case _DescriptionImportAction.importFromUrl:
                          _importRecipeFromUrl(setModalState);
                      }
                    },
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(
                        color: isDark ? AppTheme.grey600 : AppTheme.grey200,
                        width: 1,
                      ),
                    ),
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: _DescriptionImportAction.scanRecipe,
                        child: Row(
                          children: [
                            Icon(
                              Icons.document_scanner_outlined,
                              color: colors.primary,
                            ),
                            const SizedBox(width: 12),
                            const Text('Rezept scannen (Foto)'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: _DescriptionImportAction.importFromUrl,
                        child: Row(
                          children: [
                            Icon(Icons.link, color: colors.primary),
                            const SizedBox(width: 12),
                            const Text('Aus URL importieren'),
                          ],
                        ),
                      ),
                    ],
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: isDark
                            ? const Color(0xFF2E2E3D)
                            : const Color(0xFFE7EAEF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: (_isScanningRecipe || _isImportingRecipeUrl)
                          ? const Padding(
                              padding: EdgeInsets.all(9),
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Icon(
                              Icons.post_add,
                              size: 20,
                              color: isDark
                                  ? const Color(0xFFD8D8E4)
                                  : const Color(0xFF424242),
                            ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            SizedBox(
              height: 52,
              child: FilledButton.icon(
                onPressed: _saveDish,
                style: FilledButton.styleFrom(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                icon: const Icon(Icons.check),
                label: Text(
                  _isEditing ? 'Änderungen speichern' : 'Gericht speichern',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomBar() {
    final isLight = Theme.of(context).brightness == Brightness.light;

    return SizedBox(
      height: 100,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            decoration: BoxDecoration(
              border: Border(
                top: BorderSide(color: Colors.grey.withAlpha(80), width: 0.5),
              ),
            ),
            child: NavigationBar(
              backgroundColor: isLight
                  ? Colors.white
                  // : const Color.fromARGB(255, 50, 50, 60),
                  : Colors.transparent,
              indicatorColor: isOnSwipePage
                  ? Colors.transparent
                  : (isLight
                        ? Color.fromARGB(255, 0, 255, 8).withAlpha(70)
                        : Color.fromARGB(40, 100, 255, 0)),
              onDestinationSelected: (int index) {
                setState(() {
                  _selectedIndex = index == 1 ? 2 : 0;
                  if (_selectedIndex != 0) {
                    _isDishSearchVisible = false;
                    _selectedDishIds.clear();
                  }
                });
              },
              destinations: [
                NavigationDestination(
                  icon: Icon(Icons.list),
                  selectedIcon: Icon(
                    Icons.list,
                    color: isLight
                        ? Theme.of(context).colorScheme.primary.withGreen(100)
                        : Colors.white,
                  ),
                  label: 'Gerichte',
                ),
                NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  selectedIcon: Icon(
                    Icons.calendar_month,
                    color: isLight
                        ? Theme.of(context).colorScheme.primary.withGreen(100)
                        : Colors.white,
                  ),
                  label: 'Planer',
                ),
              ],
              selectedIndex: _selectedIndex == 2 ? 1 : 0,
            ),
          ),
          Stack(
            clipBehavior: Clip.none,
            children: [
              Positioned(
                top: -35,
                left: 0,
                right: 0,
                child: Center(
                  child: Container(
                    width: 85,
                    height: 85,
                    decoration: BoxDecoration(
                      color: isLight
                          ? Colors.white
                          : Theme.of(context).colorScheme.surface,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: -24,
                left: 0,
                right: 0,
                child: Center(
                  child: GestureDetector(
                    onTap: () {
                      if (_selectedIndex == 1) {
                        // 🔥 schon auf Swipe → reset
                        _resetSwipeStack();
                      } else {
                        // 🔄 wechseln zur Swipe-Seite
                        setState(() {
                          _selectedIndex = 1;
                          _isDishSearchVisible = false;
                          _selectedDishIds.clear();
                        });
                      }
                    },
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: BoxDecoration(
                        // color: Theme.of(context).colorScheme.primary,
                        border: Border.all(
                          color: !isOnSwipePage
                              ? Colors.grey.withAlpha(80)
                              : Colors.transparent,
                        ),
                        color: !isOnSwipePage
                            ? (isLight
                                  ? Colors.white
                                  : Theme.of(context).colorScheme.surface)
                            : (isLight
                                  ? Theme.of(context).colorScheme.primary
                                  // ? Color.fromARGB(255, 185, 255, 187)
                                  : Color.fromARGB(40, 100, 255, 0)),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isOnSwipePage
                            ? Icons.swipe_vertical
                            : Icons.swipe_vertical_outlined,
                        size: 28,
                        color: !isOnSwipePage
                            ? (isLight ? Colors.black : Colors.white)
                            : Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  List<Dish> _orderedDishesForSwipe() {
    if (_swipeOrder.isEmpty) return _dishes;
    final byId = {for (final dish in _dishes) dish.id: dish};
    final ordered = <Dish>[];
    final seen = <String>{};
    for (final id in _swipeOrder) {
      final dish = byId[id];
      if (dish != null && seen.add(id)) {
        ordered.add(dish);
      }
    }
    for (final dish in _dishes) {
      if (seen.add(dish.id)) {
        ordered.add(dish);
      }
    }
    return ordered;
  }

  void _shuffleSwipeDishes(List<Dish> currentFiltered) {
    if (_dishes.length < 2) return;
    final currentTopId =
        currentFiltered.isNotEmpty && _swipeIndex < currentFiltered.length
        ? currentFiltered[_swipeIndex].id
        : null;
    final ids = _dishes.map((d) => d.id).toList();
    final filteredIds = currentFiltered.map((d) => d.id).toSet();

    for (var attempt = 0; attempt < 5; attempt++) {
      ids.shuffle();
      final nextFirst = ids.firstWhere(
        (id) => filteredIds.contains(id),
        orElse: () => ids.first,
      );
      if (currentTopId == null || nextFirst != currentTopId) {
        break;
      }
    }

    setState(() {
      _swipeOrder
        ..clear()
        ..addAll(ids);
      _swipeIndex = 0;
      _isSwipeCardFlipped = false;
      _swipeVerticalOffset = 0;
      _swipeHorizontalOffset = 0;
      _isRejecting = false;
      _isAnimatingHorizontal = false;
    });

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Stapel durchgemischt')));
  }

  void _toggleTagFilter(String tag, {bool resetSwipeIndex = false}) {
    setState(() {
      if (resetSwipeIndex) {
        _swipeIndex = 0;
      }

      if (tag == '__clear__') {
        _activeTags.clear();
        _excludedTags.clear();
        return;
      }

      if (_activeTags.contains(tag)) {
        _activeTags.remove(tag);
        _excludedTags.add(tag);
      } else if (_excludedTags.contains(tag)) {
        _excludedTags.remove(tag);
      } else {
        _activeTags.add(tag);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final swipeSource = _orderedDishesForSwipe();
    final filteredDishes = (_activeTags.isEmpty && _excludedTags.isEmpty)
        ? swipeSource
        : swipeSource.where((dish) {
            return TagFilterUtils.matchesDish(
              dish,
              includedTags: _activeTags,
              excludedTags: _excludedTags,
            );
          }).toList();
    final savedCount = _dishes.where((dish) => dish.isSaved).length;

    final pages = <Widget>[
      DishesPage(
        dishes: _dishes,
        isSearchVisible: _isDishSearchVisible,
        searchQuery: _dishSearchQuery,
        onTap: _showDishDetail,
        onDelete: _removeDish,
        onEdit: _showDishDialog,
        onConfirmDelete: _confirmDelete,
        onAdd: () => _showDishDialog(),
        allTags: _allTags,
        activeTags: _activeTags,
        excludedTags: _excludedTags,
        isSavedFilterActive: _isSavedFilterActive,
        onClearSavedDishes: _confirmAndClearSavedDishes,
        selectedDishIds: _selectedDishIds,
        onDishLongPress: _startDishSelection,
        onDishSelectionToggle: _toggleDishSelection,
        onSearchChanged: (value) {
          setState(() {
            _dishSearchQuery = value;
          });
        },
        onSearchCleared: () {
          setState(() {
            _dishSearchQuery = '';
          });
        },
        onTagToggled: _toggleTagFilter,
      ),
      SwipePage(
        dishes: filteredDishes, // 👈 wie oben
        allTags: _allTags,
        activeTags: _activeTags,
        excludedTags: _excludedTags,
        onTagToggled: (tag) => _toggleTagFilter(tag, resetSwipeIndex: true),
        swipeIndex: _swipeIndex,
        isSwipeCardFlipped: _isSwipeCardFlipped,
        swipeVerticalOffset: _swipeVerticalOffset,
        swipeHorizontalOffset: _swipeHorizontalOffset,
        isRejecting: _isRejecting,
        isAnimatingHorizontal: _isAnimatingHorizontal,
        skipSwipeDirection: _skipSwipeDirection,
        onReset: _resetSwipeStack,
        onRejectSwipe: _rejectSwipe,
        onSaveSwipe: _saveSwipe,
        onSkipLeftSwipe: _skipLeftSwipe,
        onScheduleDish: _scheduleDishWithPicker,
        onPreviousDish: () {
          setState(() {
            if (_swipeIndex > 0) {
              _swipeIndex--;
              _isSwipeCardFlipped = false;
              _swipeVerticalOffset = 0;
              _swipeHorizontalOffset = 0;
              _isRejecting = false;
              _isAnimatingHorizontal = false;
            } else {
              _swipeVerticalOffset = 0;
              _isRejecting = false;
            }
          });
        },
        onFlipCard: () {
          setState(() {
            _isSwipeCardFlipped = !_isSwipeCardFlipped;
          });
        },
        onVerticalDragUpdate: (delta) {
          if (_isRejectAnimationRunning) return;
          setState(() {
            final next = _swipeVerticalOffset + delta;
            _swipeVerticalOffset = _skipSwipeDirection.allowsUp
                ? next
                : next.clamp(0.0, 220.0);
          });
        },
        onVerticalDragEnd: (details) {
          if (_isRejectAnimationRunning) return;
          setState(() {
            _swipeVerticalOffset = 0;
            _isRejecting = false;
          });
        },
        onVerticalDragCancel: () {
          if (_isRejectAnimationRunning) return;
          setState(() {
            _swipeVerticalOffset = 0;
            _isRejecting = false;
          });
        },
        onHorizontalDragUpdate: (delta) {
          if (_isRejectAnimationRunning) return;
          setState(() {
            final next = _swipeHorizontalOffset + delta;
            _swipeHorizontalOffset = _skipSwipeDirection.allowsLeft
                ? next
                : next.clamp(0.0, 240.0);
          });
        },
        onHorizontalDragEnd: (details) {
          if (_isRejectAnimationRunning) return;
          setState(() {
            _swipeHorizontalOffset = 0;
            _isAnimatingHorizontal = false;
          });
        },
        onHorizontalDragCancel: () {
          if (_isRejectAnimationRunning) return;
          setState(() {
            _swipeHorizontalOffset = 0;
            _isAnimatingHorizontal = false;
          });
        },
      ),
      PlannerPage(
        dishes: _dishes,
        mealPlan: _mealPlan,
        onAddDishToDate: _addDishToDate,
        onRemoveDishFromDate: _removeDishFromDate,
        onOpenDishDetail: _showDishDetail,
      ),
    ];

    final titles = ['Gerichte', 'Swipen', 'Planer'];

    final isSelectionMode = _selectedIndex == 0 && _selectedDishIds.isNotEmpty;
    final selectedDishes = isSelectionMode
        ? _dishes.where((d) => _selectedDishIds.contains(d.id)).toList()
        : const <Dish>[];
    final allSelectedSaved =
        selectedDishes.isNotEmpty && selectedDishes.every((d) => d.isSaved);
    final shouldInterceptBack =
        isSelectionMode || (_selectedIndex == 0 && _isSavedFilterActive);

    return PopScope(
      canPop: !shouldInterceptBack,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (isSelectionMode) {
          _clearDishSelection();
        } else if (_selectedIndex == 0 && _isSavedFilterActive) {
          setState(() {
            _isSavedFilterActive = false;
          });
        }
      },
      child: Scaffold(
        appBar: AppBar(
          leading: isSelectionMode
              ? IconButton(
                  tooltip: 'Auswahl aufheben',
                  icon: const Icon(Icons.close),
                  onPressed: _clearDishSelection,
                )
              : null,
          title: Text(
            isSelectionMode
                ? '${_selectedDishIds.length} ausgewählt'
                : titles[_selectedIndex],
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: isSelectionMode ? 20 : 24,
            ),
          ),
          surfaceTintColor: Theme.of(context).brightness == Brightness.light
              ? const Color.fromARGB(255, 210, 214, 211)
              : const Color.fromARGB(255, 50, 50, 60),
          centerTitle: false,
          actions: isSelectionMode
              ? [
                  IconButton(
                    tooltip: 'Tag zuweisen',
                    icon: const Icon(Icons.label_outline),
                    onPressed: _showAssignTagDialogForSelectedDishes,
                  ),
                  IconButton(
                    tooltip: allSelectedSaved
                        ? 'Aus Gespeichert entfernen'
                        : 'Speichern',
                    icon: Icon(
                      allSelectedSaved
                          ? Icons.bookmark_remove_outlined
                          : Icons.bookmark_add_outlined,
                    ),
                    onPressed: () =>
                        _setSelectedDishesSaved(!allSelectedSaved),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: IconButton(
                      tooltip: 'Löschen',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: _confirmAndDeleteSelectedDishes,
                    ),
                  ),
                ]
              : _selectedIndex == 0
              ? [
                  IconButton(
                    tooltip: _isSavedFilterActive
                        ? 'Alle Gerichte anzeigen'
                        : 'Gespeicherte Gerichte ($savedCount)',
                    onPressed: savedCount > 0
                        ? () {
                            setState(() {
                              _isSavedFilterActive = !_isSavedFilterActive;
                            });
                          }
                        : null,
                    icon: Badge.count(
                      count: savedCount,
                      isLabelVisible: savedCount > 0,
                      backgroundColor: Theme.of(context).colorScheme.primary,
                      textColor: Theme.of(context).colorScheme.onPrimary,
                      child: Icon(
                        _isSavedFilterActive
                            ? Icons.bookmark
                            : Icons.bookmark_border,
                        color: _isSavedFilterActive
                            ? Theme.of(context).colorScheme.primary
                            : null,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: IconButton(
                      tooltip: _isDishSearchVisible
                          ? 'Suche schließen'
                          : 'Suchen',
                      icon: Icon(
                        _isDishSearchVisible ? Icons.close : Icons.search,
                      ),
                      onPressed: () {
                        setState(() {
                          if (_isDishSearchVisible) {
                            _dishSearchQuery = '';
                          }
                          _isDishSearchVisible = !_isDishSearchVisible;
                        });
                      },
                    ),
                  ),
                ]
              : [
                  if (_selectedIndex == 1)
                    IconButton(
                      tooltip: 'Stapel durchmischen',
                      icon: const Icon(Icons.shuffle),
                      onPressed: filteredDishes.length > 1
                          ? () => _shuffleSwipeDishes(filteredDishes)
                          : null,
                    ),
                  Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: IconButton(
                      tooltip: 'Einstellungen',
                      icon: const Icon(Icons.settings_outlined),
                      onPressed: _openSettings,
                    ),
                  ),
                ],
          flexibleSpace: isSelectionMode
              ? null
              : Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: () => setState(() => _selectedIndex = 0),
                        splashColor: Colors.white24,
                        highlightColor: Colors.transparent,
                        child: Container(color: Colors.transparent),
                      ),
                    ),
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _selectedIndex = 2;
                            _isDishSearchVisible = false;
                            _selectedDishIds.clear();
                          });
                        },
                        splashColor: Colors.white24,
                        highlightColor: Colors.transparent,
                        child: Container(color: Colors.transparent),
                      ),
                    ),
                  ],
                ),
        ),
        body: IndexedStack(index: _selectedIndex, children: pages),
        bottomNavigationBar: _buildBottomBar(),
      ),
    );
  }
}

class _AssignTagDialog extends StatefulWidget {
  const _AssignTagDialog({
    required this.selectedCount,
    required this.existingTags,
  });

  final int selectedCount;
  final List<String> existingTags;

  @override
  State<_AssignTagDialog> createState() => _AssignTagDialogState();
}

class _AssignTagDialogState extends State<_AssignTagDialog> {
  final TextEditingController _controller = TextEditingController();
  final Set<String> _chosenTags = {};
  final List<String> _customTags = [];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _addTypedTag() {
    final value = _controller.text.trim();
    if (value.isEmpty) return;
    setState(() {
      if (!widget.existingTags.contains(value) &&
          !_customTags.contains(value)) {
        _customTags.add(value);
      }
      _chosenTags.add(value);
      _controller.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final availableTags = [...widget.existingTags, ..._customTags];
    final pendingTyped = _controller.text.trim();
    final canSubmit = _chosenTags.isNotEmpty || pendingTyped.isNotEmpty;

    return AlertDialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      title: Text(
        widget.selectedCount == 1
            ? 'Tag zuweisen (1 Gericht)'
            : 'Tag zuweisen (${widget.selectedCount} Gerichte)',
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                controller: _controller,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  labelText: 'Neuer Tag',
                  hintText: 'z. B. Schnell, Vegetarisch',
                  prefixIcon: const Icon(Icons.new_label_outlined),
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    tooltip: 'Tag hinzufügen',
                    icon: const Icon(Icons.add),
                    onPressed: _addTypedTag,
                  ),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _addTypedTag(),
              ),
              if (availableTags.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(
                  'Bekannte Tags',
                  style: Theme.of(context).textTheme.labelLarge,
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: availableTags.map((tag) {
                    final isSelected = _chosenTags.contains(tag);
                    return FilterChip(
                      label: Text(tag),
                      selected: isSelected,
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            _chosenTags.add(tag);
                          } else {
                            _chosenTags.remove(tag);
                          }
                        });
                      },
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Abbrechen'),
        ),
        FilledButton(
          onPressed: canSubmit
              ? () {
                  final result = <String>{..._chosenTags};
                  final typed = _controller.text.trim();
                  if (typed.isNotEmpty) {
                    result.add(typed);
                  }
                  Navigator.of(context).pop(result.toList());
                }
              : null,
          child: const Text('Zuweisen'),
        ),
      ],
    );
  }
}
