import 'dart:convert';

import 'package:powersync/powersync.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/config.dart';

class SupabaseConnector extends PowerSyncBackendConnector {
  SupabaseClient get _client => Supabase.instance.client;

  @override
  Future<PowerSyncCredentials?> fetchCredentials() async {
    var session = _client.auth.currentSession;
    if (session == null) return null;
    if (session.isExpired) {
      session = (await _client.auth.refreshSession()).session;
      if (session == null) return null;
    }
    return PowerSyncCredentials(
      endpoint: AppConfig.powersyncUrl,
      token: session.accessToken,
    );
  }

  @override
  Future<void> uploadData(PowerSyncDatabase database) async {
    final tx = await database.getNextCrudTransaction();
    if (tx == null) return;
    for (final op in tx.crud) {
      try {
        final table = _client.from(op.table);
        switch (op.op) {
          case UpdateType.put:
            await table.upsert({...?op.opData, 'id': op.id});
          case UpdateType.patch:
            await table.update(op.opData!).eq('id', op.id);
          case UpdateType.delete:
            await table.delete().eq('id', op.id);
        }
      } on PostgrestException catch (e) {
        final code = e.code ?? '';
        // أخطاء لن تنجح بإعادة المحاولة: نسجلها ولا نعلّق الطابور.
        final fatal =
            code.startsWith('22') || code.startsWith('23') || code == '42501';
        if (!fatal) rethrow;
        await database.execute(
          'INSERT INTO sync_errors(id, table_name, row_id, message, payload, created_at) '
          "VALUES(uuid(), ?, ?, ?, ?, datetime('now'))",
          [op.table, op.id, e.message, jsonEncode(op.opData)],
        );
      }
    }
    await tx.complete();
  }
}
