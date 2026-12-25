import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/i18n.dart';
import '../../core/text_utils.dart';
import '../../core/theme.dart';
import '../../data/app_services.dart';
import '../../data/local/database.dart';
import '../../domain/layouts.dart';
import '../finance/export.dart';

/// محتوى تقرير جاهز للإرسال.
class ReportDraft {
  const ReportDraft({
    required this.doctorId,
    required this.day,
    required this.title,
    required this.content,
  });
  final String doctorId;
  final String day;
  final String title;
  final List<(String, String)> content;
}

/// قائمة طرق الإرسال: واتساب نصاً، أو صورة، أو PDF.
Future<void> showSendReport(
  BuildContext context, {
  required Clinic clinic,
  required Patient patient,
  required ReportDraft draft,
}) async {
  final app = AppScope.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context);
  final how = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.chat),
            title: Text('واتساب (نص)'.tr),
            subtitle: Text(patient.phone),
            onTap: () => Navigator.pop(context, 'wa'),
          ),
          ListTile(
            leading: const Icon(Icons.image),
            title: Text('إرسال كصورة'.tr),
            subtitle: Text('ويمكن إرفاق صور معها'.tr),
            onTap: () => Navigator.pop(context, 'image'),
          ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf),
            title: Text('مشاركة PDF'.tr),
            onTap: () => Navigator.pop(context, 'pdf'),
          ),
        ],
      ),
    ),
  );
  if (how == null) return;
  try {
    final doctors = await app.clinic.watchDoctors().first;
    final doctor =
        doctors
            .where((d) => d.id == draft.doctorId)
            .map((d) => d.fullName)
            .firstOrNull ??
        '';
    String text() => reportText(
      clinic: clinic.name,
      doctor: doctor,
      patient: patient.fullName,
      day: draft.day,
      title: draft.title,
      content: draft.content,
    );
    switch (how) {
      case 'image':
        await navigator.push<void>(
          MaterialPageRoute(
            builder: (_) => _ImagePreview(
              clinic: clinic,
              patient: patient,
              doctor: doctor,
              draft: draft,
            ),
          ),
        );
      case 'pdf':
        await exportTextPdf(text(), '${draft.title} ${draft.day}.pdf');
      default:
        final opened = await launchUrl(
          Uri.https(
            'wa.me',
            '/${waNumber(patient.phone, clinic.countryCode)}',
            {'text': text()},
          ),
          mode: LaunchMode.externalApplication,
        );
        if (!opened) {
          messenger.showSnackBar(SnackBar(content: Text('تعذر فتح واتساب'.tr)));
        }
    }
  } catch (e) {
    messenger.showSnackBar(
      SnackBar(content: Text('تعذرت المشاركة: {0}'.trp([e]))),
    );
  }
}

/// معاينة التقرير كصورة، مع صور اختيارية من ملف المريض أو الجهاز.
class _ImagePreview extends StatefulWidget {
  const _ImagePreview({
    required this.clinic,
    required this.patient,
    required this.doctor,
    required this.draft,
  });
  final Clinic clinic;
  final Patient patient;
  final String doctor;
  final ReportDraft draft;

  @override
  State<_ImagePreview> createState() => _ImagePreviewState();
}

class _ImagePreviewState extends State<_ImagePreview> {
  final _card = GlobalKey();
  final _photos = <Uint8List>[];
  bool _busy = false;

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('تعذرت المشاركة: {0}'.trp([e]))),
      );
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _fromDevice() => _run(() async {
    for (final picked in await ImagePicker().pickMultiImage()) {
      final bytes = await picked.readAsBytes();
      if (!mounted) return;
      setState(() => _photos.add(bytes));
    }
  });

  Future<void> _fromFile() => _run(() async {
    final app = AppScope.of(context);
    final files = await app.patients.watchFiles(widget.patient.id).first;
    final images = <Uint8List>[];
    for (final f in files) {
      final bytes = await app.files.read(f.id);
      if (bytes != null) images.add(bytes);
    }
    if (!mounted) return;
    if (images.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('لا توجد صور في ملف المريض'.tr)));
      return;
    }
    final chosen = await showDialog<Uint8List>(
      context: context,
      builder: (context) => SimpleDialog(
        title: Text('اختر صورة'.tr),
        children: [
          for (final bytes in images)
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, bytes),
              child: Image.memory(bytes, height: 120, cacheHeight: 240),
            ),
        ],
      ),
    );
    if (chosen != null && mounted) setState(() => _photos.add(chosen));
  });

  Future<void> _share() => _run(() async {
    final boundary =
        _card.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final image = await boundary.toImage(pixelRatio: 2.5);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    image.dispose();
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(data!.buffer.asUint8List(), mimeType: 'image/png'),
          for (final p in _photos) XFile.fromData(p, mimeType: 'image/jpeg'),
        ],
        fileNameOverrides: [
          'report ${widget.draft.day}.png',
          for (var i = 0; i < _photos.length; i++) 'photo ${i + 1}.jpg',
        ],
      ),
    );
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('إرسال كصورة'.tr)),
    body: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          RepaintBoundary(key: _card, child: _reportCard()),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: _busy ? null : _fromFile,
                icon: const Icon(Icons.folder_shared),
                label: Text('صورة من ملف المريض'.tr),
              ),
              OutlinedButton.icon(
                onPressed: _busy ? null : _fromDevice,
                icon: const Icon(Icons.add_photo_alternate),
                label: Text('صورة من الجهاز'.tr),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, p) in _photos.indexed)
                InputChip(
                  avatar: Image.memory(p, cacheHeight: 64),
                  label: Text('${i + 1}'),
                  onDeleted: () => setState(() => _photos.removeAt(i)),
                ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _busy ? null : _share,
            icon: const Icon(Icons.send),
            label: Text('إرسال'.tr),
          ),
        ],
      ),
    ),
  );

  /// ألوان ثابتة حتى تظهر الصورة واضحة حتى في الثيم الأسود.
  Widget _reportCard() {
    const ink = TextStyle(color: Color(0xFF14191B), fontSize: 15);
    final bold = ink.copyWith(fontWeight: FontWeight.bold);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.clinic.name,
              style: bold.copyWith(fontSize: 20, color: clinicTeal),
            ),
            Text(widget.draft.title, style: bold),
            const Divider(color: clinicTeal),
            Text('المريض: ${widget.patient.fullName}', style: ink),
            Text('الطبيب: ${widget.doctor}', style: ink),
            Text('التاريخ: ${widget.draft.day}', style: ink),
            for (final (label, value) in widget.draft.content)
              if (value.trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(label, style: bold.copyWith(color: clinicTeal)),
                Text(value.trim(), style: ink),
              ],
          ],
        ),
      ),
    );
  }
}
