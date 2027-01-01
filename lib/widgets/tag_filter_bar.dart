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

/// Horizontal scrollable tag filter bar supporting 3 states per tag:
/// - Neutral (unselected)
/// - Included (1st tap, green highlight)
/// - Excluded (2nd tap, red highlight with block icon)
/// - Neutral again (3rd tap)
class TagFilterBar extends StatelessWidget {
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final hasActiveTagFilter =
        includedTags.isNotEmpty || excludedTags.isNotEmpty;
    final visibleTags = TagFilterUtils.visibleTags(
      allTags: allTags,
      matchingDishes: matchingDishes,
      includedTags: includedTags,
      excludedTags: excludedTags,
    );

    final excludedBackgroundColor = isDark
        ? const Color(0xFFEF5350).withValues(alpha: 0.26)
        : const Color(0xFFE53935).withValues(alpha: 0.16);
    final excludedTextColor = isDark
        ? const Color(0xFFFF8A80)
        : const Color(0xFFC62828);

    return SizedBox(
      height: height,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        children: [
          if (leadingSpacerWidth > 0) SizedBox(width: leadingSpacerWidth),
          FilterChip(
            label: const Text('Alle'),
            selected: !hasActiveTagFilter,
            showCheckmark: false,
            side: BorderSide.none,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            onSelected: (_) => onTagToggled('__clear__'),
            visualDensity: VisualDensity.compact,
            materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          const SizedBox(width: 8),
          ...visibleTags.map((tag) {
            final isIncluded = includedTags.contains(tag);
            final isExcluded = excludedTags.contains(tag);

            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilterChip(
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
                onSelected: (_) => onTagToggled(tag),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            );
          }),
        ],
      ),
    );
  }
}
