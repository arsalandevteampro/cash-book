import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/invoice.dart';
import 'database_service.dart';

/// Reactive state manager for offline-first [Invoice] records and [BusinessProfile].
class InvoiceService with ChangeNotifier {
  static const String _businessProfileKey = 'invoiceBusinessProfile';
  static const _uuid = Uuid();

  List<Invoice> _invoices = [];
  BusinessProfile _businessProfile = const BusinessProfile();
  bool _isLoading = false;

  double _totalBilled = 0.0;
  double _totalPaid = 0.0;
  double _totalPending = 0.0;
  int _unpaidCount = 0;
  int _paidCount = 0;
  int _overdueCount = 0;

  List<Invoice> get invoices => List.unmodifiable(_invoices);
  BusinessProfile get businessProfile => _businessProfile;
  bool get isLoading => _isLoading;

  double get totalBilled => _totalBilled;
  double get totalPaid => _totalPaid;
  double get totalPending => _totalPending;
  int get unpaidCount => _unpaidCount;
  int get paidCount => _paidCount;
  int get overdueCount => _overdueCount;

  InvoiceService() {
    loadInvoices();
  }

  void _recalculateKpis() {
    double billed = 0.0;
    double paid = 0.0;
    double pending = 0.0;
    int unpaidCnt = 0;
    int paidCnt = 0;
    int overdueCnt = 0;

    for (final inv in _invoices) {
      final total = inv.grandTotal;
      billed += total;
      if (inv.isPaid) {
        paid += total;
        paidCnt++;
      } else {
        pending += total;
        unpaidCnt++;
        if (inv.isOverdue) {
          overdueCnt++;
        }
      }
    }

    _totalBilled = billed;
    _totalPaid = paid;
    _totalPending = pending;
    _unpaidCount = unpaidCnt;
    _paidCount = paidCnt;
    _overdueCount = overdueCnt;
  }

  Future<void> loadInvoices() async {
    _isLoading = true;
    notifyListeners();

    try {
      _invoices = DatabaseService.getInvoices();
      final rawProfile = DatabaseService.getSetting<Map>(_businessProfileKey);
      if (rawProfile != null) {
        _businessProfile =
            BusinessProfile.fromMap(Map<String, dynamic>.from(rawProfile));
      } else {
        _businessProfile = const BusinessProfile();
      }
      _recalculateKpis();
    } catch (e) {
      debugPrint('Error loading invoices: $e');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveBusinessProfile(BusinessProfile profile) async {
    await DatabaseService.updateSetting(_businessProfileKey, profile.toMap());
    _businessProfile = profile;
    notifyListeners();
  }

  /// Generates the next sequential padded invoice number across all books (e.g. INV-0001).
  String generateNextInvoiceNumber() {
    final prefix = _businessProfile.invoicePrefix.trim().isNotEmpty
        ? _businessProfile.invoicePrefix.trim()
        : 'INV';
    final all = DatabaseService.getAllInvoices();
    int maxSeq = 0;
    final regex = RegExp(r'(\d+)$');

    for (final inv in all) {
      final match = regex.firstMatch(inv.invoiceNumber.trim());
      if (match != null) {
        final numVal = int.tryParse(match.group(1)!) ?? 0;
        if (numVal > maxSeq) maxSeq = numVal;
      }
    }

    final next = maxSeq + 1;
    return '$prefix-${next.toString().padLeft(4, '0')}';
  }

  Future<Invoice> createInvoice({
    required String invoiceNumber,
    required String customerName,
    String? customerPhone,
    String? customerAddress,
    required DateTime issueDate,
    DateTime? dueDate,
    required List<InvoiceItem> items,
    double discountValue = 0.0,
    bool isDiscountPercent = false,
    double taxPercent = 0.0,
    String? notes,
    InvoiceStatus status = InvoiceStatus.unpaid,
  }) async {
    final invoice = Invoice(
      id: _uuid.v4(),
      invoiceNumber: invoiceNumber.trim().isNotEmpty
          ? invoiceNumber.trim()
          : generateNextInvoiceNumber(),
      customerName: customerName.trim(),
      customerPhone:
          customerPhone?.trim().isEmpty == true ? null : customerPhone?.trim(),
      customerAddress: customerAddress?.trim().isEmpty == true
          ? null
          : customerAddress?.trim(),
      issueDate: issueDate,
      dueDate: dueDate,
      items: items,
      discountValue: discountValue,
      isDiscountPercent: isDiscountPercent,
      taxPercent: taxPercent,
      notes: notes?.trim().isEmpty == true ? null : notes?.trim(),
      status: status,
      bookId: 'global',
      createdAt: DateTime.now(),
      paidAt: status == InvoiceStatus.paid ? DateTime.now() : null,
    );

    await DatabaseService.saveInvoice(invoice);
    await loadInvoices();
    return invoice;
  }

  Future<void> updateInvoice(Invoice invoice) async {
    await DatabaseService.saveInvoice(invoice);
    await loadInvoices();
  }

  Future<void> deleteInvoice(String id) async {
    await DatabaseService.deleteInvoice(id);
    await loadInvoices();
  }

  Future<void> markAsPaid(
    String id, {
    String? linkedTransactionId,
  }) async {
    final idx = _invoices.indexWhere((inv) => inv.id == id);
    if (idx == -1) return;

    final updated = _invoices[idx].copyWith(
      status: InvoiceStatus.paid,
      paidAt: DateTime.now(),
      linkedTransactionId: linkedTransactionId,
    );
    await DatabaseService.saveInvoice(updated);
    await loadInvoices();
  }

  Future<void> markAsUnpaid(String id) async {
    final idx = _invoices.indexWhere((inv) => inv.id == id);
    if (idx == -1) return;

    final updated = _invoices[idx].copyWith(
      status: InvoiceStatus.unpaid,
      clearPaidAt: true,
    );
    await DatabaseService.saveInvoice(updated);
    await loadInvoices();
  }

  Future<void> linkFollowUp(String id, String followUpId) async {
    final idx = _invoices.indexWhere((inv) => inv.id == id);
    if (idx == -1) return;

    final updated = _invoices[idx].copyWith(linkedFollowUpId: followUpId);
    await DatabaseService.saveInvoice(updated);
    await loadInvoices();
  }
}
