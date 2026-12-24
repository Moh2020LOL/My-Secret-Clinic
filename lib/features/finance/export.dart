import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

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

Future<void> exportPdf(
  Report report,
  String from,
  String to,
  String clinic,
  String currency,
) async {
  Future<pw.Font> font(String name) async =>
      pw.Font.ttf(await rootBundle.load('assets/fonts/$name.ttf'));
  final doc = pw.Document(
    theme: pw.ThemeData.withFont(
      base: await font('NotoSansArabic-Regular'),
      bold: await font('NotoSansArabic-Bold'),
      fontFallback: [await font('NotoSans-Regular')],
    ),
  );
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
