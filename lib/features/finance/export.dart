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
      textDirection: pw.TextDirection.rtl,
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
            'وصل قبض رقم $number',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.Text('التاريخ: ${payment.day}'),
          pw.Text('استلمنا من: $patient'),
          pw.Text('المبلغ: ${n(payment.amount)}'),
          if (payment.note?.isNotEmpty ?? false)
            pw.Text('ملاحظة: ${payment.note}'),
          pw.SizedBox(height: 16),
          pw.Text('مجموع العلاجات: ${n(charged)}'),
          pw.Text('مجموع المدفوع حتى الآن: ${n(paid)}'),
          pw.Text(
            charged >= paid
                ? 'الباقي: ${n(charged - paid)}'
                : 'رصيد للمريض: ${n(paid - charged)}',
          ),
          pw.SizedBox(height: 30),
          pw.Text('التوقيع: ........................'),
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
        cellAlignment: pw.Alignment.centerRight,
      );

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      textDirection: pw.TextDirection.rtl,
      maxPages: 500,
      build: (context) => [
        pw.Text(
          clinic,
          style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
        ),
        pw.Text('التقرير المالي من $from إلى $to ($currency)'),
        pw.SizedBox(height: 12),
        table(
          ['البند', 'المبلغ'],
          [
            for (final (l, v) in report.summary()) [l, n(v)],
          ],
        ),
        pw.SizedBox(height: 12),
        table(
          ['العلاج', 'العدد', 'الإيراد', 'التكلفة', 'الربح'],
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
          ['المصروف', 'المبلغ'],
          [
            for (final e in report.byCategory.entries)
              [expenseLabels[e.key] ?? e.key, n(e.value)],
          ],
        ),
      ],
    ),
  );
  await _share(await doc.save(), 'report $from $to.pdf', 'application/pdf');
}
