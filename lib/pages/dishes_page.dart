import 'package:flutter/material.dart';
import 'dart:io';

import 'package:what2eat/models/dish.dart';
import 'package:what2eat/services/recipe_url_importer.dart';
import 'package:what2eat/widgets/hyphenated_text.dart';

class DishesPage extends StatefulWidget {
  final List<Dish> dishes;
  final Function(Dish) onTap;
  final Function(Dish) onDelete;
  final Function(Dish) onEdit;
  final Future<bool> Function(Dish) onConfirmDelete;
  final VoidCallback onAdd;
  final List<String> allTags;
  final Set<String> activeTags;
  final ValueChanged<String> onTagToggled;
  final bool isSavedFilterActive;
  final VoidCallback onClearSavedDishes;
  final bool isSearchVisible;
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onSearchCleared;
  final Set<String> selectedDishIds;
  final ValueChanged<Dish>? onDishLongPress;
  final ValueChanged<Dish>? onDishSelectionToggle;

  const DishesPage({
    super.key,
    required this.dishes,
    required this.onTap,
    required this.onDelete,
    required this.onEdit,
    required this.onConfirmDelete,
    required this.onAdd,
    required this.allTags,
    required this.activeTags,
    required this.onTagToggled,
    required this.isSavedFilterActive,
    required this.onClearSavedDishes,
    required this.isSearchVisible,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.onSearchCleared,
    this.selectedDishIds = const {},
    this.onDishLongPress,
    this.onDishSelectionToggle,
  });

  @override
  State<DishesPage> createState() => _DishesPageState();
}

class _DishesPageState extends State<DishesPage> {
  static const String _savedInfoText =
      'Einzelne Gerichte kannst du über das Lesezeichen-Symbol in den Gerichtsdetails entfernen. Über den Button am Listenende kannst du alle gespeicherten Gerichte gleichzeitig entfernen.';

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  bool _isSavedInfoVisible = false;

  @override
  void initState() {
    super.initState();
    _searchController.text = widget.searchQuery;
  }

