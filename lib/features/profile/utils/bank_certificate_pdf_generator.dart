import 'dart:typed_data';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:demo_bank_app/features/profile/domain/account_certificate.dart';
import 'package:demo_bank_app/features/profile/domain/account_detailed_info.dart';

class BankCertificatePdfGenerator {
  static Future<Uint8List> generateCertificatePdf({
    required AccountDetailedInfo accountInfo,
    required AccountCertificate certificate,
    String? locale,
  }) async {
    final pdf = pw.Document();

    pw.Font baseFont;
    pw.Font boldFont;
    try {
      baseFont = await PdfGoogleFonts.notoSansRegular().timeout(const Duration(milliseconds: 1200));
      boldFont = await PdfGoogleFonts.notoSansBold().timeout(const Duration(milliseconds: 1200));
    } catch (_) {
      baseFont = pw.Font.helvetica();
      boldFont = pw.Font.helveticaBold();
    }

    final issueDateStr = DateFormat('dd MMMM yyyy').format(certificate.issuedAt);
    final openingDateStr = DateFormat('dd MMMM yyyy').format(accountInfo.openingDate);

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(36),
        build: (pw.Context context) {
          return pw.Container(
            padding: const pw.EdgeInsets.all(28),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.blueGrey700, width: 2),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(12)),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                // 1. Bank Header & Logo Placeholder
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'DEMO COMMERCIAL BANK PLC.',
                          style: pw.TextStyle(
                            font: boldFont,
                            fontSize: 16,
                            color: PdfColors.blue900,
                          ),
                        ),
                        pw.SizedBox(height: 4),
                        pw.Text(
                          'Phnom Penh Main Branch, Kingdom of Cambodia',
                          style: pw.TextStyle(font: baseFont, fontSize: 10, color: PdfColors.grey700),
                        ),
                        pw.Text(
                          'SWIFT / BIC: ${accountInfo.swiftCode} | Tel: +855 23 999 888',
                          style: pw.TextStyle(font: baseFont, fontSize: 10, color: PdfColors.grey700),
                        ),
                      ],
                    ),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.blue50,
                        border: pw.Border.all(color: PdfColors.blue300),
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                      ),
                      child: pw.Text(
                        'OFFICIAL CERTIFICATE',
                        style: pw.TextStyle(font: boldFont, fontSize: 9, color: PdfColors.blue900),
                      ),
                    ),
                  ],
                ),

                pw.SizedBox(height: 20),
                pw.Divider(thickness: 1.5, color: PdfColors.blueGrey800),
                pw.SizedBox(height: 16),

                // 2. Title
                pw.Center(
                  child: pw.Column(
                    children: [
                      pw.Text(
                        'CERTIFICATE OF ACCOUNT CONFIRMATION',
                        style: pw.TextStyle(
                          font: boldFont,
                          fontSize: 15,
                          color: PdfColors.black,
                          letterSpacing: 0.5,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        'Ref No: ${certificate.certNumber} | Date of Issue: $issueDateStr',
                        style: pw.TextStyle(font: baseFont, fontSize: 10, color: PdfColors.grey700),
                      ),
                    ],
                  ),
                ),

                pw.SizedBox(height: 24),

                // 3. Statement Body
                pw.Text(
                  'TO WHOM IT MAY CONCERN,',
                  style: pw.TextStyle(font: boldFont, fontSize: 11, color: PdfColors.black),
                ),
                pw.SizedBox(height: 8),
                pw.Text(
                  'This is to officially certify that the customer named below maintains an active bank account with DEMO COMMERCIAL BANK PLC. according to the records of the bank as of the date of issue.',
                  style: pw.TextStyle(font: baseFont, fontSize: 10, height: 1.4, color: PdfColors.grey800),
                ),

                pw.SizedBox(height: 16),

                // 4. Details Table
                pw.Container(
                  decoration: pw.BoxDecoration(
                    color: PdfColors.grey100,
                    borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
                    border: pw.Border.all(color: PdfColors.grey300),
                  ),
                  padding: const pw.EdgeInsets.all(12),
                  child: pw.Column(
                    children: [
                      _buildRow('Account Holder Name', accountInfo.primaryOwnerName, boldFont, baseFont),
                      _buildDivider(),
                      _buildRow('Customer ID', accountInfo.customerId, boldFont, baseFont),
                      _buildDivider(),
                      _buildRow('Account Number', accountInfo.accountNumberMasked, boldFont, baseFont),
                      _buildDivider(),
                      _buildRow('Account Type', accountInfo.accountType.toUpperCase(), boldFont, baseFont),
                      _buildDivider(),
                      _buildRow('Account Currency', accountInfo.currency, boldFont, baseFont),
                      _buildDivider(),
                      _buildRow('Account Opening Date', openingDateStr, boldFont, baseFont),
                      _buildDivider(),
                      _buildRow('Account Status', accountInfo.status.toUpperCase(), boldFont, baseFont),
                      _buildDivider(),
                      _buildRow('Branch Office', accountInfo.branchName, boldFont, baseFont),
                    ],
                  ),
                ),

                pw.Spacer(),

                // 5. Verification Section with QR Code and Bank Seal
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    // QR Code & Verification
                    pw.Row(
                      children: [
                        pw.Container(
                          width: 65,
                          height: 65,
                          child: pw.BarcodeWidget(
                            barcode: pw.Barcode.qrCode(),
                            data: certificate.qrPayload,
                          ),
                        ),
                        pw.SizedBox(width: 12),
                        pw.Column(
                          crossAxisAlignment: pw.CrossAxisAlignment.start,
                          children: [
                            pw.Text(
                              'Scan to verify authenticity',
                              style: pw.TextStyle(font: boldFont, fontSize: 9, color: PdfColors.black),
                            ),
                            pw.Text(
                              'Verification Hash: ${certificate.verificationHash.substring(0, 16)}...',
                              style: pw.TextStyle(font: baseFont, fontSize: 8, color: PdfColors.grey600),
                            ),
                            pw.Text(
                              'Purpose: ${certificate.purpose}',
                              style: pw.TextStyle(font: baseFont, fontSize: 8, color: PdfColors.grey600),
                            ),
                          ],
                        ),
                      ],
                    ),

                    // Authorized Stamp Box
                    pw.Container(
                      width: 130,
                      height: 70,
                      padding: const pw.EdgeInsets.all(6),
                      decoration: pw.BoxDecoration(
                        border: pw.Border.all(color: PdfColors.blue800, width: 1.5),
                        borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
                      ),
                      child: pw.Column(
                        mainAxisAlignment: pw.MainAxisAlignment.center,
                        children: [
                          pw.Text(
                            'DEMO BANK PLC.',
                            style: pw.TextStyle(font: boldFont, fontSize: 9, color: PdfColors.blue900),
                          ),
                          pw.Text(
                            'AUTHORIZED SIGNATURE',
                            style: pw.TextStyle(font: boldFont, fontSize: 7, color: PdfColors.blue800),
                          ),
                          pw.SizedBox(height: 2),
                          pw.Text(
                            'Digitally Signed & Certified',
                            style: pw.TextStyle(font: baseFont, fontSize: 7, color: PdfColors.green800),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                pw.SizedBox(height: 12),
                pw.Divider(thickness: 1, color: PdfColors.grey300),

                // 6. Disclaimer Footer
                pw.Center(
                  child: pw.Text(
                    'This document is computer-generated and issued by Demo Bank App for educational/demo purposes.',
                    style: pw.TextStyle(font: baseFont, fontSize: 8, color: PdfColors.grey600),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    return pdf.save();
  }

  static pw.Widget _buildRow(String label, String value, pw.Font bold, pw.Font base) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(label, style: pw.TextStyle(font: base, fontSize: 9.5, color: PdfColors.grey700)),
        pw.Text(value, style: pw.TextStyle(font: bold, fontSize: 9.5, color: PdfColors.black)),
      ],
    );
  }

  static pw.Widget _buildDivider() {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 4),
      child: pw.Divider(thickness: 0.5, color: PdfColors.grey300),
    );
  }
}
