import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:what2eat/models/dish.dart';
import 'package:what2eat/models/meal_plan.dart';
import 'package:what2eat/services/recipe_url_importer.dart';
import 'package:what2eat/services/shopping_list_parser.dart';

enum PlannerViewMode { week, month }

class PlannerPage extends StatefulWidget {
  const PlannerPage({
    super.key,
    required this.dishes,
    required this.mealPlan,
    required this.onAddDishToDate,
    required this.onRemoveDishFromDate,
    required this.onOpenDishDetail,
  });

  final List<Dish> dishes;
  final MealPlanMap mealPlan;
  final Future<void> Function(Dish dish, DateTime date) onAddDishToDate;
  final Future<void> Function(String dishId, DateTime date)
  onRemoveDishFromDate;
  final ValueChanged<Dish> onOpenDishDetail;

  @override
  State<PlannerPage> createState() => _PlannerPageState();
}

class _PlannerPageState extends State<PlannerPage> {
  static const String _checkedStorageKey = 'shopping_list_checked_v1';

  PlannerViewMode _viewMode = PlannerViewMode.week;
  late DateTime _selectedDate;
  late DateTime _focusedWeekStart;
  late DateTime _focusedMonth;
  Map<String, Set<String>> _checkedItemsByWeek = {};

  @override
  void initState() {
    super.initState();
    final today = MealPlanUtils.dateOnly(DateTime.now());
    _selectedDate = today;
    _focusedWeekStart = MealPlanUtils.weekStart(today);
    _focusedMonth = DateTime(today.year, today.month, 1);
    _loadCheckedItems();
  }

