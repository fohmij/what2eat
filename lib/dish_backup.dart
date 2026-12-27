import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:what2eat/models/dish.dart';
import 'package:what2eat/models/meal_plan.dart';

const maxBackupBytes = 100 * 1024 * 1024;
const maxPhotoBytes = 16 * 1024 * 1024;
const _manifestLimit = 4 * 1024 * 1024;

class BackupError implements Exception {
  const BackupError(this.message);
  final String message;
}

class DishBackup {
  DishBackup._(this.dishes, this._photos, this.mealPlan);

  final List<Dish> dishes;
  final Map<String, Uint8List> _photos;
  final MealPlanMap mealPlan;

  int get linksOnly => dishes
      .where((d) => d.imageUrl.isNotEmpty && !_photos.containsKey(d.id))
      .length;

  static Future<DishBackup> collect(
    List<Dish> dishes,
    Future<Uint8List?> Function(String) download, {
    MealPlanMap mealPlan = const {},
  }) async {
    final photos = <String, Uint8List>{};
    var total = 0;
    for (final dish in dishes) {
      Uint8List? bytes;
      if (dish.localImagePath != null) {
        final file = File(dish.localImagePath!);
        if (!await file.exists() || await file.length() > maxPhotoBytes) {
          throw BackupError(
            'Foto zu „${dish.title}“ fehlt oder ist größer als 16 MB.',
          );
        }
        bytes = await file.readAsBytes();
      } else if (dish.imageUrl.isNotEmpty) {
        bytes = await download(dish.imageUrl);
      }
      if (bytes != null) {
        total += bytes.length;
        if (total > maxBackupBytes) {
          throw const BackupError('Das Backup ist größer als 100 MB.');
        }
        photos[dish.id] = bytes;
      }
    }
    return DishBackup._(
      dishes,
      photos,
      MealPlanUtils.decodeFromDynamic(mealPlan),
    );
  }

  Uint8List encode() {
    final zip = Archive();
    void add(String name, Uint8List bytes) {
      zip.add(
        ArchiveFile.bytes(name, bytes)..compression = CompressionType.none,
      );
    }

    final rows = <Map<String, dynamic>>[];
    for (final dish in dishes) {
      final photo = _photos[dish.id];
      final row = dish.toJson()..remove('localImagePath');
      if (photo != null) {
        final name = 'images/${rows.length}';
        add(name, photo);
        row['photo'] = name;
      }
      rows.add(row);
    }
    final payload = <String, dynamic>{'what2eat': 1, 'dishes': rows};
    if (mealPlan.isNotEmpty) {
      payload['mealPlan'] = mealPlan;
    }
    final manifest = utf8.encode(jsonEncode(payload));
    if (manifest.length > _manifestLimit) {
      throw const BackupError('Zu viele Textdaten für ein Backup.');
    }
    add('dishes.json', manifest);
    final data = ZipEncoder().encodeBytes(zip);
    if (data.length > maxBackupBytes) {
      throw const BackupError('Das Backup ist größer als 100 MB.');
    }
    return data;
  }

  static DishBackup decode(Uint8List bytes) {
    if (bytes.length > maxBackupBytes) {
      throw const BackupError('Das Backup ist größer als 100 MB.');
    }
    final zip = ZipDecoder().decodeBytes(bytes);
    Uint8List read(String name, int limit) {
      final file = zip.find(name);
      if (file == null ||
          !file.isFile ||
          file.isSymbolicLink ||
          file.compression != CompressionType.none ||
          file.size > limit) {
        throw const FormatException();
      }
      final data = file.content;
      if (data.isEmpty ||
          data.length != file.size ||
          getCrc32(data) != file.crc32) {
        throw const FormatException();
      }
      return data;
    }

    final doc = jsonDecode(utf8.decode(read('dishes.json', _manifestLimit)));
    if (doc is! Map || doc['what2eat'] != 1 || doc['dishes'] is! List) {
      throw const FormatException();
    }
    final dishes = <Dish>[];
    final ids = <String>{};
    final photos = <String, Uint8List>{};
    for (final row in doc['dishes'] as List) {
      if (row is! Map<String, dynamic> ||
          row.containsKey('localImagePath') ||
          row['tags'] is! List) {
        throw const FormatException();
      }
      final dish = Dish.fromJson(row);
      if (dish.id.trim().isEmpty ||
          !ids.add(dish.id) ||
          dish.title.trim().isEmpty) {
        throw const FormatException();
      }
      if (row['photo'] != null) {
        final name = 'images/${dishes.length}';
        if (row['photo'] != name) throw const FormatException();
        photos[dish.id] = read(name, maxPhotoBytes);
      }
      dishes.add(dish);
    }
    if (dishes.isEmpty || zip.length != photos.length + 1) {
      throw const FormatException();
    }
    final mealPlan = MealPlanUtils.decodeFromDynamic(doc['mealPlan']);
    return DishBackup._(dishes, photos, mealPlan);
  }

  // Never extract archive paths. Only commit after every image is ready.
  Future<void> restore(
    Directory root,
    Future<void> Function(List<Dish>, MealPlanMap) commit,
  ) async {
    final folder = await root.createTemp('restore-');
    try {
      final restored = <Dish>[];
      for (final dish in dishes) {
        final photo = _photos[dish.id];
        if (photo == null) {
          restored.add(dish);
          continue;
        }
        final file = File('${folder.path}/${restored.length}');
        await file.writeAsBytes(photo, flush: true);
        restored.add(
          Dish.fromJson({...dish.toJson(), 'localImagePath': file.path}),
        );
      }
      await commit(restored, mealPlan);
    } catch (_) {
      await folder.delete(recursive: true);
      rethrow;
    }
  }

  Iterable<Uint8List> get photos => _photos.values;
}
