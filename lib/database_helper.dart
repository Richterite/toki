import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Bump whenever assets/dictionary.db is regenerated so installed copies get replaced.
const int kBundledDbVersion = 2;

const _assetPath = 'assets/dictionary.db';
const _dbName = 'dictionary.db';

class DatabaseHelper {
  /// Returns a filesystem path to an up-to-date dictionary, copying the asset if needed.
  ///
  /// The copy is atomic: bytes go to `dictionary.db.tmp`, which is renamed over
  /// `dictionary.db`; the version marker is written last, so an interrupted copy
  /// is simply redone on the next launch.
  static Future<String> ensureDatabase() async {
    final dir = await getApplicationSupportDirectory();
    final db = File('${dir.path}/$_dbName');
    final marker = File('${dir.path}/$_dbName.version');

    if (await db.exists() && await _readVersion(marker) == kBundledDbVersion) {
      return db.path;
    }

    final tmp = File('${db.path}.tmp');
    if (await tmp.exists()) await tmp.delete();

    final data = await rootBundle.load(_assetPath);
    await tmp.writeAsBytes(
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      flush: true,
    );
    await tmp.rename(db.path);
    await marker.writeAsString('$kBundledDbVersion', flush: true);
    return db.path;
  }

  static Future<int?> _readVersion(File marker) async {
    if (!await marker.exists()) return null;
    return int.tryParse((await marker.readAsString()).trim());
  }
}
