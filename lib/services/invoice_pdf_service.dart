import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models/invoice.dart';
import 'report_file_writer.dart'
    if (dart.library.html) 'report_file_writer_web.dart';

/// Generates, downloads, and shares clean Emerald A4 PDF invoices.
class InvoicePdfService {
  InvoicePdfService._();

  static const PdfColor _primary = PdfColor.fromInt(0xFF006D5B);
  static const PdfColor _accent = PdfColor.fromInt(0xFF00D084);
  static const PdfColor _surfaceTint = PdfColor.fromInt(0xFFF3F8F6);
  static const PdfColor _headerSubtle = PdfColor.fromInt(0xFFE6F4F1);
  static const PdfColor _border = PdfColor.fromInt(0xFFDDE7E3);
  static const PdfColor _textDark = PdfColor.fromInt(0xFF1E293B);
  static const PdfColor _textMuted = PdfColor.fromInt(0xFF64748B);
  static const PdfColor _dangerText = PdfColor.fromInt(0xFFB91C1C);

  static const String _playStoreUrl =
      'https://play.google.com/store/apps/details?id=com.arsalandev.cashbook&referrer=utm_source%3Dinvoice_pdf%26utm_medium%3Dfooter';

  static pw.MemoryImage? _cachedAppIcon;
  static bool _attemptedIconLoad = false;

  static Future<pw.MemoryImage?> _loadAppIcon() async {
    if (_attemptedIconLoad) return _cachedAppIcon;
    _attemptedIconLoad = true;
    try {
      final data = await rootBundle.load('assets/icon_small.png');
      _cachedAppIcon = pw.MemoryImage(data.buffer.asUint8List());
    } catch (_) {
      _cachedAppIcon = null;
    }
    return _cachedAppIcon;
  }

