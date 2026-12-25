import '../core/i18n.dart';

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

const _bucket = 'patient-files';

Uint8List? _compress(Uint8List input) {
  final decoded = img.decodeImage(input);
  if (decoded == null) return null;
  var image = img.bakeOrientation(decoded);
  if (image.width > 1600 || image.height > 1600) {
    image = image.width >= image.height
        ? img.copyResize(image, width: 1600)
        : img.copyResize(image, height: 1600);
  }
  return img.encodeJpg(image, quality: 75);
}

/// صور المرضى: تُضغط وتُحفظ محلياً (Base64 لتعمل على الويب أيضاً) ثم تُرفع.
class FileStore {
  FileStore(this._db);
  final PowerSyncDatabase _db;
  Timer? _timer;
  bool _running = false;

  void start() {
    _timer ??= Timer.periodic(const Duration(seconds: 30), (_) => sync());
    sync();
  }

  void stop() {
    _timer?.cancel();
    _timer = null;
  }

  Future<void> add({
    required String clinicId,
    required String patientId,
    required String category,
    required Uint8List original,
  }) async {
    final bytes = await compute(_compress, original);
    if (bytes == null) throw FormatException('صيغة الصورة غير مدعومة'.tr);
    final id = const Uuid().v4();
    final path = '$clinicId/$patientId/$id.jpg';
    await _db.writeTransaction((tx) async {
      await tx.execute(
        'INSERT INTO file_cache(id, data, uploaded) VALUES(?, ?, 0)',
        [id, base64Encode(bytes)],
      );
      await tx.execute(
        'INSERT INTO patient_files(id, clinic_id, patient_id, category, storage_path, '
        'size_bytes, created_at) VALUES(?, ?, ?, ?, ?, ?, ?)',
        [
          id,
          clinicId,
          patientId,
          category,
          path,
          bytes.length,
          DateTime.now().toUtc().toIso8601String(),
        ],
      );
    });
    unawaited(sync());
  }

  Future<Uint8List?> read(String id) async {
    final row = await _db.getOptional(
      'SELECT data FROM file_cache WHERE id = ?',
      [id],
    );
    return row == null ? null : base64Decode(row['data'] as String);
  }

  Future<void> delete(String id, String path) async {
    await _db.writeTransaction((tx) async {
      await tx.execute('DELETE FROM patient_files WHERE id = ?', [id]);
      await tx.execute('DELETE FROM file_cache WHERE id = ?', [id]);
      await tx.execute(
        'INSERT INTO file_deletions(id, storage_path) VALUES(?, ?)',
        [id, path],
      );
    });
    unawaited(sync());
  }

  Future<int> pendingUploads() async {
    final row = await _db.get(
      'SELECT count(*) AS n FROM file_cache WHERE uploaded = 0',
    );
    return row['n'] as int;
  }

  Future<void> sync() async {
    // غير متصل (ومنه النمط المحلي): لا نلمس Supabase.
    if (_running || !_db.currentStatus.connected) return;
    final client = Supabase.instance.client;
    if (client.auth.currentSession == null) return;
    _running = true;
    final storage = client.storage.from(_bucket);
    try {
      final uploads = await _db.getAll(
        'SELECT c.id, c.data, f.storage_path FROM file_cache c '
        'JOIN patient_files f ON f.id = c.id WHERE c.uploaded = 0',
      );
      for (final row in uploads) {
        await storage.uploadBinary(
          row['storage_path'] as String,
          base64Decode(row['data'] as String),
          fileOptions: const FileOptions(
            upsert: true,
            contentType: 'image/jpeg',
          ),
        );
        await _db.execute('UPDATE file_cache SET uploaded = 1 WHERE id = ?', [
          row['id'],
        ]);
      }

      for (final row in await _db.getAll('SELECT * FROM file_deletions')) {
        await storage.remove([row['storage_path'] as String]);
        await _db.execute('DELETE FROM file_deletions WHERE id = ?', [
          row['id'],
        ]);
      }

      // تنزيل صور الأجهزة الأخرى مسبقاً لتتوفر أوفلاين.
      final missing = await _db.getAll(
        'SELECT id, storage_path FROM patient_files '
        'WHERE id NOT IN (SELECT id FROM file_cache)',
      );
      for (final row in missing) {
        try {
          final bytes = await storage.download(row['storage_path'] as String);
          await _db.execute(
            'INSERT INTO file_cache(id, data, uploaded) VALUES(?, ?, 1)',
            [row['id'], base64Encode(bytes)],
          );
        } on StorageException {
          // لم يرفعها الجهاز الآخر بعد؛ نحاول لاحقاً.
        }
      }
    } catch (e) {
      debugPrint('file sync: $e');
    } finally {
      _running = false;
    }
  }
}
