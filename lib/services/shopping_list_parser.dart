import 'package:what2eat/models/dish.dart';

class ShoppingListItem {
  const ShoppingListItem({
    required this.key,
    required this.displayText,
    required this.dishTitles,
  });

  /// Stable identifier used to persist checked state per week.
  final String key;

  /// Human-readable ingredient text (with combined quantity if merged).
  final String displayText;

  /// Titles of planned dishes that require this ingredient.
  final List<String> dishTitles;
}

class ShoppingListResult {
  const ShoppingListResult({
    required this.items,
    required this.dishesWithoutIngredients,
  });

  final List<ShoppingListItem> items;
  final List<String> dishesWithoutIngredients;
}

class _ParsedQuantity {
  const _ParsedQuantity({
    required this.amount,
    required this.unit,
    required this.name,
  });

  final double amount;
  final String unit;
  final String name;
}

class ShoppingListParser {
  static final RegExp _bulletPrefixRegex = RegExp(
    r'^\s*(?:[-*•·–—]\s+|\[[ xX]\]\s+)+',
  );
  static final RegExp _numberedStepRegex = RegExp(r'^\s*\d+\.\s+\S');
  static final RegExp _markdownHeadingRegex = RegExp(r'^\s*(#{1,6})\s+(.*)$');
  static final RegExp _urlSourceRegex = RegExp(
    r'^\s*(?:quelle|source)\s*:\s*https?://',
    caseSensitive: false,
  );
  static final RegExp _quantityRegex = RegExp(
    r'^(\d+(?:[.,]\d+)?|\d+\s*/\s*\d+)\s*'
    r'(kg|g|mg|ml|l|cl|dl|el|tl|prise|prisen|stück|stk\.?|st\.?|dose|dosen|packung|packungen|pck\.?|päckchen|bund|zehe|zehen|scheibe|scheiben|tasse|tassen|becher|glas|gläser|handvoll)?'
    r'(?:\s+|$)(.+)$',
    caseSensitive: false,
  );

  static const Set<String> _ingredientHeadingKeywords = {
    'zutaten',
    'zutatenliste',
    'ingredients',
    'einkaufsliste',
  };

  static const Set<String> _stopHeadingKeywords = {
    'zubereitung',
    'anleitung',
    'schritte',
    'instructions',
    'directions',
    'steps',
    'method',
    'preparation',
    'tipps',
    'tipp',
    'hinweise',
    'hinweis',
    'notizen',
    'notes',
    'quelle',
    'source',
    'nährwerte',
    'nutrition',
  };

  /// Extracts raw ingredient lines from a dish's description.
  ///
  /// Supports:
  /// - Explicit ingredient sections (`*Zutaten*`, `# Zutaten`, `## Zutaten`,
  ///   `Zutaten:`, `Ingredients:`, etc.) until a preparation/notes section starts.
  /// - Fallback for descriptions that consist of bullet lists without headings.
  static List<String> extractIngredients(String description) {
    final lines = description.replaceAll('\r\n', '\n').split('\n');
    final extracted = <String>[];

    var inIngredientsSection = false;
    var foundExplicitSection = false;
    int? ingredientHeadingLevel;

    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) continue;
      if (_urlSourceRegex.hasMatch(trimmed)) {
        if (inIngredientsSection) break;
        continue;
      }

      final headingInfo = _parseHeading(trimmed);
      if (headingInfo != null) {
        final normalizedHeading = headingInfo.$1;
        final headingLevel = headingInfo.$2;

        if (_matchesKeyword(normalizedHeading, _ingredientHeadingKeywords)) {
          inIngredientsSection = true;
          foundExplicitSection = true;
          ingredientHeadingLevel = headingLevel;
          continue;
        }

        if (inIngredientsSection) {
          if (_matchesKeyword(normalizedHeading, _stopHeadingKeywords)) {
            inIngredientsSection = false;
            continue;
          }
          // Keep reading sub-headings like "Für die Soße:" or deeper markdown levels
          final isSubHeading =
              (ingredientHeadingLevel != null &&
                  headingLevel != null &&
                  headingLevel > ingredientHeadingLevel) ||
              normalizedHeading.startsWith('für ') ||
              normalizedHeading.startsWith('for ');
          if (isSubHeading) {
            continue;
          }
          inIngredientsSection = false;
          continue;
        }
        continue;
      }

      if (!inIngredientsSection) continue;

      // Stop if numbered preparation steps begin inside the section
      if (_numberedStepRegex.hasMatch(trimmed)) {
        inIngredientsSection = false;
        continue;
      }

