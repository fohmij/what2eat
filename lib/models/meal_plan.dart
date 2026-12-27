import 'dart:convert';

typedef MealPlanMap = Map<String, List<String>>;

class MealPlanUtils {
  static const List<String> weekdayNames = [
    'Montag',
    'Dienstag',
    'Mittwoch',
    'Donnerstag',
    'Freitag',
    'Samstag',
    'Sonntag',
  ];

  static const List<String> weekdayShortNames = [
    'Mo',
    'Di',
    'Mi',
    'Do',
    'Fr',
    'Sa',
    'So',
  ];

  static const List<String> monthNames = [
    'Januar',
    'Februar',
    'März',
    'April',
    'Mai',
    'Juni',
    'Juli',
    'August',
    'September',
    'Oktober',
    'November',
    'Dezember',
  ];

  static DateTime dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  static String dateKey(DateTime date) {
    final y = date.year.toString().padLeft(4, '0');
    final m = date.month.toString().padLeft(2, '0');
    final d = date.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? parseDateKey(String key) {
    final parts = key.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  static DateTime weekStart(DateTime date) {
    final normalized = dateOnly(date);
    return normalized.subtract(Duration(days: normalized.weekday - 1));
  }

  static int isoWeekNumber(DateTime date) {
    final thursday = weekStart(date).add(const Duration(days: 3));
    final firstJan = DateTime(thursday.year, 1, 1);
    final diffDays = thursday.difference(firstJan).inDays;
    return (diffDays ~/ 7) + 1;
  }

  static String formatDayMonth(DateTime date) {
    final d = date.day.toString().padLeft(2, '0');
    final m = date.month.toString().padLeft(2, '0');
    return '$d.$m.';
  }

  static String formatShortDate(DateTime date) {
    return '${weekdayShortNames[date.weekday - 1]}, ${formatDayMonth(date)}';
  }

  static String formatFullDayHeader(DateTime date) {
    return '${weekdayNames[date.weekday - 1]}, ${formatDayMonth(date)}';
  }

  static String formatMonthYear(DateTime date) {
    return '${monthNames[date.month - 1]} ${date.year}';
  }

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static String encodeToString(MealPlanMap plan) => jsonEncode(plan);

  static MealPlanMap decodeFromDynamic(dynamic raw) {
    if (raw is! Map) return {};
    final result = <String, List<String>>{};
    for (final entry in raw.entries) {
      final key = entry.key;
      final value = entry.value;
      if (key is! String || parseDateKey(key) == null || value is! List) {
        continue;
      }
      final ids = <String>[];
      for (final item in value) {
        if (item is String && item.trim().isNotEmpty && !ids.contains(item)) {
          ids.add(item);
        }
      }
      if (ids.isNotEmpty) {
        result[key] = ids;
      }
    }
    return result;
  }

  static MealPlanMap decodeFromString(String? raw) {
    if (raw == null || raw.trim().isEmpty) return {};
    try {
      return decodeFromDynamic(jsonDecode(raw));
    } catch (_) {
      return {};
    }
  }

  static MealPlanMap mergePlans(MealPlanMap existing, MealPlanMap incoming) {
    final merged = <String, List<String>>{
      for (final entry in existing.entries) entry.key: [...entry.value],
    };
    for (final entry in incoming.entries) {
      final list = merged.putIfAbsent(entry.key, () => []);
      for (final id in entry.value) {
        if (!list.contains(id)) {
          list.add(id);
        }
      }
    }
    return merged;
  }
}
