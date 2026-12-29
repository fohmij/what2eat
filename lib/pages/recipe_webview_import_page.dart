import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';
import 'package:what2eat/services/recipe_url_importer.dart';

class RecipeWebViewImportPage extends StatefulWidget {
  const RecipeWebViewImportPage({super.key, required this.initialUrl});

  final Uri initialUrl;

  @override
  State<RecipeWebViewImportPage> createState() =>
      _RecipeWebViewImportPageState();
}

class _RecipeWebViewImportPageState extends State<RecipeWebViewImportPage> {
  late final WebViewController _controller;
  int _progress = 0;
  bool _isExtracting = false;
  bool _didReturnRecipe = false;
  String _currentUrl = '';
  Timer? _delayedExtractTimer;

  @override
  void initState() {
    super.initState();
    _currentUrl = widget.initialUrl.toString();
    _controller = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(
        NavigationDelegate(
          onProgress: (progress) {
            if (!mounted) return;
            setState(() => _progress = progress);
          },
          onPageStarted: (url) {
            _delayedExtractTimer?.cancel();
            if (!mounted) return;
            setState(() => _currentUrl = url);
          },
          onPageFinished: (url) {
            if (!mounted) return;
            setState(() {
              _currentUrl = url;
              _progress = 100;
            });
            _tryExtractRecipe(auto: true);
            _delayedExtractTimer?.cancel();
            _delayedExtractTimer = Timer(
              const Duration(milliseconds: 1200),
              () {
                if (mounted && !_didReturnRecipe) {
                  _tryExtractRecipe(auto: true);
                }
              },
            );
          },
        ),
      )
      ..loadRequest(widget.initialUrl);
  }

  @override
  void dispose() {
    _delayedExtractTimer?.cancel();
    super.dispose();
  }

  String _decodeJsResult(Object? value) {
    if (value == null) return '';
    if (value is String) {
      final trimmed = value.trim();
      if (trimmed.startsWith('"') && trimmed.endsWith('"')) {
        try {
          final decoded = jsonDecode(trimmed);
          if (decoded is String) return decoded;
        } catch (_) {
          // Keep raw string if it is not JSON-encoded.
        }
      }
      return value;
    }
    return value.toString();
  }

  Future<void> _tryExtractRecipe({required bool auto}) async {
    if (_isExtracting || _didReturnRecipe || !mounted) return;

    setState(() => _isExtracting = true);
    try {
      final rawHtml = await _controller.runJavaScriptReturningResult(
        'document.documentElement ? document.documentElement.outerHTML : ""',
      );
      final html = _decodeJsResult(rawHtml);
      final currentUrl = await _controller.currentUrl() ?? _currentUrl;

      if (!mounted || _didReturnRecipe) return;

      if (html.trim().isEmpty || RecipeUrlImporter.isBotChallengeHtml(html)) {
        if (!auto) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Die Seite wird noch geladen oder geprüft. Bitte warte, bis das Rezept sichtbar ist.',
              ),
            ),
          );
        }
        return;
      }

      final recipe = RecipeUrlImporter.parseHtml(html, currentUrl);
      if (auto) {
        if (recipe.hasStructuredRecipe) {
          _didReturnRecipe = true;
          Navigator.of(context).pop(recipe);
        }
        return;
      }

      if (recipe.hasContent) {
        _didReturnRecipe = true;
        Navigator.of(context).pop(recipe);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Auf dieser Seite wurden noch keine Rezeptdaten gefunden.',
            ),
          ),
        );
      }
    } catch (_) {
      if (!auto && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Die Seite konnte noch nicht ausgelesen werden.'),
          ),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _isExtracting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Rezept im Browser laden'),
        actions: [
          IconButton(
            tooltip: 'Neu laden',
            icon: const Icon(Icons.refresh),
            onPressed: () => _controller.reload(),
          ),
        ],
      ),
      body: Column(
        children: [
          if (_progress < 100)
            LinearProgressIndicator(value: _progress / 100.0),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            color: theme.colorScheme.surfaceContainerHighest,
            child: Text(
              'Sobald das Rezept geladen ist, wird es automatisch erkannt – oder tippe unten auf „Rezept übernehmen“.',
              style: theme.textTheme.bodySmall,
            ),
          ),
          Expanded(child: WebViewWidget(controller: _controller)),
        ],
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: _isExtracting
                ? null
                : () => _tryExtractRecipe(auto: false),
            icon: _isExtracting
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.download_done),
            label: const Text('Rezept übernehmen'),
          ),
        ),
      ),
    );
  }
}
