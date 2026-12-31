import 'dart:io';

import 'package:flutter/material.dart';
import 'package:what2eat/models/dish.dart';
import 'package:what2eat/services/recipe_url_importer.dart';
import 'package:what2eat/widgets/dish_description.dart';

enum DishDetailResult { edit }

/// A true draggable bottom sheet for the Gerichte tab.
///
/// Important: The entire detail content is in ONE CustomScrollView with the
/// ScrollController supplied by DraggableScrollableSheet. Do not wrap the
/// description in another SingleChildScrollView or ListView.
class DishDetailSheet extends StatefulWidget {
  const DishDetailSheet({
    super.key,
    required this.dish,
    required this.onConfirmDelete,
    required this.onDelete,
    required this.onToggleSaved,
    required this.onScheduleDish,
  });

  final Dish dish;
  final Future<bool> Function(Dish) onConfirmDelete;
  final Future<void> Function(Dish) onDelete;
  final Future<void> Function(Dish, bool) onToggleSaved;
  final Future<void> Function(Dish) onScheduleDish;

  @override
  State<DishDetailSheet> createState() => _DishDetailSheetState();
}

class _DishDetailSheetState extends State<DishDetailSheet> {
  bool _isDeleting = false;
  bool _isClosing = false;
  late bool _isSaved;
  final DraggableScrollableController _sheetController =
      DraggableScrollableController();

  @override
  void initState() {
    super.initState();
    _isSaved = widget.dish.isSaved;
    _sheetController.addListener(_closeIfDraggedDown);
  }

