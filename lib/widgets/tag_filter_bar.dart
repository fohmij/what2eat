import 'package:flutter/material.dart';
import 'package:what2eat/models/dish.dart';

/// Helper methods for 3-state tag filtering (neutral -> include -> exclude -> neutral)
/// and computing which tags remain relevant for further filtering.
class TagFilterUtils {
  /// Returns `true` if [dish] contains all [includedTags] and none of [excludedTags].
  static bool matchesDish(
    Dish dish, {
    required Set<String> includedTags,
    required Set<String> excludedTags,
  }) {
    if (includedTags.isNotEmpty &&
        !includedTags.every((tag) => dish.tags.contains(tag))) {
      return false;
    }
    if (excludedTags.isNotEmpty &&
        excludedTags.any((tag) => dish.tags.contains(tag))) {
      return false;
    }
    return true;
  }

  /// Returns the tags that should be shown in the filter bar.
  ///
  /// When no tag filter is active, all tags from [allTags] are shown.
  /// When at least one tag is included or excluded, active tags always remain
  /// visible (so they can be cycled or cleared), along with any tag that
  /// appears on at least one dish in [matchingDishes].
  static List<String> visibleTags({
    required List<String> allTags,
    required List<Dish> matchingDishes,
    required Set<String> includedTags,
    required Set<String> excludedTags,
  }) {
    if (includedTags.isEmpty && excludedTags.isEmpty) {
      return allTags;
    }

    final availableTags = <String>{};
    for (final dish in matchingDishes) {
      availableTags.addAll(dish.tags);
    }

    return allTags.where((tag) {
      return includedTags.contains(tag) ||
          excludedTags.contains(tag) ||
          availableTags.contains(tag);
    }).toList();
  }
}

/// Tag filter bar supporting:
/// - 3 states per tag: neutral -> included (green) -> excluded (red) -> neutral
/// - Horizontal scrolling by default
/// - An expand/collapse chevron button on the far right to toggle multi-line wrap view
class TagFilterBar extends StatefulWidget {
  final List<String> allTags;
  final List<Dish> matchingDishes;
  final Set<String> includedTags;
  final Set<String> excludedTags;
  final ValueChanged<String> onTagToggled;
  final double height;
  final EdgeInsetsGeometry padding;
  final double leadingSpacerWidth;

  const TagFilterBar({
    super.key,
    required this.allTags,
    required this.matchingDishes,
    required this.includedTags,
    required this.excludedTags,
    required this.onTagToggled,
    this.height = 45,
    this.padding = EdgeInsets.zero,
    this.leadingSpacerWidth = 0,
  });

  @override
  State<TagFilterBar> createState() => _TagFilterBarState();
}

class _TagFilterBarState extends State<TagFilterBar> {
  bool _isExpanded = false;

  Widget _buildAllChip(bool hasActiveTagFilter) {
    return FilterChip(
      label: const Text('Alle'),
      selected: !hasActiveTagFilter,
      showCheckmark: false,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      onSelected: (_) => widget.onTagToggled('__clear__'),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  Widget _buildTagChip(
    String tag, {
    required Color excludedBackgroundColor,
    required Color excludedTextColor,
  }) {
    final isIncluded = widget.includedTags.contains(tag);
    final isExcluded = widget.excludedTags.contains(tag);

    return FilterChip(
      label: isExcluded
          ? Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.block,
                  size: 14,
                  color: excludedTextColor,
                ),
                const SizedBox(width: 4),
                Text(tag),
              ],
            )
          : Text(tag),
      selected: isIncluded || isExcluded,
      selectedColor: isExcluded ? excludedBackgroundColor : null,
      labelStyle: isExcluded
          ? TextStyle(
              fontWeight: FontWeight.w700,
              color: excludedTextColor,
              fontSize: 13,
            )
          : null,
      showCheckmark: false,
      side: BorderSide.none,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
      ),
      onSelected: (_) => widget.onTagToggled(tag),
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasActiveTagFilter =
        widget.includedTags.isNotEmpty || widget.excludedTags.isNotEmpty;
    final visibleTags = TagFilterUtils.visibleTags(
      allTags: widget.allTags,
      matchingDishes: widget.matchingDishes,
      includedTags: widget.includedTags,
      excludedTags: widget.excludedTags,
    );

    final excludedBackgroundColor = isDark
        ? const Color(0xFFEF5350).withValues(alpha: 0.26)
        : const Color(0xFFE53935).withValues(alpha: 0.16);
    final excludedTextColor = isDark
        ? const Color(0xFFFF8A80)
        : const Color(0xFFC62828);

    final resolvedPadding = widget.padding.resolve(Directionality.of(context));
    final leftInset = resolvedPadding.left + widget.leadingSpacerWidth;
    final canExpand = visibleTags.isNotEmpty;
    final isExpanded = _isExpanded && canExpand;
    final buttonRightPadding =
        resolvedPadding.right > 4 ? resolvedPadding.right - 4 : 0.0;

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      alignment: Alignment.topCenter,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: isExpanded
                ? ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(leftInset, 6, 4, 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _buildAllChip(hasActiveTagFilter),
                          ...visibleTags.map(
                            (tag) => _buildTagChip(
                              tag,
                              excludedBackgroundColor: excludedBackgroundColor,
                              excludedTextColor: excludedTextColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : SizedBox(
                    height: widget.height,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: EdgeInsets.only(
                        left: leftInset,
                        right: canExpand ? 4 : resolvedPadding.right,
                      ),
                      children: [
                        _buildAllChip(hasActiveTagFilter),
                        const SizedBox(width: 8),
                        ...visibleTags.map((tag) {
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: _buildTagChip(
                              tag,
                              excludedBackgroundColor: excludedBackgroundColor,
                              excludedTextColor: excludedTextColor,
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
          ),
          if (canExpand)
            Padding(
              padding: EdgeInsets.only(right: buttonRightPadding),
              child: SizedBox(
                height: widget.height,
                child: Center(
                  child: IconButton(
                    tooltip: isExpanded ? 'Tags einklappen' : 'Tags ausklappen',
                    onPressed: () {
                      setState(() {
                        _isExpanded = !_isExpanded;
                      });
                    },
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 36,
                      height: 36,
                    ),
                    icon: AnimatedRotation(
                      turns: isExpanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      child: const Icon(Icons.keyboard_arrow_down),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
