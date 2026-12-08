import 'dart:typed_data';

import 'package:demo_bank_app/features/dashboard/domain/bank_transaction.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class ReceiptPdfGenerator {
  static Future<Uint8List> generateReceiptPdf({
    required BankTransaction transaction,
    String? accountNickname,
    String? locale,
  }) async {
    final pdf = pw.Document();

    pw.Font baseFont;
    pw.Font boldFont;
    try {
      baseFont = await PdfGoogleFonts.notoSansRegular();
      boldFont = await PdfGoogleFonts.notoSansBold();
    } catch (_) {
      baseFont = pw.Font.helvetica();
      boldFont = pw.Font.helveticaBold();
    }

    final dateStr = DateFormat.yMMMMd(locale ?? 'en')
        .add_jm()
        .format(transaction.createdAt.toLocal());

    final amountStr = transaction.amount.formatBanking();
    final isIncoming = transaction.type == TransactionType.deposit ||
        transaction.type == TransactionType.transferIn ||
        transaction.type == TransactionType.interest;

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (pw.Context context) {
          return pw.Container(
            padding: const pw.EdgeInsets.all(24),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey300, width: 1),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(16)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // Bank Header
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'DEMO CORE BANK',
                          style: pw.TextStyle(
                            font: boldFont,
                            fontSize: 22,
                            color: PdfColors.black,
                          ),
                        ),
                        pw.Text(
                          'Official Transaction Receipt',
                          style: pw.TextStyle(
                            font: baseFont,
                            fontSize: 12,
                            color: PdfColors.grey700,
                          ),
                        ),
                      ],
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: pw.BoxDecoration(
                        color: isIncoming
                            ? PdfColor.fromHex('#ECFDF5')
                            : PdfColor.fromHex('#F3F4F6'),
                        borderRadius: const pw.BorderRadius.all(
                          pw.Radius.circular(8),
                        ),
                      ),
                      child: pw.Text(
                        transaction.status.name.toUpperCase(),
                        style: pw.TextStyle(
                          font: boldFont,
                          fontSize: 11,
                          color: isIncoming
                              ? PdfColor.fromHex('#059669')
                              : PdfColors.black,
                        ),
                      ),
                    ),
                  ],
                ),
                pw.Divider(thickness: 1, color: PdfColors.grey300),
                pw.SizedBox(height: 16),

                // Amount Hero
                pw.Center(
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'Total Amount',
                        style: pw.TextStyle(
                          font: baseFont,
                          fontSize: 12,
                          color: PdfColors.grey600,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        '${isIncoming ? '+' : '-'}$amountStr',
                        style: pw.TextStyle(
                          font: boldFont,
                          fontSize: 28,
                          color: isIncoming
                              ? PdfColor.fromHex('#059669')
                              : PdfColors.black,
                        ),
                      ),
                    ],
                  ),
                ),
                pw.SizedBox(height: 24),

                // Transaction Meta Details
                _buildRow(
                  label: 'Transaction ID',
                  value: transaction.id,
                  baseFont: baseFont,
                  boldFont: boldFont,
                ),
                _buildRow(
                  label: 'Reference Number',
                  value: transaction.reference ?? 'N/A',
                  baseFont: baseFont,
                  boldFont: boldFont,
                ),
                _buildRow(
                  label: 'Transaction Type',
                  value: transaction.type.name.toUpperCase(),
                  baseFont: baseFont,
                  boldFont: boldFont,
                ),
                _buildRow(
                  label: 'Counterparty',
                  value: transaction.effectiveCounterparty,
                  baseFont: baseFont,
                  boldFont: boldFont,
                ),
                if (transaction.counterpartyAccount != null)
                  _buildRow(
                    label: 'Counterparty Account',
                    value: transaction.counterpartyAccount!,
                    baseFont: baseFont,
                    boldFont: boldFont,
                  ),
                _buildRow(
                  label: 'Date & Time',
                  value: dateStr,
                  baseFont: baseFont,
                  boldFont: boldFont,
                ),
                if (transaction.note != null &&
                    transaction.note!.trim().isNotEmpty)
                  _buildRow(
                    label: 'Note / Description',
                    value: transaction.note!.trim(),
                    baseFont: baseFont,
                    boldFont: boldFont,
                  ),
                if (transaction.balanceAfter != null)
                  _buildRow(
                    label: 'Balance After Transaction',
                    value: transaction.balanceAfter!.formatBanking(),
                    baseFont: baseFont,
                    boldFont: boldFont,
                  ),

                pw.Spacer(),
                pw.Divider(thickness: 1, color: PdfColors.grey300),
                pw.SizedBox(height: 8),
                pw.Text(
                  'This is a computer-generated receipt from Demo Core Bank. Simulation learning environment.',
                  style: pw.TextStyle(
                    font: baseFont,
                    fontSize: 9,
                    color: PdfColors.grey500,
                  ),
                  textAlign: pw.TextAlign.center,
                ),
              ],
            ),
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildRow({
    required String label,
    required String value,
    required pw.Font baseFont,
    required pw.Font boldFont,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 6),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(
              font: baseFont,
              fontSize: 11,
              color: PdfColors.grey600,
            ),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(
              font: boldFont,
              fontSize: 11,
              color: PdfColors.black,
            ),
          ),
        ],
      ),
    );
  }
}

