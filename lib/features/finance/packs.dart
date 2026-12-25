import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/packs.dart';
import 'price_setup.dart';

/// يضيف حزمة الاختصاص (إن نقص منها شيء) ويعرض زر تعبئة الأسعار.
Future<void> addSpecialtyPack(
  BuildContext context,
  Clinic clinic,
  String specialty,
) async {
  final app = AppScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final me = await app.clinic.watchMe(app.userId).first;
  // المالية ليست للسكرتارية.
  if (me == null || me.role == 'secretary') return;
  final added = await app.finance.addPack(clinic.id, specialty);
  if (added == 0) return;
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 6),
      content: Text('أُضيف {0} علاج مع المواد'.trp([added])),
      action: SnackBarAction(
        label: 'تعبئة الأسعار'.tr,
        onPressed: () => navigator.push<void>(
          MaterialPageRoute(builder: (_) => PriceSetupScreen(clinic: clinic)),
        ),
      ),
    ),
  );
}

/// لمن اختار اختصاصه سابقاً: اختيار الحزمة من قائمة.
Future<void> pickSpecialtyPack(BuildContext context, Clinic clinic) async {
  final specialty = await showDialog<String>(
    context: context,
    builder: (context) => SimpleDialog(
      title: Text('اختر الاختصاص'.tr),
      children: [
        for (final s in specialtyPacks.keys)
          SimpleDialogOption(
            onPressed: () => Navigator.pop(context, s),
            child: Text(s),
          ),
      ],
    ),
  );
  if (specialty != null && context.mounted) {
    await addSpecialtyPack(context, clinic, specialty);
  }
}
