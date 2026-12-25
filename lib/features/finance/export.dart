import '../../core/i18n.dart';

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../../data/local/database.dart';
import '../../domain/costing.dart';

Future<void> _share(Uint8List bytes, String name, String mime) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: mime)],
      fileNameOverrides: [name],
    ),
  );
}

Future<void> exportCsv(Report report, String from, String to) =>
    _share(utf8.encode(report.toCsv()), 'report $from $to.csv', 'text/csv');

pw.TextDirection get _direction =>
    I18n.isRtl ? pw.TextDirection.rtl : pw.TextDirection.ltr;

Future<pw.ThemeData> _theme() async {
  Future<pw.Font> font(String name) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/$name.ttf'));
  return pw.ThemeData.withFont(
    base: await font('NotoSansArabic-Regular'),
    bold: await font('NotoSansArabic-Bold'),
    fontFallback: [await font('NotoSans-Regular')],
  );
}

Future<void> exportReceipt(
  Clinic clinic,
  String patient,
  Payment payment, {
  required double charged,
  required double paid,
}) async {
  final doc = pw.Document(theme: await _theme());
  String n(double v) => '${v.toStringAsFixed(2)} ${clinic.currency}';
  final number = payment.id.substring(0, 8).toUpperCase();
  doc.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a5,
      textDirection: _direction,
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Text(
            clinic.name,
            style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
          ),
          if (clinic.address?.isNotEmpty ?? false) pw.Text(clinic.address!),
          if (clinic.phone?.isNotEmpty ?? false) pw.Text(clinic.phone!),
          pw.Divider(),
          pw.Text(
            'وصل قبض رقم {0}'.trp([number]),
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text('التاريخ: {0}'.trp([payment.day])),
          pw.Text('استلمنا من: {0}'.trp([patient])),
          pw.Text('المبلغ: {0}'.trp([n(payment.amount)])),
          if (payment.note?.isNotEmpty ?? false)
            pw.Text('ملاحظة: {0}'.trp([payment.note])),
          pw.SizedBox(height: 16),
          pw.Text('مجموع العلاجات: {0}'.trp([n(charged)])),
          pw.Text('مجموع المدفوع حتى الآن: {0}'.trp([n(paid)])),
          pw.Text(
            charged >= paid
                ? 'الباقي: {0}'.trp([n(charged - paid)])
                : 'رصيد للمريض: {0}'.trp([n(paid - charged)]),
          ),
          pw.SizedBox(height: 30),
          pw.Text('التوقيع: ........................'.tr),
        ],
      ),
    ),
  );
  await _share(await doc.save(), 'receipt $number.pdf', 'application/pdf');
}

Future<void> exportPdf(
  Report report,
  String from,
  String to,
  String clinic,
  String currency,
) async {
  final doc = pw.Document(theme: await _theme());
  String n(double v) => v.toStringAsFixed(2);

  pw.Widget table(List<String> head, List<List<String>> rows) =>
      pw.TableHelper.fromTextArray(
        headers: head,
        data: rows,
        headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        headerDecoration: const pw.BoxDecoration(color: PdfColors.teal100),
        cellAlignment: I18n.isRtl
            ? pw.Alignment.centerRight
            : pw.Alignment.centerLeft,
      );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      textDirection: _direction,
      maxPages: 500,
      build: (context) => [
        pw.Text(
          clinic,
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(
          'التقرير المالي من {0} إلى {1} ({2})'.trp([from, to, currency]),
        ),
        pw.SizedBox(height: 12),
        table(
          ['البند'.tr, 'المبلغ'.tr],
          [
            for (final (l, v) in report.summary()) [l, n(v)],
          ],
        ),
        pw.SizedBox(height: 12),
        table(
          ['العلاج'.tr, 'العدد'.tr, 'الإيراد'.tr, 'التكلفة'.tr, 'الربح'.tr],
          [
            for (final e in report.byProcedure.entries)
              [
                e.key,
                '${e.value.count}',
                n(e.value.revenue),
                n(e.value.cost),
                n(e.value.profit),
              ],
          ],
        ),
        pw.SizedBox(height: 12),
        table(
          ['المصروف'.tr, 'المبلغ'.tr],
          [
            for (final e in report.byCategory.entries)
              [expenseLabels[e.key]?.tr ?? e.key, n(e.value)],
          ],
        ),
      ],
    ),
  );
  await _share(await doc.save(), 'report $from $to.pdf', 'application/pdf');
}

/// تقرير طبي نصي إلى PDF ومشاركته (واتساب، بريد…).
Future<void> exportTextPdf(String text, String name) async {
  final doc = pw.Document(theme: await _theme());
  final arabic = RegExp('[\u0600-\u06FF]').hasMatch(text);
  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      textDirection: arabic ? pw.TextDirection.rtl : pw.TextDirection.ltr,
      build: (context) => [
        for (final line in text.split('\n'))
          line.isEmpty ? pw.SizedBox(height: 8) : pw.Text(line),
      ],
    ),
  );
  await _share(await doc.save(), name.replaceAll('/', '-'), 'application/pdf');
}
