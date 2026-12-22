import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:onschedule/services/storage_paths.dart';
import 'package:path/path.dart' as p;

void main() {
  test('new installations only use OnSchedule paths', () async {
    final root = await Directory.systemTemp.createTemp();
    addTearDown(() => root.delete(recursive: true));
    await copyLegacyStore(root);
    expect(instanceDirectory(root).path, p.join(root.path, 'OnSchedule'));
    expect(root.listSync(), isEmpty);
  });
  test('upgrade preserves original files and never overwrites newer data',
      () async {
    final root = await Directory.systemTemp.createTemp();
    addTearDown(() => root.delete(recursive: true));
    final old = await Directory(p.join(root.path, legacyBrand)).create();
    final attachments =
        await Directory(p.join(old.path, 'attachments')).create();
    await File(p.join(attachments.path, 'a.png')).writeAsBytes([1, 2, 3]);
    for (final name in [
      'tickflow.db',
      'tickflow.db-wal',
      'shared_preferences.json',
      'flutter_secure_storage.dat'
    ]) {
      await File(p.join(old.path, name)).writeAsString(name);
    }
    expect(instanceDirectory(root).path, old.path);
    await copyLegacyStore(root);
    final target = Directory(p.join(root.path, 'OnSchedule'));
    await copySettings(old, target);
    expect(File(p.join(target.path, 'attachments', 'a.png')).readAsBytesSync(),
        [1, 2, 3]);
    expect(File(p.join(target.path, 'onschedule.db-wal')).readAsStringSync(),
        'tickflow.db-wal');
    for (final name in [
      'onschedule.db',
      'shared_preferences.json',
      'flutter_secure_storage.dat'
    ]) {
      final file = File(p.join(target.path, name));
      expect(file.readAsStringSync(),
          name == 'onschedule.db' ? 'tickflow.db' : name);
      file.writeAsStringSync('new');
      await copyLegacyStore(root);
      await copySettings(old, target);
      expect(file.readAsStringSync(), 'new');
    }
    expect(File(p.join(old.path, 'tickflow.db')).readAsStringSync(),
        'tickflow.db');
  });
}
