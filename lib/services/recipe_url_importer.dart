import 'dart:convert';
import 'dart:io';

class RecipeImportException implements Exception {
  const RecipeImportException(this.message);
  final String message;

  @override
  String toString() => message;
}

class ImportedRecipe {
  const ImportedRecipe({
    required this.sourceUrl,
    this.title,
    this.imageUrl,
    this.ingredients = const [],
    this.instructions = const [],
    this.fallbackDescription,
  });

  final String sourceUrl;
  final String? title;
  final String? imageUrl;
  final List<String> ingredients;
  final List<String> instructions;
  final String? fallbackDescription;

  bool get hasContent =>
      (title != null && title!.trim().isNotEmpty) ||
      ingredients.isNotEmpty ||
      instructions.isNotEmpty ||
      (fallbackDescription != null && fallbackDescription!.trim().isNotEmpty);

  String formatDescription() {
    final sections = <String>[];

    if (ingredients.isNotEmpty) {
      final ingredientLines = ingredients
          .map((item) => '- ${item.trim()}')
          .where((line) => line.length > 2)
          .join('\n');
      if (ingredientLines.isNotEmpty) {
        sections.add('*Zutaten*\n$ingredientLines');
      }
    }

    if (instructions.isNotEmpty) {
      final stepLines = <String>[];
      for (var i = 0; i < instructions.length; i++) {
        final step = instructions[i].trim();
        if (step.isEmpty) continue;
        stepLines.add(
          instructions.length > 1 ? '${i + 1}. $step' : step,
        );
      }
      if (stepLines.isNotEmpty) {
        sections.add('*Zubereitung*\n${stepLines.join('\n\n')}');
      }
    }

    if (sections.isEmpty &&
        fallbackDescription != null &&
        fallbackDescription!.trim().isNotEmpty) {
      sections.add(fallbackDescription!.trim());
    }

    sections.add('Quelle: $sourceUrl');
    return sections.join('\n\n');
  }
}

class RecipeUrlImporter {
  static const int _maxHtmlBytes = 5 * 1024 * 1024;

