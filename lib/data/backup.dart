import '../core/i18n.dart';

import 'dart:convert';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:powersync/powersync.dart';
import 'package:share_plus/share_plus.dart';

import 'local/powersync_schema.dart';

const _marker = 'my-secret-clinic-backup';
const _skip = {'sync_errors', 'file_deletions'};

/// أسماء الأعمدة المسموحة لكل جدول (من المخطط فقط، لا من الملف).
Map<String, List<String>> get _tables => {
  for (final t in powersyncSchema.tables)
    if (!_skip.contains(t.name))
      t.name: ['id', for (final c in t.columns) c.name],
};

Future<void> exportBackup(PowerSyncDatabase db) async {
  final data = <String, Object>{};
  for (final table in _tables.keys) {
    data[table] = [
      for (final row in await db.getAll('SELECT * FROM $table'))
        Map<String, Object?>.from(row),
    ];
  }
  final bytes = utf8.encode(jsonEncode({'type': _marker, 'tables': data}));
  final day = DateTime.now().toIso8601String().substring(0, 10);
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'application/json')],
      fileNameOverrides: ['clinic backup $day.json'],
    ),
  );
}

/// يستبدل كل البيانات الحالية بمحتوى الملف (الكل أو لا شيء).
Future<void> importBackup(PowerSyncDatabase db, String content) async {
  final json = jsonDecode(content);
  if (json is! Map || json['type'] != _marker) {
    throw FormatException('الملف ليس نسخة احتياطية لهذا التطبيق'.tr);
  }
  final data = json['tables'] as Map;
  if ((data['clinics'] as List?)?.isEmpty ?? true) {
    throw FormatException('النسخة فارغة'.tr);
  }
  await db.writeTransaction((tx) async {
    for (final MapEntry(key: table, value: columns) in _tables.entries) {
      await tx.execute('DELETE FROM $table');
      final marks = List.filled(columns.length, '?').join(', ');
      for (final row in (data[table] as List?) ?? const []) {
        await tx.execute(
          'INSERT INTO $table(${columns.join(', ')}) VALUES($marks)',
          [for (final c in columns) (row as Map)[c]],
        );
      }
    }
  });
}

/// يختار ملف النسخة ويستعيده بعد التأكيد.
Future<void> pickAndRestore(BuildContext context, PowerSyncDatabase db) async {
  final messenger = ScaffoldMessenger.of(context);
  final file = await openFile(
    acceptedTypeGroups: const [
      XTypeGroup(
        label: 'backup',
        extensions: ['json'],
        mimeTypes: ['application/json', 'application/octet-stream'],
        uniformTypeIdentifiers: ['public.json'],
      ),
    ],
  );
  if (file == null || !context.mounted) return;
  final sure = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('استعادة النسخة؟'.tr),
      content: Text('ستُستبدل كل البيانات الحالية على هذا الجهاز.'.tr),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text('إلغاء'.tr),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text('استعادة'.tr),
        ),
      ],
    ),
  );
  if (sure != true) return;
  try {
    await importBackup(db, await file.readAsString());
    messenger.showSnackBar(SnackBar(content: Text('تمت الاستعادة'.tr)));
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('تعذرت الاستعادة: {0}'.trp([e]))),
    );
  }
}