  Future<void> _setSaved(bool saved) async {
    if (_isSaved == saved) return;
    await widget.onToggleSaved(widget.dish, saved);
    if (!mounted) return;
    setState(() => _isSaved = saved);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          saved ? 'Unter „Gespeichert“ gemerkt' : 'Aus „Gespeichert“ entfernt',
        ),
      ),
    );
  }

  void _closeIfDraggedDown() {
    if (_isClosing || !_sheetController.isAttached) return;
    // Let the sheet follow the finger first. Dismiss it once it has been
    // pulled almost to the bottom instead of leaving a tiny sheet open.
    if (_sheetController.size <= 0.25) {
      _isClosing = true;
      // DraggableScrollableSheet notifies during layout: defer route changes
      // to avoid modifying the widget tree while it is being laid out.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final route = ModalRoute.of(context);
        if (route != null && route.isCurrent) {
          Navigator.of(context).pop();
        }
      });
    }
  }

  @override
  void dispose() {
    _sheetController.removeListener(_closeIfDraggedDown);
    _sheetController.dispose();
    super.dispose();
  }

  Future<void> _deleteDish() async {
    if (_isDeleting) return;
    final confirmed = await widget.onConfirmDelete(widget.dish);
    if (!confirmed || !mounted) return;

    setState(() => _isDeleting = true);
    try {
      await widget.onDelete(widget.dish);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _isDeleting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Gericht konnte nicht gelöscht werden.')),
      );
    }
  }

  Widget _dishImage(BuildContext context) {
    final dish = widget.dish;
    final localPath = dish.localImagePath;

    Widget fallback() => Container(
          height: 220,
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          alignment: Alignment.center,
          child: const Icon(Icons.restaurant, size: 56),
        );

    if (localPath != null && File(localPath).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Image.file(
          File(localPath),
          width: double.infinity,
          height: 220,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback(),
        ),
      );
    }

    if (dish.imageUrl.trim().isEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: fallback(),
      );
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Image.network(
        dish.imageUrl,
        headers: RecipeUrlImporter.imageRequestHeaders,
        width: double.infinity,
        height: 220,
        fit: BoxFit.cover,
        errorBuilder: (_, __, ___) => fallback(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dish = widget.dish;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return DraggableScrollableSheet(
      controller: _sheetController,
      // Relative to the available height after the modal safe-area insets.
      initialChildSize: 0.95,
      // Below 25% height, the sheet dismisses itself (see listener above).
      minChildSize: 0.20,
      maxChildSize: 0.95,
      expand: false,
      snap: false,
      shouldCloseOnMinExtent: false,
      builder: (sheetContext, sheetScrollController) {
        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Material(
            color: colors.surface,
            child: CustomScrollView(
              // This connection is what makes dragging resize the SHEET
              // rather than scrolling the description separately.
              controller: sheetScrollController,
              physics: const ClampingScrollPhysics(),
              slivers: [
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _SheetHandleHeader(
                    backgroundColor: colors.surface,
                    handleColor: colors.onSurfaceVariant.withAlpha(140),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                dish.title,
                                style: theme.textTheme.headlineSmall,
                              ),
                            ),
                            PopupMenuButton<String>(
                              enabled: !_isDeleting,
                              tooltip: 'Weitere Aktionen',
                              padding: EdgeInsets.zero,
                              style: const ButtonStyle(
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              icon: const Icon(Icons.more_vert),
                              onSelected: (value) {
                                if (value == 'edit') {
                                  Navigator.of(sheetContext)
                                      .pop(DishDetailResult.edit);
                                } else if (value == 'delete') {
                                  _deleteDish();
                                }
                              },
                              itemBuilder: (context) => [
                                const PopupMenuItem<String>(
                                  value: 'edit',
                                  child: Row(
                                    children: [
                                      Icon(Icons.edit_outlined),
                                      SizedBox(width: 12),
                                      Text('Bearbeiten'),
                                    ],
                                  ),
                                ),
                                PopupMenuItem<String>(
                                  value: 'delete',
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.delete_outline,
                                        color: colors.error,
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        'Löschen',
                                        style: TextStyle(color: colors.error),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (dish.tags.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            children: dish.tags
                                .map((tag) => Chip(label: Text(tag)))
                                .toList(),
                          ),
                        ],
                        const SizedBox(height: 16),
                        Stack(
                          children: [
                            _dishImage(sheetContext),
                            Positioned(
                              top: 10,
                              right: 10,
                              child: Material(
                                color: Colors.white.withValues(alpha: 0.85),
                                borderRadius: BorderRadius.circular(12),
                                clipBehavior: Clip.antiAlias,
                                child: IconButton(
                                  onPressed: _isDeleting
                                      ? null
                                      : () => _setSaved(!_isSaved),
                                  tooltip: _isSaved
                                      ? 'Aus „Gespeichert“ entfernen'
                                      : 'Speichern',
                                  icon: Icon(
                                    _isSaved
                                        ? Icons.bookmark
                                        : Icons.bookmark_border,
                                    color: _isSaved
                                        ? colors.primary
                                        : Colors.black87,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                        if (dish.description.trim().isNotEmpty) ...[
                          const SizedBox(height: 22),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: DishDescription(
                                  description: dish.description,
                                  style: theme.textTheme.bodyLarge,
                                ),
                              ),
                              const SizedBox(width: 4),
                              IconButton(
                                onPressed: _isDeleting
                                    ? null
                                    : () => Navigator.of(
                                          sheetContext,
                                        ).pop(DishDetailResult.edit),
                                tooltip: 'Bearbeiten',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(
                                  minWidth: 36,
                                  minHeight: 36,
                                ),
                                visualDensity: VisualDensity.compact,
                                style: const ButtonStyle(
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: Icon(
                                  Icons.edit_outlined,
                                  size: 20,
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                        const SizedBox(height: 24),
                        SizedBox(
                          width: double.infinity,
                          child: FilledButton.icon(
                            onPressed: _isDeleting
                                ? null
                                : () => widget.onScheduleDish(dish),
                            icon: const Icon(
                              Icons.calendar_today_outlined,
                            ),
                            label: const Text('Einplanen'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The handle is pinned, so long descriptions cannot scroll it out of sight.
/// It is part of the SAME scroll view, so a drag on the handle also moves
/// the sheet, without adding a competing vertical gesture detector.
class _SheetHandleHeader extends SliverPersistentHeaderDelegate {
  const _SheetHandleHeader({
    required this.backgroundColor,
    required this.handleColor,
  });

  final Color backgroundColor;
  final Color handleColor;

  @override
  double get minExtent => 50;

  @override
  double get maxExtent => 50;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Material(
      color: backgroundColor,
      child: Center(
        child: Container(
          width: 44,
          height: 5,
          decoration: BoxDecoration(
            color: handleColor,
            borderRadius: BorderRadius.circular(10),
          ),
        ),
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _SheetHandleHeader oldDelegate) =>
      backgroundColor != oldDelegate.backgroundColor ||
      handleColor != oldDelegate.handleColor;
}