  Future<void> _loadCheckedItems() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_checkedStorageKey);
      if (raw == null || raw.isEmpty || !mounted) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      final loaded = <String, Set<String>>{};
      for (final entry in decoded.entries) {
        if (entry.value is List) {
          loaded[entry.key] = Set<String>.from(
            (entry.value as List).whereType<String>(),
          );
        }
      }
      if (!mounted) return;
      setState(() {
        _checkedItemsByWeek = loaded;
      });
    } catch (_) {
      // Ignore corrupted or unavailable preferences
    }
  }

  Future<void> _saveCheckedItems() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = <String, List<String>>{};
      for (final entry in _checkedItemsByWeek.entries) {
        if (entry.value.isNotEmpty) {
          encoded[entry.key] = entry.value.toList();
        }
      }
      await prefs.setString(_checkedStorageKey, jsonEncode(encoded));
    } catch (_) {
      // Ignore persistence errors
    }
  }

  void _toggleShoppingItem(String weekKey, String itemKey) {
    setState(() {
      final set = _checkedItemsByWeek.putIfAbsent(weekKey, () => <String>{});
      if (!set.remove(itemKey)) {
        set.add(itemKey);
      }
    });
    _saveCheckedItems();
  }

  void _clearCheckedForWeek(String weekKey) {
    setState(() {
      _checkedItemsByWeek.remove(weekKey);
    });
    _saveCheckedItems();
  }

  List<Dish> _dishesForDate(DateTime date) {
    final ids = widget.mealPlan[MealPlanUtils.dateKey(date)] ?? const [];
    if (ids.isEmpty) return const [];
    final byId = {for (final dish in widget.dishes) dish.id: dish};
    return ids.map((id) => byId[id]).whereType<Dish>().toList();
  }

  void _jumpToToday() {
    final today = MealPlanUtils.dateOnly(DateTime.now());
    setState(() {
      _selectedDate = today;
      _focusedWeekStart = MealPlanUtils.weekStart(today);
      _focusedMonth = DateTime(today.year, today.month, 1);
    });
  }

  Future<void> _pickDishForDate(DateTime date) async {
    if (widget.dishes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Füge zuerst ein Gericht hinzu, um es einzuplanen.'),
        ),
      );
      return;
    }

    final existingIds =
        (widget.mealPlan[MealPlanUtils.dateKey(date)] ?? const []).toSet();
    final selected = await showModalBottomSheet<Dish>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) {
        var query = '';
        return StatefulBuilder(
          builder: (context, setModalState) {
            final trimmed = query.trim().toLowerCase();
            final filtered = trimmed.isEmpty
                ? widget.dishes
                : widget.dishes.where((dish) {
                    final haystack = [
                      dish.title,
                      dish.description,
                      ...dish.tags,
                    ].join(' ').toLowerCase();
                    return haystack.contains(trimmed);
                  }).toList();

            return DraggableScrollableSheet(
              initialChildSize: 0.72,
              minChildSize: 0.45,
              maxChildSize: 0.92,
              expand: false,
              builder: (context, scrollController) {
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 12, bottom: 8),
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: Theme.of(
                            context,
                          ).colorScheme.onSurfaceVariant.withAlpha(120),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Gericht für ${MealPlanUtils.formatShortDate(date)}',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                      child: TextField(
                        decoration: const InputDecoration(
                          hintText: 'Gericht suchen...',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (value) =>
                            setModalState(() => query = value),
                      ),
                    ),
                    Expanded(
                      child: filtered.isEmpty
                          ? const Center(
                              child: Text('Keine passenden Gerichte gefunden.'),
                            )
                          : ListView.builder(
                              controller: scrollController,
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final dish = filtered[index];
                                final alreadyPlanned = existingIds.contains(
                                  dish.id,
                                );
                                return ListTile(
                                  leading: _buildDishThumbnail(context, dish),
                                  title: Text(
                                    dish.title,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: dish.tags.isNotEmpty
                                      ? Text(
                                          dish.tags.join(' • '),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        )
                                      : null,
                                  trailing: alreadyPlanned
                                      ? Icon(
                                          Icons.check_circle,
                                          color: Theme.of(
                                            context,
                                          ).colorScheme.primary,
                                        )
                                      : const Icon(Icons.add),
                                  onTap: () =>
                                      Navigator.of(sheetContext).pop(dish),
                                );
                              },
                            ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );

    if (selected != null && mounted) {
      await widget.onAddDishToDate(selected, date);
    }
  }

  Widget _buildDishThumbnail(BuildContext context, Dish dish) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Widget fallback() => Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF333344) : const Color(0xFFE5E7EB),
        borderRadius: BorderRadius.circular(10),
      ),
      child: const Icon(Icons.restaurant, size: 22),
    );

    if (dish.localImagePath != null && File(dish.localImagePath!).existsSync()) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.file(
          File(dish.localImagePath!),
          width: 44,
          height: 44,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback(),
        ),
      );
    }
    if (dish.imageUrl.trim().isNotEmpty) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Image.network(
          dish.imageUrl,
          headers: RecipeUrlImporter.imageRequestHeaders,
          width: 44,
          height: 44,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => fallback(),
        ),
      );
    }
    return fallback();
  }

  Widget _buildDayCard(
    BuildContext context,
    DateTime date, {
    bool compactWhenEmpty = false,
  }) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final today = MealPlanUtils.dateOnly(DateTime.now());
    final isToday = MealPlanUtils.isSameDay(date, today);
    final plannedDishes = _dishesForDate(date);
    final cardColor = isDark
        ? const Color(0xFF252532)
        : const Color(0xFFF3F4F6);
    final mutedColor = isDark
        ? const Color(0xFF9A9AA8)
        : const Color(0xFF666670);

    if (compactWhenEmpty && plannedDishes.isEmpty) {
      final compactCardColor = isDark
          ? const Color(0xFF1F1F29)
          : const Color(0xFFF6F7F8);
      final dimmedTextColor = isDark
          ? const Color(0xFF7D7D8C)
          : const Color(0xFF8A8A94);

      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: compactCardColor,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: isToday
                ? BorderSide(
                    color: theme.colorScheme.primary.withValues(alpha: 0.45),
                    width: 1.2,
                  )
                : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _pickDishForDate(date),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 40),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: Row(
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Flexible(
                          child: Text(
                            MealPlanUtils.formatFullDayHeader(date),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                              color: isToday
                                  ? theme.colorScheme.primary
                                        .withValues(alpha: 0.8)
                                  : dimmedTextColor,
                            ),
                          ),
                        ),
                        if (isToday) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 1,
                            ),
                            decoration: BoxDecoration(
                              color: theme.colorScheme.primary.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              'Heute',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.85,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: Center(
                      child: Icon(
                        Icons.add_circle_outline,
                        size: 19,
                        color: dimmedTextColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: cardColor,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: isToday
              ? BorderSide(
                  color: theme.colorScheme.primary.withValues(alpha: 0.7),
                  width: 1.4,
                )
              : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 8, 6),
            child: Row(
              children: [
                Text(
                  MealPlanUtils.formatFullDayHeader(date),
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isToday ? theme.colorScheme.primary : null,
                  ),
                ),
                if (isToday) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      'Heute',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: theme.colorScheme.primary,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                IconButton(
                  tooltip: 'Gericht einplanen',
                  icon: const Icon(Icons.add_circle_outline, size: 22),
                  visualDensity: VisualDensity.compact,
                  onPressed: () => _pickDishForDate(date),
                ),
              ],
            ),
          ),
          if (plannedDishes.isEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Text(
                'Noch nichts geplant',
                style: TextStyle(fontSize: 13, color: mutedColor),
              ),
            )
          else
            Column(
              children: [
                for (int i = 0; i < plannedDishes.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      thickness: 0.8,
                      indent: 16,
                      endIndent: 16,
                      color: isDark
                          ? Colors.white.withValues(alpha: 0.08)
                          : Colors.black.withValues(alpha: 0.07),
                    ),
                  ListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.fromLTRB(16, 2, 8, 6),
                    leading: _buildDishThumbnail(context, plannedDishes[i]),
                    title: Text(
                      plannedDishes[i].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    subtitle: plannedDishes[i].tags.isNotEmpty
                        ? Text(
                            plannedDishes[i].tags.join(' • '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: mutedColor),
                          )
                        : null,
                    trailing: IconButton(
                      tooltip: 'Aus Plan entfernen',
                      icon: const Icon(Icons.close, size: 20),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => widget.onRemoveDishFromDate(
                        plannedDishes[i].id,
                        date,
                      ),
                    ),
                    onTap: () => widget.onOpenDishDetail(plannedDishes[i]),
                  ),
                ],
              ],
            ),
        ],
      ),
      ),
    );
  }

  Widget _buildWeekView(BuildContext context) {
    final today = MealPlanUtils.dateOnly(DateTime.now());
    final currentWeekStart = MealPlanUtils.weekStart(today);
    final isCurrentWeek = MealPlanUtils.isSameDay(
      _focusedWeekStart,
      currentWeekStart,
    );
    final weekEnd = _focusedWeekStart.add(const Duration(days: 6));
    final kw = MealPlanUtils.isoWeekNumber(_focusedWeekStart);
    final days = List.generate(
      7,
      (index) => _focusedWeekStart.add(Duration(days: index)),
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
          child: Row(
            children: [
              IconButton(
                tooltip: 'Vorherige Woche',
                icon: const Icon(Icons.chevron_left),
                onPressed: () {
                  setState(() {
                    _focusedWeekStart = _focusedWeekStart.subtract(
                      const Duration(days: 7),
                    );
                  });
                },
              ),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      'KW $kw • ${MealPlanUtils.formatDayMonth(_focusedWeekStart)} – ${MealPlanUtils.formatDayMonth(weekEnd)}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (!isCurrentWeek)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: _jumpToToday,
                        child: const Text('Zur aktuellen Woche'),
                      ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Nächste Woche',
                icon: const Icon(Icons.chevron_right),
                onPressed: () {
                  setState(() {
                    _focusedWeekStart = _focusedWeekStart.add(
                      const Duration(days: 7),
                    );
                  });
                },
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
            children: [
              ...days.map(
                (day) => _buildDayCard(context, day, compactWhenEmpty: true),
              ),
              const SizedBox(height: 12),
              _buildShoppingListSection(context, days),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildShoppingListSection(BuildContext context, List<DateTime> days) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final cardColor = isDark
        ? const Color(0xFF252532)
        : const Color(0xFFF3F4F6);
    final mutedColor = isDark
        ? const Color(0xFF9A9AA8)
        : const Color(0xFF666670);

    final weekDishes = <Dish>[];
    for (final day in days) {
      weekDishes.addAll(_dishesForDate(day));
    }

    final result = ShoppingListParser.buildShoppingList(weekDishes);
    final weekKey = MealPlanUtils.dateKey(_focusedWeekStart);
    final checkedSet = _checkedItemsByWeek[weekKey] ?? const <String>{};
    final checkedCount = result.items
        .where((item) => checkedSet.contains(item.key))
        .length;

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
      ),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.shopping_cart_outlined,
                size: 20,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Einkaufsliste',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (result.items.isNotEmpty) ...[
                Text(
                  checkedCount > 0
                      ? '$checkedCount/${result.items.length}'
                      : '${result.items.length}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: mutedColor,
                  ),
                ),
                const SizedBox(width: 4),
                if (checkedCount > 0)
                  IconButton(
                    tooltip: 'Alle Häkchen entfernen',
                    icon: Icon(Icons.restart_alt, size: 20, color: mutedColor),
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints.tightFor(
                      width: 34,
                      height: 34,
                    ),
                    onPressed: () => _clearCheckedForWeek(weekKey),
                  ),
                IconButton(
                  tooltip: 'Einkaufsliste kopieren',
                  icon: Icon(Icons.copy_outlined, size: 19, color: mutedColor),
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints.tightFor(
                    width: 34,
                    height: 34,
                  ),
                  onPressed: () async {
                    final text = ShoppingListParser.formatForClipboard(
                      result.items,
                      checkedKeys: checkedSet,
                    );
                    await Clipboard.setData(ClipboardData(text: text));
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Einkaufsliste kopiert')),
                    );
                  },
                ),
              ],
            ],
          ),
          const SizedBox(height: 6),
          if (weekDishes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'Plane Gerichte für diese Woche ein, um automatisch eine Einkaufsliste zu erstellen.',
                style: TextStyle(fontSize: 13.5, color: mutedColor),
              ),
            )
          else if (result.items.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 4),
              child: Text(
                'Keine Zutaten erkannt. Füge in der Beschreibung einen Abschnitt „Zutaten“ mit Stichpunkten hinzu.',
                style: TextStyle(fontSize: 13.5, color: mutedColor),
              ),
            )
          else ...[
            for (var i = 0; i < result.items.length; i++) ...[
              if (i > 0)
                Divider(
                  height: 1,
                  color: theme.dividerColor.withValues(alpha: 0.14),
                ),
              _buildShoppingListRow(
                context,
                item: result.items[i],
                isChecked: checkedSet.contains(result.items[i].key),
                mutedColor: mutedColor,
                onTap: () => _toggleShoppingItem(weekKey, result.items[i].key),
              ),
            ],
            if (result.dishesWithoutIngredients.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Ohne erkannte Zutaten: ${result.dishesWithoutIngredients.join(', ')}',
                style: TextStyle(fontSize: 12, color: mutedColor),
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildShoppingListRow(
    BuildContext context, {
    required ShoppingListItem item,
    required bool isChecked,
    required Color mutedColor,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: isChecked,
                onChanged: (_) => onTap(),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.displayText,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w500,
                      color: isChecked
                          ? mutedColor
                          : theme.colorScheme.onSurface,
                      decoration: isChecked
                          ? TextDecoration.lineThrough
                          : TextDecoration.none,
                    ),
                  ),
                  Text(
                    item.dishTitles.join(', '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: mutedColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMonthView(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final today = MealPlanUtils.dateOnly(DateTime.now());
    final isCurrentMonth =
        _focusedMonth.year == today.year && _focusedMonth.month == today.month;

    final firstOfMonth = DateTime(_focusedMonth.year, _focusedMonth.month, 1);
    final daysInMonth = DateTime(
      _focusedMonth.year,
      _focusedMonth.month + 1,
      0,
    ).day;
    final leadingEmpty = firstOfMonth.weekday - 1; // Monday = 0
    final totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;

    final cardColor = isDark
        ? const Color(0xFF252532)
        : const Color(0xFFF3F4F6);
    final mutedColor = isDark
        ? const Color(0xFF9A9AA8)
        : const Color(0xFF666670);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Vorheriger Monat',
              icon: const Icon(Icons.chevron_left),
              onPressed: () {
                setState(() {
                  _focusedMonth = DateTime(
                    _focusedMonth.year,
                    _focusedMonth.month - 1,
                    1,
                  );
                });
              },
            ),
            Expanded(
              child: Column(
                children: [
                  Text(
                    MealPlanUtils.formatMonthYear(_focusedMonth),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (!isCurrentMonth)
                    TextButton(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: _jumpToToday,
                      child: const Text('Zum aktuellen Monat'),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Nächster Monat',
              icon: const Icon(Icons.chevron_right),
              onPressed: () {
                setState(() {
                  _focusedMonth = DateTime(
                    _focusedMonth.year,
                    _focusedMonth.month + 1,
                    1,
                  );
                });
              },
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.fromLTRB(10, 12, 10, 10),
          decoration: BoxDecoration(
            color: cardColor,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Column(
            children: [
              Row(
                children: MealPlanUtils.weekdayShortNames
                    .map(
                      (dayName) => Expanded(
                        child: Text(
                          dayName,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: mutedColor,
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
              const SizedBox(height: 8),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: totalCells,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 7,
                  mainAxisSpacing: 4,
                  crossAxisSpacing: 4,
                  childAspectRatio: 1,
                ),
                itemBuilder: (context, index) {
                  final dayNumber = index - leadingEmpty + 1;
                  if (dayNumber < 1 || dayNumber > daysInMonth) {
                    return const SizedBox.shrink();
                  }
                  final cellDate = DateTime(
                    _focusedMonth.year,
                    _focusedMonth.month,
                    dayNumber,
                  );
                  final isSelected = MealPlanUtils.isSameDay(
                    cellDate,
                    _selectedDate,
                  );
                  final isToday = MealPlanUtils.isSameDay(cellDate, today);
                  final count = _dishesForDate(cellDate).length;

                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      setState(() {
                        _selectedDate = cellDate;
                        _focusedWeekStart = MealPlanUtils.weekStart(cellDate);
                      });
                    },
                    child: Container(
                      decoration: BoxDecoration(
                        color: isSelected
                            ? theme.colorScheme.primary
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: !isSelected && isToday
                            ? Border.all(
                                color: theme.colorScheme.primary,
                                width: 1.4,
                              )
                            : null,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '$dayNumber',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: isSelected || isToday
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: isSelected
                                  ? theme.colorScheme.onPrimary
                                  : null,
                            ),
                          ),
                          const SizedBox(height: 2),
                          if (count > 0)
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? theme.colorScheme.onPrimary
                                    : theme.colorScheme.primary,
                                shape: BoxShape.circle,
                              ),
                            )
                          else
                            const SizedBox(height: 6),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        _buildDayCard(context, _selectedDate),
      ],
    );
  }

  Widget _buildViewModeToggle(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final trackColor = isDark
        ? const Color(0xFF252532)
        : const Color(0xFFECEEF1);
    final activePillColor = isDark
        ? theme.colorScheme.primary.withValues(alpha: 0.26)
        : Colors.white;
    final activeContentColor = isDark
        ? const Color(0xFF8CE691)
        : const Color(0xFF246B29);
    final inactiveContentColor = isDark
        ? const Color(0xFF9A9AA8)
        : const Color(0xFF666670);

    Widget buildOption({
      required PlannerViewMode mode,
      required String label,
      required IconData icon,
    }) {
      final isSelected = _viewMode == mode;
      return Expanded(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            if (_viewMode != mode) {
              setState(() => _viewMode = mode);
            }
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
            decoration: BoxDecoration(
              color: isSelected ? activePillColor : Colors.transparent,
              borderRadius: BorderRadius.circular(11),
              boxShadow: isSelected && !isDark
                  ? [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.07),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ]
                  : null,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: isSelected ? activeContentColor : inactiveContentColor,
                ),
                const SizedBox(width: 8),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? activeContentColor
                        : inactiveContentColor,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: trackColor,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          buildOption(
            mode: PlannerViewMode.week,
            label: 'Woche',
            icon: Icons.view_week_outlined,
          ),
          buildOption(
            mode: PlannerViewMode.month,
            label: 'Monat',
            icon: Icons.calendar_month_outlined,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: _buildViewModeToggle(context),
        ),
        Expanded(
          child: _viewMode == PlannerViewMode.week
              ? _buildWeekView(context)
              : _buildMonthView(context),
        ),
      ],
    );
  }
}
