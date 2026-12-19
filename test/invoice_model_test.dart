import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:myapp/models/invoice.dart';
import 'package:myapp/services/invoice_pdf_service.dart';

void main() {
  group('Invoice & BusinessProfile models', () {
    test('calculates subtotal, flat discount, tax, and grandTotal accurately', () {
      final invoice = Invoice(
        id: 'inv-1',
        invoiceNumber: 'INV-0001',
        customerName: 'Ali Traders',
        issueDate: DateTime(2026, 12, 17),
        items: const [
          InvoiceItem(name: 'Widget A', quantity: 2, unitPrice: 500),
          InvoiceItem(name: 'Widget B', quantity: 3, unitPrice: 100),
        ],
        discountValue: 100,
        isDiscountPercent: false,
        taxPercent: 10,
        bookId: 'default-book',
        createdAt: DateTime(2026, 12, 17),
      );

      expect(invoice.subtotal, 1300.0);
      expect(invoice.discountAmount, 100.0);
      expect(invoice.taxableAmount, 1200.0);
      expect(invoice.taxAmount, 120.0);
      expect(invoice.grandTotal, 1320.0);
    });

    test('calculates percentage discount clamped to subtotal', () {
      final invoice = Invoice(
        id: 'inv-2',
        invoiceNumber: 'INV-0002',
        customerName: 'Sara Store',
        issueDate: DateTime(2026, 12, 17),
        items: const [
          InvoiceItem(name: 'Consulting', quantity: 1, unitPrice: 2000),
        ],
        discountValue: 15,
        isDiscountPercent: true,
        taxPercent: 0,
        bookId: 'default-book',
        createdAt: DateTime(2026, 12, 17),
      );

      expect(invoice.discountAmount, 300.0);
      expect(invoice.grandTotal, 1700.0);

      final clamped = invoice.copyWith(discountValue: 150, isDiscountPercent: true);
      expect(clamped.discountAmount, 2000.0);
      expect(clamped.grandTotal, 0.0);
    });

    test('detects overdue only when unpaid and dueDate is before today', () {
      final now = DateTime.now();
      final yesterday = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 1));
      final tomorrow = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));

      final overdue = Invoice(
        id: 'inv-3',
        invoiceNumber: 'INV-0003',
        customerName: 'Test',
        issueDate: yesterday,
        dueDate: yesterday,
        items: const [InvoiceItem(name: 'Item', quantity: 1, unitPrice: 100)],
        bookId: 'default-book',
        createdAt: yesterday,
      );
      expect(overdue.isOverdue, isTrue);

      final paidOverdue = overdue.copyWith(status: InvoiceStatus.paid);
      expect(paidOverdue.isOverdue, isFalse);

      final upcoming = overdue.copyWith(dueDate: tomorrow);
      expect(upcoming.isOverdue, isFalse);
    });

    test('toMap and fromMap round-trip preserves all invoice fields', () {
      final original = Invoice(
        id: 'inv-4',
        invoiceNumber: 'INV-0042',
        customerName: 'Bilal Enterprises',
        customerPhone: '03001234567',
        customerAddress: 'Lahore',
        issueDate: DateTime(2026, 12, 10),
        dueDate: DateTime(2026, 12, 20),
        items: const [
          InvoiceItem(name: 'Service', quantity: 2.5, unitPrice: 400),
        ],
        discountValue: 10,
        isDiscountPercent: true,
        taxPercent: 5,
        notes: 'Pay via bank transfer',
        status: InvoiceStatus.paid,
        bookId: 'shop-book',
        createdAt: DateTime(2026, 12, 10, 10, 30),
        paidAt: DateTime(2026, 12, 12, 14, 0),
        linkedTransactionId: 'tx-99',
        linkedFollowUpId: 'fu-12',
      );

      final decoded = Invoice.fromMap(original.toMap());
      expect(decoded.id, original.id);
      expect(decoded.invoiceNumber, original.invoiceNumber);
      expect(decoded.customerName, original.customerName);
      expect(decoded.customerPhone, original.customerPhone);
      expect(decoded.customerAddress, original.customerAddress);
      expect(decoded.items.length, 1);
      expect(decoded.items.first.total, 1000.0);
      expect(decoded.discountValue, 10);
      expect(decoded.isDiscountPercent, isTrue);
      expect(decoded.taxPercent, 5);
      expect(decoded.status, InvoiceStatus.paid);
      expect(decoded.bookId, 'shop-book');
      expect(decoded.linkedTransactionId, 'tx-99');
      expect(decoded.linkedFollowUpId, 'fu-12');
      expect(decoded.grandTotal, original.grandTotal);
    });

    test('BusinessProfile serialization falls back cleanly on empty prefix', () {
      const profile = BusinessProfile(
        businessName: 'ASTech Studio',
        phone: '+923001112233',
        address: 'Islamabad',
        footerNote: 'Thanks!',
        invoicePrefix: 'AST',
      );
      final roundTrip = BusinessProfile.fromMap(profile.toMap());
      expect(roundTrip.isConfigured, isTrue);
      expect(roundTrip.invoicePrefix, 'AST');

      final emptyPrefix = BusinessProfile.fromMap({'invoicePrefix': '   '});
      expect(emptyPrefix.invoicePrefix, 'INV');
    });

    test('PDF footer contains valid clickable Play Store Link annotation and Rect', () async {
      TestWidgetsFlutterBinding.ensureInitialized();

      final invoice = Invoice(
        id: 'inv-pdf-1',
        invoiceNumber: 'INV-0001',
        customerName: 'Athar',
        issueDate: DateTime(2026, 12, 17),
        items: const [
          InvoiceItem(name: 'Mask', quantity: 1, unitPrice: 300),
        ],
        bookId: 'default-book',
        createdAt: DateTime(2026, 12, 17),
      );
      const profile = BusinessProfile(
        businessName: 'Arsalan Shop',
        phone: '03151156980',
        address: 'Karachi, Pakistan',
        footerNote: 'Thank you for your business!',
      );

      final bytes = await InvoicePdfService.buildPdfBytes(
        invoice: invoice,
        profile: profile,
        currencySymbol: 'Rs',
      );

      final pdfText = latin1.decode(bytes);
      expect(pdfText, matches(RegExp(r'/Subtype\s*/Link')));
      expect(pdfText, matches(RegExp(r'/S\s*/URI')));
      expect(
        pdfText,
        contains('https://play.google.com/store/apps/details?id=com.arsalandev.cashbook'),
      );

      final annotMatch = RegExp(
        r'<<[^>]*?/Subtype\s*/Link[^>]*?/Rect\s*\[\s*([0-9.\-]+)\s+([0-9.\-]+)\s+([0-9.\-]+)\s+([0-9.\-]+)\s*\][^>]*?>>',
        dotAll: true,
      ).firstMatch(pdfText);
      expect(annotMatch, isNotNull, reason: 'Expected /Link annotation with /Rect');

      final x1 = double.parse(annotMatch!.group(1)!);
      final y1 = double.parse(annotMatch.group(2)!);
      final x2 = double.parse(annotMatch.group(3)!);
      final y2 = double.parse(annotMatch.group(4)!);

      // Verify comfortable tap rect inside A4 bounds (595.28 x 841.89 pt)
      // ignore: avoid_print
      print('Verified PDF Link /Rect: [$x1, $y1, $x2, $y2] '
          '(w=${(x2 - x1).toStringAsFixed(1)}pt, h=${(y2 - y1).toStringAsFixed(1)}pt)');

      expect(x1, greaterThanOrEqualTo(0));
      expect(y1, greaterThanOrEqualTo(0));
      expect(x2, lessThanOrEqualTo(595.5));
      expect(y2, lessThanOrEqualTo(842.0));
      expect(x2 - x1, greaterThan(100));
      expect(y2 - y1, greaterThanOrEqualTo(20));
    });
  });
}