  @override
  void didUpdateWidget(covariant DishesPage oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (widget.searchQuery != _searchController.text) {
      _searchController.text = widget.searchQuery;
      _searchController.selection = TextSelection.collapsed(
        offset: _searchController.text.length,
      );
    }

    if (widget.isSearchVisible && !oldWidget.isSearchVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _searchFocusNode.requestFocus();
        }
      });
    }

    if (!widget.isSavedFilterActive && _isSavedInfoVisible) {
      _isSavedInfoVisible = false;
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  bool _matchesSearch(Dish dish, String query) {
    if (query.isEmpty) return true;

    final lowerQuery = query.toLowerCase();
    final searchableText = [
      dish.title,
      dish.description,
      ...dish.tags,
    ].join(' ').toLowerCase();

    return searchableText.contains(lowerQuery);
  }

  Widget _buildClearSavedButton(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 88),
      child: SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: widget.onClearSavedDishes,
          icon: const Icon(Icons.bookmark_remove_outlined),
          label: const Text('Gespeicherte Liste leeren'),
          style: OutlinedButton.styleFrom(
            foregroundColor: colors.error,
            side: BorderSide(color: colors.error.withValues(alpha: 0.6)),
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final trimmedSearchQuery = widget.searchQuery.trim();
    final savedCount = widget.dishes.where((dish) => dish.isSaved).length;
    final hasSavedDishes = savedCount > 0;
    final filteredDishes = widget.dishes.where((dish) {
      final matchesSaved = !widget.isSavedFilterActive || dish.isSaved;
      final matchesTags = widget.activeTags.isEmpty ||
          widget.activeTags.every((tag) => dish.tags.contains(tag));
      final matchesSearch = _matchesSearch(dish, trimmedSearchQuery);

      return matchesSaved && matchesTags && matchesSearch;
    }).toList();

    final hasActiveFilter = widget.isSavedFilterActive ||
        widget.activeTags.isNotEmpty ||
        trimmedSearchQuery.isNotEmpty;
    final theme = Theme.of(context);

    return Stack(
      children: [
        Column(
          children: [
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: widget.isSearchVisible
                  ? Padding(
                      key: const ValueKey('dish-search-field'),
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                      child: TextField(
                        controller: _searchController,
                        focusNode: _searchFocusNode,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Gericht suchen...',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: trimmedSearchQuery.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Suche löschen',
                                  icon: const Icon(Icons.clear),
                                  onPressed: widget.onSearchCleared,
                                ),
                        ),
                        onChanged: widget.onSearchChanged,
                      ),
                    )
                  : const SizedBox.shrink(
                      key: ValueKey('dish-search-hidden'),
                    ),
            ),
            SizedBox(
              height: 45,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 12),
                children: [
                  const SizedBox(width: 4),
                  FilterChip(
                    label: const Text('Alle'),
                    selected: widget.activeTags.isEmpty,
                    showCheckmark: false,
                    side: BorderSide.none,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    onSelected: (_) {
                      widget.onTagToggled('__clear__');
                    },
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  const SizedBox(width: 8),
                  ...widget.allTags.map((tag) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(tag),
                        selected: widget.activeTags.contains(tag),
                        showCheckmark: false,
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                        onSelected: (selected) {
                          widget.onTagToggled(tag);
                        },
                        visualDensity: VisualDensity.compact,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    );
                  }),
                ],
              ),
            ),
            if (widget.isSavedFilterActive)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: Material(
                  color: _isSavedInfoVisible
                      ? (theme.brightness == Brightness.light
                            ? const Color(0xFFEAEAEA)
                            : const Color(0xFF3A3A40))
                      : Colors.transparent,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () {
                      setState(() {
                        _isSavedInfoVisible = !_isSavedInfoVisible;
                      });
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.info_outline,
                                size: 18,
                                color: theme.brightness == Brightness.light
                                    ? const Color(0xFF424242)
                                    : const Color(0xFFE0E0E5),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Info',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    fontWeight: FontWeight.w600,
                                    color: theme.brightness == Brightness.light
                                        ? const Color(0xFF363636)
                                        : const Color(0xFFE8E8ED),
                                  ),
                                ),
                              ),
                              Icon(
                                _isSavedInfoVisible
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 20,
                                color: theme.brightness == Brightness.light
                                    ? const Color(0xFF555555)
                                    : const Color(0xFFC8C8D0),
                              ),
                            ],
                          ),
                          if (_isSavedInfoVisible) ...[
                            const SizedBox(height: 8),
                            Text(
                              _savedInfoText,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: theme.brightness == Brightness.light
                                    ? const Color(0xFF424242)
                                    : const Color(0xFFD6D6DC),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Expanded(
              child: filteredDishes.isEmpty
                  ? Column(
                      children: [
                        Expanded(
                          child: Center(
                            child: Text(
                              hasActiveFilter
                                  ? 'Keine passenden Gerichte gefunden.'
                                  : 'Keine Gerichte vorhanden. \nTippe auf +, um eins hinzuzufügen.',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                        ),
                        if (widget.isSavedFilterActive && hasSavedDishes)
                          _buildClearSavedButton(context),
                      ],
                    )
                  : CustomScrollView(
                      slivers: [
                        SliverPadding(
                          padding: EdgeInsets.only(
                            left: 16,
                            right: 16,
                            top: 8,
                            bottom:
                                widget.isSavedFilterActive && hasSavedDishes
                                    ? 8
                                    : 80,
                          ),
                          sliver: SliverGrid(
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 2,
                              crossAxisSpacing: 12,
                              mainAxisSpacing: 0,
                              childAspectRatio: 0.65,
                            ),
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final dish = filteredDishes[index];
                                final isSelectionMode =
                                    widget.selectedDishIds.isNotEmpty;
                                final isSelected =
                                    widget.selectedDishIds.contains(dish.id);
                                final primaryColor = theme.colorScheme.primary;
                                return Card(
                                  color: Theme.of(context).brightness ==
                                          Brightness.light
                                      ? Colors.white
                                      : const Color.fromARGB(255, 50, 50, 60),
                                  margin: const EdgeInsets.only(bottom: 12),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(16),
                                    side: isSelected
                                        ? BorderSide(
                                            color: primaryColor,
                                            width: 2.5,
                                          )
                                        : BorderSide.none,
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(16),
                                    onTap: () {
                                      if (isSelectionMode) {
                                        widget.onDishSelectionToggle?.call(
                                          dish,
                                        );
                                      } else {
                                        widget.onTap(dish);
                                      }
                                    },
                                    onLongPress: widget.onDishLongPress != null
                                        ? () => widget.onDishLongPress!(dish)
                                        : null,
                                    child: Stack(
                                      children: [
                                        Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            Expanded(
                                              flex: 10,
                                              child: (dish.localImagePath !=
                                                          null &&
                                                      File(dish.localImagePath!)
                                                          .existsSync())
                                                  ? ClipRRect(
                                                      borderRadius:
                                                          const BorderRadius
                                                              .vertical(
                                                        top: Radius.circular(
                                                          16,
                                                        ),
                                                      ),
                                                      child: Image.file(
                                                        File(
                                                          dish.localImagePath!,
                                                        ),
                                                        fit: BoxFit.cover,
                                                      ),
                                                    )
                                                  : ClipRRect(
                                                      borderRadius:
                                                          const BorderRadius
                                                              .vertical(
                                                        top: Radius.circular(
                                                          16,
                                                        ),
                                                      ),
                                                      child: Image.network(
                                                        dish.imageUrl,
                                                        headers:
                                                            RecipeUrlImporter
                                                                .imageRequestHeaders,
                                                        fit: BoxFit.cover,
                                                        errorBuilder: (
                                                          context,
                                                          error,
                                                          stackTrace,
                                                        ) =>
                                                            Container(
                                                          color: Theme.of(
                                                                    context,
                                                                  ).brightness ==
                                                                  Brightness
                                                                      .light
                                                              ? Colors.white
                                                              : const Color
                                                                  .fromARGB(
                                                                  255,
                                                                  50,
                                                                  50,
                                                                  60,
                                                                ),
                                                          child: Center(
                                                            child: Icon(
                                                              Icons
                                                                  .broken_image,
                                                              color: Theme.of(
                                                                        context,
                                                                      ).brightness ==
                                                                      Brightness
                                                                          .light
                                                                  ? Colors.black
                                                                  : Theme.of(
                                                                      context,
                                                                    )
                                                                      .colorScheme
                                                                      .surface,
                                                              size: 60,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                            ),
                                            Expanded(
                                              flex: 4,
                                              child: Padding(
                                                padding: const EdgeInsets.only(
                                                  top: 8,
                                                  right: 12,
                                                  left: 12,
                                                  bottom: 8,
                                                ),
                                                child: HyphenatedText(
                                                  dish.title,
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    color: Theme.of(context)
                                                                .brightness ==
                                                            Brightness.light
                                                        ? Colors.black
                                                        : Colors.white,
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (isSelected)
                                          Positioned.fill(
                                            child: IgnorePointer(
                                              child: Container(
                                                color: primaryColor.withValues(
                                                  alpha: 0.14,
                                                ),
                                              ),
                                            ),
                                          ),
                                        if (isSelectionMode)
                                          Positioned(
                                            top: 8,
                                            right: 8,
                                            child: Container(
                                              width: 26,
                                              height: 26,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                color: isSelected
                                                    ? primaryColor
                                                    : Colors.black.withValues(
                                                        alpha: 0.4,
                                                      ),
                                                border: Border.all(
                                                  color: Colors.white,
                                                  width: 2,
                                                ),
                                              ),
                                              child: isSelected
                                                  ? const Icon(
                                                      Icons.check,
                                                      size: 16,
                                                      color: Colors.white,
                                                    )
                                                  : null,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                              childCount: filteredDishes.length,
                            ),
                          ),
                        ),
                        if (widget.isSavedFilterActive && hasSavedDishes)
                          SliverToBoxAdapter(
                            child: _buildClearSavedButton(context),
                          ),
                      ],
                    ),
            ),
          ],
        ),
        if (widget.selectedDishIds.isEmpty)
          Positioned(
            right: 16,
            bottom: 16,
            child: SizedBox(
              width: 60,
              height: 60,
              child: FloatingActionButton(
                onPressed: () => widget.onAdd(),
                shape: const CircleBorder(),
                child: Icon(
                  Icons.add,
                  color: Theme.of(context).brightness == Brightness.light
                      ? Colors.white
                      : Colors.black,
                  size: 36,
                ),
              ),
            ),
          ),
      ],
    );
  }
}
