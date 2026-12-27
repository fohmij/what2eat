import 'dart:io';
import 'dart:typed_data' show BytesBuilder;
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:what2eat/dish_backup.dart';
import 'package:what2eat/models/dish.dart';
import 'package:what2eat/models/meal_plan.dart';

Future<void> _checkPhoto(Uint8List data) async {
  final codec = await ui.instantiateImageCodec(data, targetWidth: 32);
  try {
    final frame = await codec.getNextFrame();
    frame.image.dispose();
  } finally {
    codec.dispose();
  }
}

Future<Uint8List?> _download(String url) async {
  final client = HttpClient();
  Future<Uint8List?> fetch() async {
    final request = await client.getUrl(Uri.parse(url));
    final response = await request.close();
    if (response.statusCode != 200) return null;
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response) {
      if (bytes.length + chunk.length > maxPhotoBytes) return null;
      bytes.add(chunk);
    }
    final photo = bytes.takeBytes();
    await _checkPhoto(photo);
    return photo;
  }

  try {
    return await fetch().timeout(const Duration(seconds: 10));
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

class BackupPage extends StatefulWidget {
  const BackupPage({
    super.key,
    required this.dishes,
    required this.mealPlan,
    required this.onRestore,
  });
  final List<Dish> dishes;
  final MealPlanMap mealPlan;
  final Future<void> Function(List<Dish>, MealPlanMap) onRestore;

  @override
  State<BackupPage> createState() => _BackupPageState();
}

class _BackupPageState extends State<BackupPage> {
  bool _busy = false;
  String? _message;

  Future<void> _run(Future<String?> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      _message = await action();
    } on BackupError catch (error) {
      _message = error.message;
    } catch (_) {
      _message =
          'Backup fehlgeschlagen. Prüfe die Datei und den freien Speicherplatz.';
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String body, String label) async {
    if (!mounted) return false;
    return await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: Text(title),
            content: Text(body),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Abbrechen'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(label),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<String?> _export() async {
    final backup = await DishBackup.collect(
      widget.dishes,
      _download,
      mealPlan: widget.mealPlan,
    );
    if (backup.linksOnly > 0 &&
        !await _confirm(
          'Webbilder fehlen',
          'Bei ${backup.linksOnly} Gerichten konnte nur der Bildlink gesichert werden. Trotzdem speichern?',
          'Speichern',
        )) {
      return null;
    }
    for (final photo in backup.photos) {
      await _checkPhoto(photo);
    }
    final bytes = await compute(_encode, backup);
    final stamp = DateTime.now()
        .toIso8601String()
        .split('.')
        .first
        .replaceAll(':', '-');
    final path = await FilePicker.platform.saveFile(
      dialogTitle: 'Backup speichern',
      fileName: 'What2Eat-$stamp.zip',
      bytes: bytes,
    );
    return path == null
        ? null
        : 'Backup gespeichert. Gerichte: ${backup.dishes.length}.';
  }

  static Uint8List _encode(DishBackup backup) => backup.encode();

  Future<String?> _import() async {
    final selection = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['zip'],
    );
    if (selection == null) return null;
    final file = File(selection.files.single.path!);
    if (await file.length() > maxBackupBytes) {
      throw const BackupError('Das Backup ist größer als 100 MB.');
    }
    final DishBackup backup;
    try {
      backup = await compute(DishBackup.decode, await file.readAsBytes());
      for (final photo in backup.photos) {
        await _checkPhoto(photo);
      }
    } catch (_) {
      throw const BackupError('Ungültiges oder beschädigtes What2Eat-Backup.');
    }
    final ids = widget.dishes.map((d) => d.id).toSet();
    final count = backup.dishes.where((d) => ids.contains(d.id)).length;
    if (!await _confirm(
      'Backup wiederherstellen?',
      'Neue Gerichte: ${backup.dishes.length - count}\n'
          'Vorhandene Gerichte, die durch die gesicherte Version ersetzt werden: $count\n\n'
          'Alle anderen Gerichte bleiben erhalten.',
      'Wiederherstellen',
    )) {
      return null;
    }
    await backup.restore(
      await getApplicationDocumentsDirectory(),
      widget.onRestore,
    );
    return 'Backup wiederhergestellt. Gerichte: ${backup.dishes.length}.';
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Externes Backup')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Speichere Namen, Beschreibungen, Tags und Fotos als ZIP-Datei. Wähle im Dateidialog einen Ordner oder einen verfügbaren Cloud-Speicher.',
          ),
          const SizedBox(height: 16),
          ListTile(
            leading: const Icon(Icons.save_alt),
            title: const Text('Backup erstellen'),
            subtitle: Text('Gerichte: ${widget.dishes.length}'),
            onTap: _busy || widget.dishes.isEmpty ? null : () => _run(_export),
          ),
          ListTile(
            leading: const Icon(Icons.restore),
            title: const Text('Backup wiederherstellen'),
            subtitle: const Text('What2Eat-ZIP auswählen'),
            onTap: _busy ? null : () => _run(_import),
          ),
          const SizedBox(height: 16),
          if (_busy) const LinearProgressIndicator(),
          if (_message != null) Text(_message!),
          const SizedBox(height: 24),
          Text(
            'Die Datei ist unverschlüsselt. Maximal 100 MB pro Backup und 16 MB pro Foto. Webbilder werden beim Export erneut abgerufen.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    ),
  );
}