  static Uri normalizeUri(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      throw const RecipeImportException('Bitte gib eine gültige URL ein.');
    }
    final withScheme =
        trimmed.startsWith('http://') || trimmed.startsWith('https://')
        ? trimmed
        : 'https://$trimmed';
    final uri = Uri.tryParse(withScheme);
    if (uri == null || !uri.hasScheme || uri.host.trim().isEmpty) {
      throw const RecipeImportException('Die eingegebene URL ist ungültig.');
    }
    return uri;
  }

  static Future<ImportedRecipe> fetchFromUrl(String rawUrl) async {
    final uri = normalizeUri(rawUrl);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final request = await client.getUrl(uri);
      request.followRedirects = true;
      request.maxRedirects = 5;
      request.headers.set(
        HttpHeaders.userAgentHeader,
        'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
        '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36',
      );
      request.headers.set(
        HttpHeaders.acceptHeader,
        'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      );
      request.headers.set(
        HttpHeaders.acceptLanguageHeader,
        'de-DE,de;q=0.9,en;q=0.8',
      );

      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      if (response.statusCode < 200 || response.statusCode >= 400) {
        throw RecipeImportException(
          'Die Seite konnte nicht geladen werden (HTTP ${response.statusCode}).',
        );
      }

      final bytes = <int>[];
      await for (final chunk in response) {
        bytes.addAll(chunk);
        if (bytes.length > _maxHtmlBytes) {
          throw const RecipeImportException('Die Webseite ist zu groß.');
        }
      }

      String html;
      try {
        html = utf8.decode(bytes);
      } catch (_) {
        html = latin1.decode(bytes);
      }

      final recipe = parseHtml(html, uri.toString());
      if (!recipe.hasContent) {
        throw const RecipeImportException(
          'Auf dieser Seite wurden keine Rezeptdaten gefunden.',
        );
      }
      return recipe;
    } on RecipeImportException {
      rethrow;
    } catch (_) {
      throw const RecipeImportException(
        'Rezept konnte nicht geladen werden. Prüfe die URL und deine Internetverbindung.',
      );
    } finally {
      client.close(force: true);
    }
  }

  static ImportedRecipe parseHtml(String html, String sourceUrl) {
    final jsonLdRecipe = _extractRecipeFromJsonLd(html);
    final ogTitle = _extractMetaContent(html, 'og:title');
    final ogImage = _extractMetaContent(html, 'og:image');
    final ogDesc =
        _extractMetaContent(html, 'og:description') ??
        _extractMetaContent(html, 'description');
    final pageTitle = _extractTitleTag(html);

    if (jsonLdRecipe != null) {
      final title = _cleanText(jsonLdRecipe['name'] as String?) ??
          ogTitle ??
          pageTitle;
      final imageUrl = _extractImageUrl(jsonLdRecipe['image']) ?? ogImage;
      final ingredients = _extractStringList(jsonLdRecipe['recipeIngredient']);
      final instructions = _extractInstructions(
        jsonLdRecipe['recipeInstructions'],
      );
      final description =
          _cleanText(jsonLdRecipe['description'] as String?) ?? ogDesc;

      return ImportedRecipe(
        sourceUrl: sourceUrl,
        title: title,
        imageUrl: imageUrl,
        ingredients: ingredients,
        instructions: instructions,
        fallbackDescription: description,
      );
    }

    return ImportedRecipe(
      sourceUrl: sourceUrl,
      title: ogTitle ?? pageTitle,
      imageUrl: ogImage,
      fallbackDescription: ogDesc,
    );
  }

  static Map<String, dynamic>? _extractRecipeFromJsonLd(String html) {
    final scriptPattern = RegExp(
      r'''<script[^>]*type\s*=\s*["']application/ld\+json[^"']*["'][^>]*>([\s\S]*?)</script>''',
      caseSensitive: false,
    );

    for (final match in scriptPattern.allMatches(html)) {
      final rawJson = match.group(1)?.trim();
      if (rawJson == null || rawJson.isEmpty) continue;
      try {
        final decoded = jsonDecode(rawJson);
        final found = _findRecipeNode(decoded);
        if (found != null) return found;
      } catch (_) {
        // Ignore malformed JSON-LD blocks and continue checking others.
      }
    }
    return null;
  }

  static Map<String, dynamic>? _findRecipeNode(dynamic node) {
    if (node is Map) {
      final map = Map<String, dynamic>.from(node);
      if (_isRecipeType(map['@type'])) {
        return map;
      }
      if (map['@graph'] != null) {
        final inGraph = _findRecipeNode(map['@graph']);
        if (inGraph != null) return inGraph;
      }
      for (final value in map.values) {
        if (value is Map || value is List) {
          final nested = _findRecipeNode(value);
          if (nested != null) return nested;
        }
      }
    } else if (node is List) {
      for (final item in node) {
        final found = _findRecipeNode(item);
        if (found != null) return found;
      }
    }
    return null;
  }

  static bool _isRecipeType(dynamic type) {
    if (type is String) {
      return type.toLowerCase() == 'recipe' ||
          type.toLowerCase().endsWith('/recipe');
    }
    if (type is List) {
      return type.any(_isRecipeType);
    }
    return false;
  }

  static String? _extractImageUrl(dynamic image) {
    if (image is String) {
      final trimmed = image.trim();
      return trimmed.isEmpty ? null : trimmed;
    }
    if (image is List) {
      for (final item in image) {
        final url = _extractImageUrl(item);
        if (url != null) return url;
      }
    }
    if (image is Map) {
      final url = image['url'] ?? image['contentUrl'];
      if (url is String && url.trim().isNotEmpty) {
        return url.trim();
      }
    }
    return null;
  }

  static List<String> _extractStringList(dynamic raw) {
    if (raw is String) {
      final cleaned = _cleanText(raw);
      return cleaned == null ? const [] : [cleaned];
    }
    if (raw is List) {
      final results = <String>[];
      for (final item in raw) {
        if (item is String) {
          final cleaned = _cleanText(item);
          if (cleaned != null) results.add(cleaned);
        }
      }
      return results;
    }
    return const [];
  }

  static List<String> _extractInstructions(dynamic raw) {
    final steps = <String>[];

    void collect(dynamic node) {
      if (node is String) {
        final parts = node
            .replaceAll('\r\n', '\n')
            .replaceAll('\r', '\n')
            .split('\n');
        for (final part in parts) {
          final cleaned = _cleanText(part);
          if (cleaned != null) steps.add(cleaned);
        }
      } else if (node is List) {
        for (final item in node) {
          collect(item);
        }
      } else if (node is Map) {
        if (node['itemListElement'] != null) {
          collect(node['itemListElement']);
        } else if (node['text'] is String) {
          final cleaned = _cleanText(node['text'] as String);
          if (cleaned != null) steps.add(cleaned);
        } else if (node['name'] is String) {
          final cleaned = _cleanText(node['name'] as String);
          if (cleaned != null) steps.add(cleaned);
        }
      }
    }

    collect(raw);
    return steps;
  }

  static String? _extractMetaContent(String html, String key) {
    final escapedKey = RegExp.escape(key);
    final patterns = [
      RegExp(
        '''<meta[^>]+(?:property|name)\\s*=\\s*["']$escapedKey["'][^>]+content\\s*=\\s*["']([^"']+)["']''',
        caseSensitive: false,
      ),
      RegExp(
        '''<meta[^>]+content\\s*=\\s*["']([^"']+)["'][^>]+(?:property|name)\\s*=\\s*["']$escapedKey["']''',
        caseSensitive: false,
      ),
    ];
    for (final pattern in patterns) {
      final match = pattern.firstMatch(html);
      if (match != null) {
        final cleaned = _cleanText(match.group(1));
        if (cleaned != null) return cleaned;
      }
    }
    return null;
  }

  static String? _extractTitleTag(String html) {
    final match = RegExp(
      r'<title[^>]*>([\s\S]*?)</title>',
      caseSensitive: false,
    ).firstMatch(html);
    return _cleanText(match?.group(1));
  }

  static String? _cleanText(String? input) {
    if (input == null) return null;
    var text = input.replaceAll(RegExp(r'<[^>]+>'), ' ');
    text = _decodeHtmlEntities(text);
    text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    return text.isEmpty ? null : text;
  }

  static String _decodeHtmlEntities(String text) {
    const named = {
      '&amp;': '&',
      '&lt;': '<',
      '&gt;': '>',
      '&quot;': '"',
      '&#39;': "'",
      '&apos;': "'",
      '&nbsp;': ' ',
      '&auml;': 'ä',
      '&ouml;': 'ö',
      '&uuml;': 'ü',
      '&Auml;': 'Ä',
      '&Ouml;': 'Ö',
      '&Uuml;': 'Ü',
      '&szlig;': 'ß',
      '&ndash;': '–',
      '&mdash;': '—',
      '&hellip;': '…',
      '&deg;': '°',
    };
    var result = text;
    named.forEach((entity, char) {
      result = result.replaceAll(entity, char);
    });
    result = result.replaceAllMapped(RegExp(r'&#(\d+);'), (match) {
      final code = int.tryParse(match.group(1)!);
      return code == null ? match.group(0)! : String.fromCharCode(code);
    });
    result = result.replaceAllMapped(RegExp(r'&#x([0-9a-fA-F]+);'), (match) {
      final code = int.tryParse(match.group(1)!, radix: 16);
      return code == null ? match.group(0)! : String.fromCharCode(code);
    });
    return result;
  }
}
