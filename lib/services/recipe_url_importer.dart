import 'dart:convert';
import 'dart:io';

class RecipeImportException implements Exception {
  const RecipeImportException(
    this.message, {
    this.canRetryInBrowser = false,
  });

  final String message;
  final bool canRetryInBrowser;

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

  bool get hasStructuredRecipe =>
      ingredients.isNotEmpty || instructions.isNotEmpty;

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
  static const int _maxImageBytes = 10 * 1024 * 1024;

  static const String browserUserAgent =
      'Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 '
      '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

  /// Browser-like headers for Image.network and image downloads so hosts behind
  /// Cloudflare or similar CDNs do not block Dart's default User-Agent with 403.
  static const Map<String, String> imageRequestHeaders = {
    HttpHeaders.userAgentHeader: browserUserAgent,
    HttpHeaders.acceptHeader:
        'image/avif,image/webp,image/apng,image/*,*/*;q=0.8',
  };

  static Future<String?> downloadImage(
    String rawImageUrl,
    Directory targetDir, {
    String? refererUrl,
  }) async {
    final uri = Uri.tryParse(rawImageUrl.trim());
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      return null;
    }

    final client = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.getUrl(uri);
      request.followRedirects = true;
      request.maxRedirects = 5;
      imageRequestHeaders.forEach(request.headers.set);
      if (refererUrl != null && refererUrl.trim().isNotEmpty) {
        request.headers.set(HttpHeaders.refererHeader, refererUrl.trim());
      }

      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return null;
      }

      final mimeType = response.headers.contentType?.mimeType.toLowerCase();
      if (mimeType != null &&
          mimeType.isNotEmpty &&
          !mimeType.startsWith('image/') &&
          mimeType != 'application/octet-stream') {
        return null;
      }

      final bytes = <int>[];
      await for (final chunk in response) {
        bytes.addAll(chunk);
        if (bytes.length > _maxImageBytes) {
          return null;
        }
      }
      if (bytes.isEmpty) return null;

      if (!await targetDir.exists()) {
        await targetDir.create(recursive: true);
      }

      final ext = _imageExtensionFor(mimeType, uri.path);
      final fileName = '${DateTime.now().microsecondsSinceEpoch}$ext';
      final file = File('${targetDir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
      return file.path;
    } catch (_) {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  static String _imageExtensionFor(String? mimeType, String urlPath) {
    switch (mimeType) {
      case 'image/png':
        return '.png';
      case 'image/webp':
        return '.webp';
      case 'image/gif':
        return '.gif';
      case 'image/jpeg':
      case 'image/jpg':
        return '.jpg';
    }
    final lowerPath = urlPath.toLowerCase();
    for (final ext in const ['.jpg', '.jpeg', '.png', '.webp', '.gif']) {
      if (lowerPath.endsWith(ext)) {
        return ext == '.jpeg' ? '.jpg' : ext;
      }
    }
    return '.jpg';
  }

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

  static bool isBotChallengeHtml(String html) {
    final lower = html.toLowerCase();
    final title = _extractTitleTag(html)?.toLowerCase() ?? '';
    if (title == 'just a moment...' ||
        title.contains('attention required! | cloudflare') ||
        title.contains('access denied') ||
        title.contains('robot or human')) {
      return true;
    }
    return lower.contains('cf-browser-verification') ||
        lower.contains('/cdn-cgi/challenge-platform/') ||
        lower.contains('enable javascript and cookies to continue');
  }

  static Future<ImportedRecipe> fetchFromUrl(String rawUrl) async {
    final uri = normalizeUri(rawUrl);
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 12);
    try {
      final request = await client.getUrl(uri);
      request.followRedirects = true;
      request.maxRedirects = 5;
      request.headers.set(HttpHeaders.userAgentHeader, browserUserAgent);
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
      final cfMitigated = response.headers.value('cf-mitigated');
      if (response.statusCode == 403 ||
          response.statusCode == 429 ||
          response.statusCode == 503 ||
          cfMitigated != null) {
        throw RecipeImportException(
          'Die Seite blockiert den direkten Abruf (HTTP ${response.statusCode}).',
          canRetryInBrowser: true,
        );
      }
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

      if (isBotChallengeHtml(html)) {
        throw const RecipeImportException(
          'Die Seite erfordert eine Browser-Prüfung.',
          canRetryInBrowser: true,
        );
      }

      final recipe = parseHtml(html, uri.toString());
      if (!recipe.hasContent) {
        throw const RecipeImportException(
          'Auf dieser Seite wurden keine Rezeptdaten gefunden.',
          canRetryInBrowser: true,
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
    final ogImage = _resolveUrl(_extractMetaContent(html, 'og:image'), sourceUrl);
    final ogDesc =
        _extractMetaContent(html, 'og:description') ??
        _extractMetaContent(html, 'description');
    final pageTitle = _extractTitleTag(html);

    if (jsonLdRecipe != null) {
      final title = _cleanText(jsonLdRecipe['name'] as String?) ??
          _cleanText(jsonLdRecipe['headline'] as String?) ??
          ogTitle ??
          pageTitle;
      final imageUrl =
          _resolveUrl(_extractImageUrl(jsonLdRecipe['image']), sourceUrl) ??
          ogImage;
      final ingredients = _extractStringList(
        jsonLdRecipe['recipeIngredient'] ?? jsonLdRecipe['ingredients'],
      );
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

    final microdataIngredients = _extractMicrodataList(
      html,
      const ['recipeIngredient', 'ingredients'],
    );
    final microdataInstructions = _extractMicrodataList(
      html,
      const ['recipeInstructions'],
    );

    return ImportedRecipe(
      sourceUrl: sourceUrl,
      title: ogTitle ?? pageTitle,
      imageUrl: ogImage,
      ingredients: microdataIngredients,
      instructions: microdataInstructions,
      fallbackDescription: ogDesc,
    );
  }

  static String? _resolveUrl(String? rawUrl, String baseUrl) {
    if (rawUrl == null) return null;
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) return null;
    final base = Uri.tryParse(baseUrl);
    if (base == null) return trimmed;
    try {
      return base.resolve(trimmed).toString();
    } catch (_) {
      return trimmed;
    }
  }

  static List<String> _extractMicrodataList(String html, List<String> props) {
    final results = <String>[];
    for (final prop in props) {
      final escaped = RegExp.escape(prop);
      final pattern = RegExp(
        '''<([a-z0-9]+)[^>]*itemprop\\s*=\\s*["']?$escaped["']?[^>]*>([\\s\\S]*?)</\\1>''',
        caseSensitive: false,
      );
      for (final match in pattern.allMatches(html)) {
        final cleaned = _cleanText(match.group(2));
        if (cleaned != null && !results.contains(cleaned)) {
          results.add(cleaned);
        }
      }
      if (results.isNotEmpty) break;
    }
    return results;
  }

  static Map<String, dynamic>? _extractRecipeFromJsonLd(String html) {
    final scriptPattern = RegExp(
      r'''<script[^>]*type\s*=\s*["']?application/ld\+json[^"'\s>]*["']?[^>]*>([\s\S]*?)</script>''',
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