      final cleaned = _cleanIngredientLine(trimmed);
      if (cleaned.isNotEmpty) {
        extracted.add(cleaned);
      }
    }

    if (foundExplicitSection) {
      return extracted;
    }

    // Fallback: if no explicit Zutaten heading exists, collect bullet lines
    // unless a stop heading (e.g. Zubereitung) is present before them.
    final fallbackBullets = <String>[];
    var inStopSection = false;
    for (final rawLine in lines) {
      final trimmed = rawLine.trim();
      if (trimmed.isEmpty) continue;
      if (_urlSourceRegex.hasMatch(trimmed)) continue;

      final headingInfo = _parseHeading(trimmed);
      if (headingInfo != null &&
          _matchesKeyword(headingInfo.$1, _stopHeadingKeywords)) {
        inStopSection = true;
        continue;
      }
      if (inStopSection) continue;

      if (_bulletPrefixRegex.hasMatch(trimmed)) {
        final cleaned = _cleanIngredientLine(trimmed);
        if (cleaned.isNotEmpty) {
          fallbackBullets.add(cleaned);
        }
      }
    }

    return fallbackBullets;
  }

  /// Builds a combined, deduplicated shopping list for all [plannedDishes].
  static ShoppingListResult buildShoppingList(List<Dish> plannedDishes) {
    final dishesWithoutIngredients = <String>[];
    final seenMissingDishTitles = <String>{};

    // Preserve insertion order while aggregating matching items.
    final aggregated = <String, _AggregatedEntry>{};

    for (final dish in plannedDishes) {
      final ingredients = extractIngredients(dish.description);
      if (ingredients.isEmpty) {
        if (seenMissingDishTitles.add(dish.title)) {
          dishesWithoutIngredients.add(dish.title);
        }
        continue;
      }

      for (final rawIngredient in ingredients) {
        final parsedQty = _parseQuantity(rawIngredient);
        if (parsedQty != null) {
          final normalizedUnit = _normalizeUnit(parsedQty.unit);
          final normalizedName = _normalizeName(parsedQty.name);
          final mergeKey = 'qty|$normalizedUnit|$normalizedName';
          final existing = aggregated[mergeKey];
          if (existing != null) {
            existing.amount = (existing.amount ?? 0) + parsedQty.amount;
            if (!existing.dishTitles.contains(dish.title)) {
              existing.dishTitles.add(dish.title);
            }
          } else {
            aggregated[mergeKey] = _AggregatedEntry(
              key: mergeKey,
              amount: parsedQty.amount,
              displayUnit: parsedQty.unit,
              displayName: parsedQty.name,
              fallbackText: rawIngredient,
              dishTitles: [dish.title],
            );
          }
        } else {
          final normalized = _normalizeName(rawIngredient);
          final mergeKey = 'txt|$normalized';
          final existing = aggregated[mergeKey];
          if (existing != null) {
            existing.occurrences += 1;
            if (!existing.dishTitles.contains(dish.title)) {
              existing.dishTitles.add(dish.title);
            }
          } else {
            aggregated[mergeKey] = _AggregatedEntry(
              key: mergeKey,
              fallbackText: rawIngredient,
              dishTitles: [dish.title],
            );
          }
        }
      }
    }

    final items = aggregated.values.map((entry) {
      return ShoppingListItem(
        key: entry.key,
        displayText: entry.formatDisplayText(),
        dishTitles: List<String>.unmodifiable(entry.dishTitles),
      );
    }).toList();

    return ShoppingListResult(
      items: items,
      dishesWithoutIngredients: dishesWithoutIngredients,
    );
  }

  /// Formats the shopping list as plain text for clipboard sharing.
  static String formatForClipboard(
    List<ShoppingListItem> items, {
    Set<String> checkedKeys = const {},
  }) {
    final buffer = StringBuffer();
    for (final item in items) {
      final isChecked = checkedKeys.contains(item.key);
      buffer.writeln('${isChecked ? '[x]' : '[ ]'} ${item.displayText}');
    }
    return buffer.toString().trimRight();
  }

  /// Returns `(normalizedHeadingText, markdownLevelOrNull)` if [line] looks like
  /// a section heading, otherwise `null`.
  static (String, int?)? _parseHeading(String line) {
    final mdMatch = _markdownHeadingRegex.firstMatch(line);
    if (mdMatch != null) {
      final level = mdMatch.group(1)!.length;
      final text = _stripHeadingDecorations(mdMatch.group(2)!);
      if (text.isNotEmpty) {
        return (text.toLowerCase(), level);
      }
      return null;
    }

    // Bold/italic single-line heading like "*Zutaten*" or "**Zubereitung:**"
    final isWrappedBold =
        (line.startsWith('**') && line.endsWith('**') && line.length > 4) ||
        (line.startsWith('*') &&
            line.endsWith('*') &&
            !line.startsWith('* ') &&
            line.length > 2) ||
        (line.startsWith('_') && line.endsWith('_') && line.length > 2);

    if (isWrappedBold) {
      final text = _stripHeadingDecorations(line);
      if (text.isNotEmpty) {
        return (text.toLowerCase(), null);
      }
    }

    // Plain heading ending with ":" (e.g. "Zutaten:", "Zutaten für 4 Personen:", "Für die Soße:")
    // or exact keyword line ("Zutaten", "Zubereitung")
    if (!_bulletPrefixRegex.hasMatch(line) &&
        !_numberedStepRegex.hasMatch(line)) {
      final stripped = _stripHeadingDecorations(line);
      final lower = stripped.toLowerCase();
      if (_matchesKeyword(lower, _ingredientHeadingKeywords) ||
          _matchesKeyword(lower, _stopHeadingKeywords)) {
        return (lower, null);
      }
      if (line.endsWith(':') && stripped.length <= 40) {
        return (lower, null);
      }
    }

    return null;
  }

  static String _stripHeadingDecorations(String raw) {
    var text = raw.trim();
    while (text.startsWith('*') || text.startsWith('_') || text.startsWith('#')) {
      text = text.substring(1).trim();
    }
    while (text.endsWith('*') || text.endsWith('_') || text.endsWith(':')) {
      text = text.substring(0, text.length - 1).trim();
    }
    return text;
  }

  static bool _matchesKeyword(String normalizedHeading, Set<String> keywords) {
    for (final keyword in keywords) {
      if (normalizedHeading == keyword ||
          normalizedHeading.startsWith('$keyword ') ||
          normalizedHeading.startsWith('$keyword(')) {
        return true;
      }
    }
    return false;
  }

  static String _cleanIngredientLine(String line) {
    var cleaned = line.replaceFirst(_bulletPrefixRegex, '').trim();
    // Remove leading/trailing simple emphasis markers if whole line was wrapped
    if (cleaned.startsWith('*') &&
        cleaned.endsWith('*') &&
        cleaned.length > 2) {
      cleaned = cleaned.substring(1, cleaned.length - 1).trim();
    }
    return cleaned;
  }

  static _ParsedQuantity? _parseQuantity(String ingredient) {
    final match = _quantityRegex.firstMatch(ingredient.trim());
    if (match == null) return null;

    final rawNumber = match.group(1)!.trim();
    final rawUnit = (match.group(2) ?? '').trim();
    final rawName = match.group(3)!.trim();
    if (rawName.isEmpty) return null;

    final amount = _parseNumber(rawNumber);
    if (amount == null || amount <= 0) return null;

    return _ParsedQuantity(amount: amount, unit: rawUnit, name: rawName);
  }

  static double? _parseNumber(String raw) {
    if (raw.contains('/')) {
      final parts = raw.split('/');
      if (parts.length != 2) return null;
      final numerator = double.tryParse(parts[0].trim());
      final denominator = double.tryParse(parts[1].trim());
      if (numerator == null || denominator == null || denominator == 0) {
        return null;
      }
      return numerator / denominator;
    }
    return double.tryParse(raw.replaceAll(',', '.'));
  }

  static String _normalizeUnit(String unit) {
    final lower = unit.toLowerCase().replaceAll('.', '');
    switch (lower) {
      case 'stk':
      case 'st':
      case 'stück':
        return 'stück';
      case 'pck':
      case 'packung':
      case 'packungen':
        return 'packung';
      case 'prise':
      case 'prisen':
        return 'prise';
      case 'dose':
      case 'dosen':
        return 'dose';
      case 'zehe':
      case 'zehen':
        return 'zehe';
      case 'scheibe':
      case 'scheiben':
        return 'scheibe';
      case 'tasse':
      case 'tassen':
        return 'tasse';
      case 'glas':
      case 'gläser':
        return 'glas';
      default:
        return lower;
    }
  }

  static String _normalizeName(String name) {
    return name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }

  static String _formatAmount(double amount) {
    if ((amount - amount.roundToDouble()).abs() < 0.001) {
      return amount.round().toString();
    }
    final formatted = amount
        .toStringAsFixed(2)
        .replaceAll(RegExp(r'0+$'), '')
        .replaceAll(RegExp(r'\.$'), '');
    return formatted.replaceAll('.', ',');
  }
}

class _AggregatedEntry {
  _AggregatedEntry({
    required this.key,
    this.amount,
    this.displayUnit = '',
    this.displayName = '',
    required this.fallbackText,
    required this.dishTitles,
  });

  final String key;
  double? amount;
  final String displayUnit;
  final String displayName;
  final String fallbackText;
  final List<String> dishTitles;
  int occurrences = 1;

  String formatDisplayText() {
    if (amount != null) {
      final qtyStr = ShoppingListParser._formatAmount(amount!);
      if (displayUnit.isNotEmpty) {
        return '$qtyStr $displayUnit $displayName';
      }
      return '$qtyStr $displayName';
    }
    return fallbackText;
  }
}