  /// Strips unsupported Unicode glyphs (such as emojis) so built-in Helvetica
  /// fonts never render broken box placeholders in offline PDFs.
  static String _sanitizePdfText(String input) {
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      if (rune == 0x0A ||
          rune == 0x09 ||
          (rune >= 0x20 && rune <= 0x7E) ||
          (rune >= 0xA0 && rune <= 0xFF)) {
        buffer.writeCharCode(rune);
      }
    }
    return buffer
        .toString()
        .replaceAll(RegExp(r'[ \t]{2,}'), ' ')
        .split('\n')
        .map((line) => line.trim())
        .join('\n')
        .trim();
  }

  static String _formatQty(double qty) {
    if (qty == qty.roundToDouble()) {
      return qty.toStringAsFixed(0);
    }
    return qty.toStringAsFixed(2);
  }

  static String _defaultMoney(String currencySymbol, double amount) {
    final formatter = NumberFormat('#,##0.00', 'en_US');
    return '$currencySymbol ${formatter.format(amount)}';
  }

  static String _safeFileName(Invoice invoice) {
    final cleanNum = invoice.invoiceNumber
        .trim()
        .replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return 'CashBook_Invoice_${cleanNum.isNotEmpty ? cleanNum : invoice.id}.pdf';
  }

  /// Builds a crisp A4 PDF document for [invoice] stamped with [profile].
  static Future<Uint8List> buildPdfBytes({
    required Invoice invoice,
    required BusinessProfile profile,
    required String currencySymbol,
    String Function(double amount)? formatCurrency,
  }) async {
    final appIcon = await _loadAppIcon();
    final cleanBusinessTitle = _sanitizePdfText(profile.businessName);
    final businessTitle =
        cleanBusinessTitle.isNotEmpty ? cleanBusinessTitle : 'Cash Book';
    final profilePhone = _sanitizePdfText(profile.phone);
    final profileAddress = _sanitizePdfText(profile.address);
    final profileFooter = _sanitizePdfText(profile.footerNote);

    final sanitizedInvNum = _sanitizePdfText(invoice.invoiceNumber);
    final cleanInvoiceNumber = sanitizedInvNum.isNotEmpty
        ? sanitizedInvNum
        : invoice.invoiceNumber.trim();

    final sanitizedCustName = _sanitizePdfText(invoice.customerName);
    final cleanCustomerName =
        sanitizedCustName.isNotEmpty ? sanitizedCustName : 'Customer';
    final cleanCustomerPhone = _sanitizePdfText(invoice.customerPhone ?? '');
    final cleanCustomerAddress =
        _sanitizePdfText(invoice.customerAddress ?? '');
    final cleanNotes = _sanitizePdfText(invoice.notes ?? '');

    final customFooterNote = profileFooter.isNotEmpty &&
            profileFooter.toLowerCase() != cleanNotes.toLowerCase()
        ? profileFooter
        : '';

    final doc = pw.Document(
      title: 'Invoice $cleanInvoiceNumber',
      author: businessTitle,
    );

    String money(double v) =>
        formatCurrency != null ? formatCurrency(v) : _defaultMoney(currencySymbol, v);

    final dateFmt = DateFormat('dd MMM yyyy');

    final statusLabel = invoice.isPaid
        ? 'PAID'
        : (invoice.isOverdue ? 'OVERDUE' : 'UNPAID');
    final PdfColor statusBg = invoice.isPaid
        ? const PdfColor.fromInt(0xFFD1FAE5)
        : (invoice.isOverdue
            ? const PdfColor.fromInt(0xFFFEE2E2)
            : const PdfColor.fromInt(0xFFFEF3C7));
    final PdfColor statusFg = invoice.isPaid
        ? const PdfColor.fromInt(0xFF065F46)
        : (invoice.isOverdue
            ? const PdfColor.fromInt(0xFF991B1B)
            : const PdfColor.fromInt(0xFF92400E));

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        footer: (ctx) => pw.Container(
          padding: const pw.EdgeInsets.only(top: 10),
          decoration: const pw.BoxDecoration(
            border: pw.Border(top: pw.BorderSide(color: _border, width: 0.8)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              if (customFooterNote.isNotEmpty) ...[
                pw.Text(
                  customFooterNote,
                  style: const pw.TextStyle(fontSize: 8.5, color: _textMuted),
                ),
                pw.SizedBox(height: 5),
              ],
              pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                crossAxisAlignment: pw.CrossAxisAlignment.center,
                children: [
                  pw.UrlLink(
                    destination: _playStoreUrl,
                    child: _buildBrandingBadge(appIcon),
                  ),
                  pw.Text(
                    'Page ${ctx.pageNumber} of ${ctx.pagesCount}',
                    style: const pw.TextStyle(fontSize: 8.5, color: _textMuted),
                  ),
                ],
              ),
            ],
          ),
        ),
        build: (ctx) => [
          // Top Header Band
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 22, vertical: 18),
            decoration: pw.BoxDecoration(
              color: _primary,
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        businessTitle,
                        style: pw.TextStyle(
                          fontSize: 21,
                          fontWeight: pw.FontWeight.bold,
                          color: PdfColors.white,
                        ),
                      ),
                      if (profilePhone.isNotEmpty) ...[
                        pw.SizedBox(height: 5),
                        pw.Text(
                          'Phone: $profilePhone',
                          style: const pw.TextStyle(
                            fontSize: 10,
                            color: _headerSubtle,
                          ),
                        ),
                      ],
                      if (profileAddress.isNotEmpty) ...[
                        pw.SizedBox(height: 2.5),
                        pw.Text(
                          profileAddress,
                          style: const pw.TextStyle(
                            fontSize: 10,
                            color: _headerSubtle,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                pw.SizedBox(width: 16),
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.end,
                  children: [
                    pw.Text(
                      'INVOICE',
                      style: pw.TextStyle(
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                        color: PdfColors.white,
                        letterSpacing: 2.0,
                      ),
                    ),
                    pw.SizedBox(height: 4),
                    pw.Container(
                      width: 44,
                      height: 2.5,
                      decoration: pw.BoxDecoration(
                        color: _accent,
                        borderRadius: pw.BorderRadius.circular(2),
                      ),
                    ),
                    pw.SizedBox(height: 6),
                    pw.Text(
                      cleanInvoiceNumber,
                      style: pw.TextStyle(
                        fontSize: 11.5,
                        fontWeight: pw.FontWeight.bold,
                        color: _headerSubtle,
                      ),
                    ),
                    pw.SizedBox(height: 7),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 3.5,
                      ),
                      decoration: pw.BoxDecoration(
                        color: statusBg,
                        borderRadius: pw.BorderRadius.circular(12),
                      ),
                      child: pw.Text(
                        statusLabel,
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                          color: statusFg,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 18),

          // Bill To + Dates Card
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: pw.BoxDecoration(
              color: _surfaceTint,
              border: pw.Border.all(color: _border, width: 0.8),
              borderRadius: pw.BorderRadius.circular(8),
            ),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Expanded(
                  flex: 3,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        'BILL TO',
                        style: pw.TextStyle(
                          fontSize: 8.5,
                          fontWeight: pw.FontWeight.bold,
                          color: _primary,
                          letterSpacing: 1.0,
                        ),
                      ),
                      pw.SizedBox(height: 4),
                      pw.Text(
                        cleanCustomerName,
                        style: pw.TextStyle(
                          fontSize: 13.5,
                          fontWeight: pw.FontWeight.bold,
                          color: _textDark,
                        ),
                      ),
                      if (cleanCustomerPhone.isNotEmpty) ...[
                        pw.SizedBox(height: 3),
                        pw.Text(
                          'Phone: $cleanCustomerPhone',
                          style: const pw.TextStyle(fontSize: 10, color: _textMuted),
                        ),
                      ],
                      if (cleanCustomerAddress.isNotEmpty) ...[
                        pw.SizedBox(height: 2),
                        pw.Text(
                          cleanCustomerAddress,
                          style: const pw.TextStyle(fontSize: 10, color: _textMuted),
                        ),
                      ],
                    ],
                  ),
                ),
                pw.SizedBox(width: 16),
                pw.Expanded(
                  flex: 2,
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.end,
                    children: [
                      _metaRow('Issue Date:', dateFmt.format(invoice.issueDate)),
                      if (invoice.dueDate != null) ...[
                        pw.SizedBox(height: 4),
                        _metaRow(
                          'Due Date:',
                          dateFmt.format(invoice.dueDate!),
                          valueColor: invoice.isOverdue ? _dangerText : null,
                        ),
                      ],
                      if (invoice.isPaid && invoice.paidAt != null) ...[
                        pw.SizedBox(height: 4),
                        _metaRow(
                          'Paid On:',
                          dateFmt.format(invoice.paidAt!),
                          valueColor: _primary,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 18),

          // Clean Line-Items Table (horizontal dividers only, multi-page safe)
          pw.Table(
            border: const pw.TableBorder(
              horizontalInside: pw.BorderSide(color: _border, width: 0.6),
              bottom: pw.BorderSide(color: _primary, width: 1.0),
            ),
            columnWidths: {
              0: const pw.FixedColumnWidth(30),
              1: const pw.FlexColumnWidth(3.2),
              2: const pw.FixedColumnWidth(48),
              3: const pw.FlexColumnWidth(1.3),
              4: const pw.FlexColumnWidth(1.4),
            },
            children: [
              pw.TableRow(
                repeat: true,
                verticalAlignment: pw.TableCellVerticalAlignment.middle,
                decoration: const pw.BoxDecoration(
                  color: _primary,
                  borderRadius: pw.BorderRadius.only(
                    topLeft: pw.Radius.circular(6),
                    topRight: pw.Radius.circular(6),
                  ),
                ),
                children: [
                  _tableHeaderCell('#', align: pw.TextAlign.center),
                  _tableHeaderCell('Item Description', align: pw.TextAlign.left),
                  _tableHeaderCell('Qty', align: pw.TextAlign.center),
                  _tableHeaderCell('Rate', align: pw.TextAlign.right),
                  _tableHeaderCell('Amount', align: pw.TextAlign.right),
                ],
              ),
              ...List.generate(invoice.items.length, (i) {
                final item = invoice.items[i];
                final cleanItemName = _sanitizePdfText(item.name);
                return pw.TableRow(
                  verticalAlignment: pw.TableCellVerticalAlignment.middle,
                  decoration: pw.BoxDecoration(
                    color: i.isOdd ? _surfaceTint : PdfColors.white,
                  ),
                  children: [
                    _tableBodyCell(
                      '${i + 1}',
                      align: pw.TextAlign.center,
                      fontSize: 9.5,
                      color: _textMuted,
                    ),
                    _tableBodyCell(
                      cleanItemName.isNotEmpty ? cleanItemName : 'Item',
                      align: pw.TextAlign.left,
                    ),
                    _tableBodyCell(
                      _formatQty(item.quantity),
                      align: pw.TextAlign.center,
                    ),
                    _tableBodyCell(
                      money(item.unitPrice),
                      align: pw.TextAlign.right,
                      color: _textMuted,
                    ),
                    _tableBodyCell(
                      money(item.total),
                      align: pw.TextAlign.right,
                      bold: true,
                    ),
                  ],
                );
              }),
            ],
          ),
          pw.SizedBox(height: 18),

          // Balanced Side-by-Side Notes & Totals Section
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            mainAxisAlignment: cleanNotes.isNotEmpty
                ? pw.MainAxisAlignment.spaceBetween
                : pw.MainAxisAlignment.end,
            children: [
              if (cleanNotes.isNotEmpty) ...[
                pw.Expanded(
                  child: pw.Container(
                    padding: const pw.EdgeInsets.all(14),
                    decoration: pw.BoxDecoration(
                      color: _surfaceTint,
                      border: pw.Border.all(color: _border, width: 0.8),
                      borderRadius: pw.BorderRadius.circular(8),
                    ),
                    child: pw.Column(
                      crossAxisAlignment: pw.CrossAxisAlignment.start,
                      children: [
                        pw.Text(
                          'NOTES & PAYMENT TERMS',
                          style: pw.TextStyle(
                            fontSize: 8.5,
                            fontWeight: pw.FontWeight.bold,
                            color: _primary,
                            letterSpacing: 0.8,
                          ),
                        ),
                        pw.SizedBox(height: 5),
                        pw.Text(
                          cleanNotes,
                          style: const pw.TextStyle(
                            fontSize: 9.5,
                            color: _textDark,
                            lineSpacing: 2.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                pw.SizedBox(width: 18),
              ],
              pw.Container(
                width: 245,
                padding: const pw.EdgeInsets.all(14),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  border: pw.Border.all(color: _border, width: 0.8),
                  borderRadius: pw.BorderRadius.circular(8),
                ),
                child: pw.Column(
                  children: [
                    _totalRow('Subtotal', money(invoice.subtotal)),
                    if (invoice.discountAmount > 0) ...[
                      pw.SizedBox(height: 6),
                      _totalRow(
                        invoice.isDiscountPercent
                            ? 'Discount (${_formatQty(invoice.discountValue)}%)'
                            : 'Discount',
                        '- ${money(invoice.discountAmount)}',
                        valueColor: _dangerText,
                      ),
                    ],
                    if (invoice.taxAmount > 0) ...[
                      pw.SizedBox(height: 6),
                      _totalRow(
                        'Tax (${_formatQty(invoice.taxPercent)}%)',
                        money(invoice.taxAmount),
                      ),
                    ],
                    pw.Divider(color: _border, height: 14, thickness: 0.7),
                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: pw.BoxDecoration(
                        color: _primary,
                        borderRadius: pw.BorderRadius.circular(6),
                      ),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'GRAND TOTAL',
                            style: pw.TextStyle(
                              fontSize: 10,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.white,
                            ),
                          ),
                          pw.Text(
                            money(invoice.grandTotal),
                            style: pw.TextStyle(
                              fontSize: 12,
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return doc.save();
  }

  static pw.Widget _tableHeaderCell(
    String text, {
    required pw.TextAlign align,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: 9.5,
          fontWeight: pw.FontWeight.bold,
          color: PdfColors.white,
        ),
      ),
    );
  }

  static pw.Widget _tableBodyCell(
    String text, {
    required pw.TextAlign align,
    double fontSize = 10,
    PdfColor color = _textDark,
    bool bold = false,
  }) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      child: pw.Text(
        text,
        textAlign: align,
        style: pw.TextStyle(
          fontSize: fontSize,
          fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal,
          color: color,
        ),
      ),
    );
  }

  static pw.Widget _metaRow(
    String label,
    String value, {
    PdfColor? valueColor,
  }) {
    return pw.Row(
      mainAxisSize: pw.MainAxisSize.min,
      children: [
        pw.Text(
          label,
          style: const pw.TextStyle(fontSize: 9.5, color: _textMuted),
        ),
        pw.SizedBox(width: 8),
        pw.SizedBox(
          width: 78,
          child: pw.Text(
            value,
            textAlign: pw.TextAlign.right,
            style: pw.TextStyle(
              fontSize: 9.5,
              fontWeight: pw.FontWeight.bold,
              color: valueColor ?? _textDark,
            ),
          ),
        ),
      ],
    );
  }

  static pw.Widget _totalRow(
    String label,
    String value, {
    PdfColor? valueColor,
  }) {
    return pw.Row(
      mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
      children: [
        pw.Text(
          label,
          style: const pw.TextStyle(fontSize: 10, color: _textMuted),
        ),
        pw.Text(
          value,
          style: pw.TextStyle(
            fontSize: 10,
            fontWeight: pw.FontWeight.bold,
            color: valueColor ?? _textDark,
          ),
        ),
      ],
    );
  }

  static pw.Widget _buildBrandingBadge(pw.MemoryImage? appIcon) {
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: pw.BoxDecoration(
        color: _surfaceTint,
        border: pw.Border.all(color: _border, width: 0.8),
        borderRadius: pw.BorderRadius.circular(14),
      ),
      child: pw.Row(
        mainAxisSize: pw.MainAxisSize.min,
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          if (appIcon != null)
            pw.ClipRRect(
              horizontalRadius: 3.5,
              verticalRadius: 3.5,
              child: pw.Image(
                appIcon,
                width: 16,
                height: 16,
                fit: pw.BoxFit.cover,
              ),
            )
          else
            pw.Container(
              width: 16,
              height: 16,
              alignment: pw.Alignment.center,
              decoration: pw.BoxDecoration(
                color: _primary,
                borderRadius: pw.BorderRadius.circular(3.5),
              ),
              child: pw.Text(
                'CB',
                style: pw.TextStyle(
                  fontSize: 7,
                  fontWeight: pw.FontWeight.bold,
                  color: PdfColors.white,
                ),
              ),
            ),
          pw.SizedBox(width: 6),
          pw.RichText(
            text: pw.TextSpan(
              style: const pw.TextStyle(fontSize: 8.5, color: _textMuted),
              children: [
                const pw.TextSpan(text: 'Created with '),
                pw.TextSpan(
                  text: 'Cash Book',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    color: _primary,
                  ),
                ),
                const pw.TextSpan(text: ' | '),
                pw.TextSpan(
                  text: 'Download Free App',
                  style: pw.TextStyle(
                    fontWeight: pw.FontWeight.bold,
                    color: _primary,
                    decoration: pw.TextDecoration.underline,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Saves the generated PDF to the Downloads / Documents directory and returns the file path.
  static Future<String> downloadPdf({
    required Invoice invoice,
    required BusinessProfile profile,
    required String currencySymbol,
    String Function(double amount)? formatCurrency,
  }) async {
    final bytes = await buildPdfBytes(
      invoice: invoice,
      profile: profile,
      currencySymbol: currencySymbol,
      formatCurrency: formatCurrency,
    );
    return saveReportFile(
      fileName: _safeFileName(invoice),
      bytes: bytes,
    );
  }

  /// Shares the generated PDF via system share sheet (WhatsApp, Email, Drive, etc.).
  static Future<void> sharePdf({
    required Invoice invoice,
    required BusinessProfile profile,
    required String currencySymbol,
    String Function(double amount)? formatCurrency,
  }) async {
    final bytes = await buildPdfBytes(
      invoice: invoice,
      profile: profile,
      currencySymbol: currencySymbol,
      formatCurrency: formatCurrency,
    );
    final fileName = _safeFileName(invoice);
    final formattedTotal = formatCurrency != null
        ? formatCurrency(invoice.grandTotal)
        : _defaultMoney(currencySymbol, invoice.grandTotal);
    final shareText =
        'Invoice ${invoice.invoiceNumber} for ${invoice.customerName} — Total: $formattedTotal';

    if (kIsWeb) {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, mimeType: 'application/pdf', name: fileName),
          ],
          subject: 'Invoice ${invoice.invoiceNumber}',
          text: shareText,
        ),
      );
      return;
    }

    final directory = await getTemporaryDirectory();
    final filePath = await writeReportFile(
      directoryPath: directory.path,
      fileName: fileName,
      bytes: bytes,
    );

    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile(filePath, mimeType: 'application/pdf', name: fileName),
        ],
        subject: 'Invoice ${invoice.invoiceNumber}',
        text: shareText,
      ),
    );
  }
}
