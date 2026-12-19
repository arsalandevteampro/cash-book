import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/follow_up.dart';
import '../models/invoice.dart';
import '../models/transaction.dart';
import '../services/follow_up_service.dart';
import '../services/invoice_service.dart';
import '../services/settings_service.dart';
import '../services/transaction_service.dart';
import 'invoice_preview_screen.dart';

class _ItemRowControllers {
  final TextEditingController nameController;
  final TextEditingController qtyController;
  final TextEditingController priceController;

  _ItemRowControllers({
    String name = '',
    String qty = '1',
    String price = '',
  })  : nameController = TextEditingController(text: name),
        qtyController = TextEditingController(text: qty),
        priceController = TextEditingController(text: price);

  double get quantity =>
      (double.tryParse(qtyController.text.trim()) ?? 0.0).clamp(0.0, 9999999.0);

  double get unitPrice =>
      (double.tryParse(priceController.text.trim()) ?? 0.0).clamp(0.0, 999999999.0);

  double get lineTotal => quantity * unitPrice;

  void dispose() {
    nameController.dispose();
    qtyController.dispose();
    priceController.dispose();
  }
}

/// Form screen for creating, editing, or duplicating an [Invoice].
class CreateInvoiceScreen extends StatefulWidget {
  final Invoice? invoiceToEdit;
  final Invoice? copyFrom;

  const CreateInvoiceScreen({
    super.key,
    this.invoiceToEdit,
    this.copyFrom,
  });

  @override
  State<CreateInvoiceScreen> createState() => _CreateInvoiceScreenState();
}

class _CreateInvoiceScreenState extends State<CreateInvoiceScreen> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _invoiceNumberController;
  late TextEditingController _customerNameController;
  late TextEditingController _customerPhoneController;
  late TextEditingController _customerAddressController;
  late TextEditingController _discountController;
  late TextEditingController _taxController;
  late TextEditingController _notesController;

  final List<_ItemRowControllers> _itemRows = [];
  late DateTime _issueDate;
  DateTime? _dueDate;
  bool _isDiscountPercent = false;
  bool _isSaving = false;
  InvoiceStatus _status = InvoiceStatus.unpaid;
  bool _recordCashIn = false;
  PaymentMethod _paymentMethod = PaymentMethod.cash;

  bool get _isEditing => widget.invoiceToEdit != null;

  @override
  void initState() {
    super.initState();

    final invoiceService = Provider.of<InvoiceService>(context, listen: false);
    final source = widget.invoiceToEdit ?? widget.copyFrom;
    _status = widget.invoiceToEdit?.status ?? InvoiceStatus.unpaid;
    _recordCashIn = false;

    final initialInvNumber = widget.invoiceToEdit != null
        ? widget.invoiceToEdit!.invoiceNumber
        : invoiceService.generateNextInvoiceNumber();

    _invoiceNumberController = TextEditingController(text: initialInvNumber);
    _customerNameController =
        TextEditingController(text: source?.customerName ?? '');
    _customerPhoneController =
        TextEditingController(text: source?.customerPhone ?? '');
    _customerAddressController =
        TextEditingController(text: source?.customerAddress ?? '');

    _isDiscountPercent = source?.isDiscountPercent ?? false;
    _discountController = TextEditingController(
      text: (source != null && source.discountValue > 0)
          ? _trimTrailingZero(source.discountValue)
          : '',
    );
    _taxController = TextEditingController(
      text: (source != null && source.taxPercent > 0)
          ? _trimTrailingZero(source.taxPercent)
          : '',
    );

    final defaultNote = invoiceService.businessProfile.footerNote.trim();
    _notesController = TextEditingController(
      text: source?.notes ?? (defaultNote.isNotEmpty ? defaultNote : ''),
    );

    _issueDate = widget.invoiceToEdit?.issueDate ?? DateTime.now();
    _dueDate = widget.invoiceToEdit != null
        ? widget.invoiceToEdit!.dueDate
        : (widget.copyFrom?.dueDate != null
            ? DateTime.now().add(const Duration(days: 7))
            : null);

    if (source != null && source.items.isNotEmpty) {
      for (final item in source.items) {
        _addItemRow(
          name: item.name,
          qty: _trimTrailingZero(item.quantity),
          price: item.unitPrice > 0 ? _trimTrailingZero(item.unitPrice) : '',
          shouldSetState: false,
        );
      }
    } else {
      _addItemRow(shouldSetState: false);
    }

    _discountController.addListener(_onValueChanged);
    _taxController.addListener(_onValueChanged);
  }

  String _trimTrailingZero(double v) {
    if (v == v.roundToDouble()) return v.toStringAsFixed(0);
    return v.toStringAsFixed(2);
  }

  void _onValueChanged() {
    if (mounted) setState(() {});
  }

  void _addItemRow({
    String name = '',
    String qty = '1',
    String price = '',
    bool shouldSetState = true,
  }) {
    final row = _ItemRowControllers(name: name, qty: qty, price: price);
    row.qtyController.addListener(_onValueChanged);
    row.priceController.addListener(_onValueChanged);
    _itemRows.add(row);
    if (shouldSetState && mounted) {
      setState(() {});
    }
  }

  void _removeItemRow(int index) {
    if (_itemRows.length <= 1) return;
    final removed = _itemRows.removeAt(index);
    removed.qtyController.removeListener(_onValueChanged);
    removed.priceController.removeListener(_onValueChanged);
    removed.dispose();
    setState(() {});
  }

  @override
  void dispose() {
    _invoiceNumberController.dispose();
    _customerNameController.dispose();
    _customerPhoneController.dispose();
    _customerAddressController.dispose();
    _discountController.removeListener(_onValueChanged);
    _taxController.removeListener(_onValueChanged);
    _discountController.dispose();
    _taxController.dispose();
    _notesController.dispose();
    for (final row in _itemRows) {
      row.qtyController.removeListener(_onValueChanged);
      row.priceController.removeListener(_onValueChanged);
      row.dispose();
    }
    super.dispose();
  }

  double get _subtotal =>
      _itemRows.fold(0.0, (sum, row) => sum + row.lineTotal);

  double get _discountValue =>
      (double.tryParse(_discountController.text.trim()) ?? 0.0)
          .clamp(0.0, 999999999.0);

  double get _discountAmount {
    if (_discountValue <= 0 || _subtotal <= 0) return 0.0;
    final raw = _isDiscountPercent
        ? _subtotal * (_discountValue / 100.0)
        : _discountValue;
    return raw.clamp(0.0, _subtotal).toDouble();
  }

  double get _taxPercent =>
      (double.tryParse(_taxController.text.trim()) ?? 0.0).clamp(0.0, 100.0);

  double get _taxAmount {
    final taxable = (_subtotal - _discountAmount).clamp(0.0, double.infinity);
    return taxable * (_taxPercent / 100.0);
  }

  double get _grandTotal =>
      (_subtotal - _discountAmount).clamp(0.0, double.infinity) + _taxAmount;

  Future<void> _pickIssueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _issueDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _issueDate = picked);
    }
  }

  Future<void> _pickDueDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _dueDate ?? _issueDate.add(const Duration(days: 7)),
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked != null && mounted) {
      setState(() => _dueDate = picked);
    }
  }

  Future<void> _pickContactFromFollowUps() async {
    final followUps =
        Provider.of<FollowUpService>(context, listen: false).followUps;

    // Deduplicate contacts by lowercase name + phone
    final Map<String, FollowUp> uniqueContacts = {};
    for (final f in followUps) {
      final key =
          '${f.contactName.trim().toLowerCase()}|${f.phoneNumber?.trim() ?? ''}';
      uniqueContacts.putIfAbsent(key, () => f);
    }
    final contacts = uniqueContacts.values.toList();

    if (contacts.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No contacts found in Follow-ups yet.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final selected = await showModalBottomSheet<FollowUp>(
      context: context,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Row(
                children: [
                  Icon(Icons.contacts_rounded, color: Color(0xFF006D5B)),
                  SizedBox(width: 10),
                  Text(
                    'Pick Contact from Follow-ups',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ListView.builder(
                shrinkWrap: true,
                itemCount: contacts.length,
                itemBuilder: (_, index) {
                  final c = contacts[index];
                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor:
                          const Color(0xFF006D5B).withValues(alpha: 0.12),
                      child: Text(
                        c.contactName.isNotEmpty
                            ? c.contactName[0].toUpperCase()
                            : '?',
                        style: const TextStyle(
                          color: Color(0xFF006D5B),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    title: Text(c.contactName),
                    subtitle: c.phoneNumber != null && c.phoneNumber!.isNotEmpty
                        ? Text(c.phoneNumber!)
                        : null,
                    onTap: () => Navigator.pop(ctx, c),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );

    if (selected != null && mounted) {
      setState(() {
        _customerNameController.text = selected.contactName;
        if (selected.phoneNumber != null && selected.phoneNumber!.isNotEmpty) {
          _customerPhoneController.text = selected.phoneNumber!;
        }
      });
    }
  }

  Future<void> _saveInvoice() async {
    if (!_formKey.currentState!.validate()) return;

    final List<InvoiceItem> items = [];
    for (final row in _itemRows) {
      final name = row.nameController.text.trim();
      final qty = row.quantity;
      final price = row.unitPrice;
      if (name.isEmpty) continue;
      if (qty <= 0) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Quantity for "$name" must be greater than 0.'),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      items.add(InvoiceItem(name: name, quantity: qty, unitPrice: price));
    }

    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please add at least one line item.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    try {
      final invoiceService =
          Provider.of<InvoiceService>(context, listen: false);
      final txService =
          Provider.of<TransactionService>(context, listen: false);
      final isPaid = _status == InvoiceStatus.paid;

      if (_isEditing) {
        final existing = widget.invoiceToEdit!;
        final DateTime? resolvedPaidAt =
            isPaid ? (existing.paidAt ?? DateTime.now()) : null;
        final updated = existing.copyWith(
          invoiceNumber: _invoiceNumberController.text.trim(),
          customerName: _customerNameController.text.trim(),
          customerPhone: _customerPhoneController.text.trim().isEmpty
              ? null
              : _customerPhoneController.text.trim(),
          customerAddress: _customerAddressController.text.trim().isEmpty
              ? null
              : _customerAddressController.text.trim(),
          issueDate: _issueDate,
          dueDate: _dueDate,
          clearDueDate: _dueDate == null,
          items: items,
          discountValue: _discountValue,
          isDiscountPercent: _isDiscountPercent,
          taxPercent: _taxPercent,
          notes: _notesController.text.trim().isEmpty
              ? null
              : _notesController.text.trim(),
          status: _status,
          paidAt: resolvedPaidAt,
          clearPaidAt: !isPaid,
        );
        await invoiceService.updateInvoice(updated);

        if (isPaid && _recordCashIn && existing.linkedTransactionId == null) {
          await txService.addTransaction(
            'Invoice ${updated.invoiceNumber} - ${updated.customerName}',
            updated.grandTotal,
            TransactionType.income,
            resolvedPaidAt ?? DateTime.now(),
            _paymentMethod,
            'Sales',
          );
          final linkedTxId = txService.transactions.isNotEmpty
              ? txService.transactions.first.id
              : null;
          if (linkedTxId != null) {
            await invoiceService.markAsPaid(
              updated.id,
              linkedTransactionId: linkedTxId,
            );
          }
        }
      } else {
        final created = await invoiceService.createInvoice(
          invoiceNumber: _invoiceNumberController.text.trim(),
          customerName: _customerNameController.text.trim(),
          customerPhone: _customerPhoneController.text.trim(),
          customerAddress: _customerAddressController.text.trim(),
          issueDate: _issueDate,
          dueDate: _dueDate,
          items: items,
          discountValue: _discountValue,
          isDiscountPercent: _isDiscountPercent,
          taxPercent: _taxPercent,
          notes: _notesController.text.trim(),
          status: _status,
        );

        if (isPaid && _recordCashIn) {
          await txService.addTransaction(
            'Invoice ${created.invoiceNumber} - ${created.customerName}',
            created.grandTotal,
            TransactionType.income,
            DateTime.now(),
            _paymentMethod,
            'Sales',
          );
          final linkedTxId = txService.transactions.isNotEmpty
              ? txService.transactions.first.id
              : null;
          if (linkedTxId != null) {
            await invoiceService.markAsPaid(
              created.id,
              linkedTransactionId: linkedTxId,
            );
          }
        }
      }

      if (mounted) {
        Navigator.of(context).pop(true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEditing
                  ? 'Invoice updated successfully!'
                  : 'Invoice created successfully!',
            ),
            backgroundColor: const Color(0xFF006D5B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save invoice: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _openDraftPreview() {
    final items = <InvoiceItem>[];
    for (final row in _itemRows) {
      final name = row.nameController.text.trim();
      if (name.isEmpty) continue;
      items.add(
        InvoiceItem(
          name: name,
          quantity: row.quantity > 0 ? row.quantity : 1.0,
          unitPrice: row.unitPrice,
        ),
      );
    }

    if (items.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add at least one item name to preview the invoice.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final draft = Invoice(
      id: widget.invoiceToEdit?.id ?? 'draft',
      invoiceNumber: _invoiceNumberController.text.trim().isNotEmpty
          ? _invoiceNumberController.text.trim()
          : 'INV-0001',
      customerName: _customerNameController.text.trim().isNotEmpty
          ? _customerNameController.text.trim()
          : 'Customer Name',
      customerPhone: _customerPhoneController.text.trim().isEmpty
          ? null
          : _customerPhoneController.text.trim(),
      customerAddress: _customerAddressController.text.trim().isEmpty
          ? null
          : _customerAddressController.text.trim(),
      issueDate: _issueDate,
      dueDate: _dueDate,
      items: items,
      discountValue: _discountValue,
      isDiscountPercent: _isDiscountPercent,
      taxPercent: _taxPercent,
      notes: _notesController.text.trim().isEmpty
          ? null
          : _notesController.text.trim(),
      status: _status,
      bookId: widget.invoiceToEdit?.bookId ?? 'default-book',
      createdAt: widget.invoiceToEdit?.createdAt ?? DateTime.now(),
      paidAt: _status == InvoiceStatus.paid
          ? (widget.invoiceToEdit?.paidAt ?? DateTime.now())
          : null,
    );

    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => InvoicePreviewScreen(
          invoice: draft,
          isDraftPreview: true,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = Provider.of<SettingsService>(context);
    final dateFmt = DateFormat('dd MMM yyyy');
    final moneyFmt = NumberFormat('#,##0.00', 'en_US');
    String fmtMoney(double v) => '${settings.currencySymbol} ${moneyFmt.format(v)}';

    return Scaffold(
      appBar: AppBar(
        title: Text(
          _isEditing
              ? 'Edit Invoice'
              : (widget.copyFrom != null ? 'Duplicate Invoice' : 'New Invoice'),
        ),
        elevation: 0,
        actions: [
          TextButton.icon(
            onPressed: _openDraftPreview,
            icon: const Icon(Icons.visibility_outlined, size: 18),
            label: const Text('Preview'),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Invoice Metadata Card
                _sectionHeader(theme, 'Invoice Details', Icons.receipt_long_rounded),
                const SizedBox(height: 10),
                TextFormField(
                  controller: _invoiceNumberController,
                  decoration: InputDecoration(
                    labelText: 'Invoice Number',
                    prefixIcon: const Icon(Icons.tag_rounded),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty)
                      ? 'Invoice number is required'
                      : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        onTap: _pickIssueDate,
                        borderRadius: BorderRadius.circular(12),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Issue Date',
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 14,
                            ),
                            prefixIcon: const Icon(
                              Icons.calendar_today_rounded,
                              size: 18,
                            ),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            dateFmt.format(_issueDate),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: InkWell(
                        onTap: _pickDueDate,
                        borderRadius: BorderRadius.circular(12),
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Due Date',
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 14,
                            ),
                            prefixIcon: const Icon(
                              Icons.event_rounded,
                              size: 18,
                            ),
                            suffixIcon: _dueDate != null
                                ? IconButton(
                                    icon: const Icon(Icons.close_rounded, size: 18),
                                    onPressed: () => setState(() => _dueDate = null),
                                  )
                                : null,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            _dueDate != null ? dateFmt.format(_dueDate!) : 'Not set',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _dueDate != null
                                  ? null
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Text(
                  'Payment Status',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _buildStatusOption(
                        theme: theme,
                        label: 'Unpaid',
                        icon: Icons.pending_actions_outlined,
                        selected: _status == InvoiceStatus.unpaid,
                        activeColor: const Color(0xFFB45309),
                        onTap: () =>
                            setState(() => _status = InvoiceStatus.unpaid),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _buildStatusOption(
                        theme: theme,
                        label: 'Paid',
                        icon: Icons.check_circle_outline,
                        selected: _status == InvoiceStatus.paid,
                        activeColor: const Color(0xFF006D5B),
                        onTap: () =>
                            setState(() => _status = InvoiceStatus.paid),
                      ),
                    ),
                  ],
                ),
                if (_status == InvoiceStatus.paid &&
                    widget.invoiceToEdit?.linkedTransactionId == null) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.fromLTRB(10, 6, 12, 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFF006D5B).withValues(alpha: 0.06),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: const Color(0xFF006D5B).withValues(alpha: 0.25),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        CheckboxListTile(
                          value: _recordCashIn,
                          onChanged: (val) =>
                              setState(() => _recordCashIn = val ?? false),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          activeColor: const Color(0xFF006D5B),
                          title: const Text(
                            'Also add as Cash In to current book',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          subtitle: Text(
                            'Book: ${Provider.of<TransactionService>(context, listen: false).currentBookName}',
                            style: TextStyle(
                              fontSize: 12,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (_recordCashIn) ...[
                          const SizedBox(height: 6),
                          DropdownButtonFormField<PaymentMethod>(
                            initialValue: _paymentMethod,
                            isExpanded: true,
                            decoration: InputDecoration(
                              labelText: 'Payment Method',
                              isDense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 10,
                              ),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            items: const [
                              DropdownMenuItem(
                                value: PaymentMethod.cash,
                                child: Text('Cash'),
                              ),
                              DropdownMenuItem(
                                value: PaymentMethod.bankTransfer,
                                child: Text('Bank Transfer'),
                              ),
                              DropdownMenuItem(
                                value: PaymentMethod.online,
                                child: Text('Online Payment'),
                              ),
                              DropdownMenuItem(
                                value: PaymentMethod.card,
                                child: Text('Card'),
                              ),
                            ],
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => _paymentMethod = val);
                              }
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                ] else if (_status == InvoiceStatus.paid &&
                    widget.invoiceToEdit?.linkedTransactionId != null) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      const Icon(
                        Icons.link_rounded,
                        size: 16,
                        color: Color(0xFF006D5B),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Payment already linked to Cash Book.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: const Color(0xFF006D5B),
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],

                const SizedBox(height: 22),

                // 2. Customer Details
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _sectionHeader(theme, 'Bill To (Customer)', Icons.person_outline_rounded),
                    ActionChip(
                      avatar: const Icon(
                        Icons.contacts_rounded,
                        size: 16,
                        color: Color(0xFF006D5B),
                      ),
                      label: const Text('Pick Contact'),
                      onPressed: _pickContactFromFollowUps,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _customerNameController,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Customer / Client Name *',
                    prefixIcon: const Icon(Icons.person_rounded),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  validator: (val) => (val == null || val.trim().isEmpty)
                      ? 'Customer name is required'
                      : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _customerPhoneController,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: 'Phone (Optional)',
                    prefixIcon: const Icon(Icons.phone_rounded),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _customerAddressController,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: 'Address (Optional)',
                    prefixIcon: const Icon(Icons.location_on_outlined),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                // 3. Dynamic Line Items
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    _sectionHeader(theme, 'Line Items', Icons.list_alt_rounded),
                    TextButton.icon(
                      onPressed: () => _addItemRow(),
                      icon: const Icon(Icons.add_circle_outline_rounded, size: 18),
                      label: const Text('Add Item'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ...List.generate(_itemRows.length, (index) {
                  final row = _itemRows[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: BorderSide(
                        color: theme.colorScheme.outlineVariant.withValues(alpha: 0.6),
                      ),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF006D5B)
                                      .withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'Item #${index + 1}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF006D5B),
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Text(
                                fmtMoney(row.lineTotal),
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: const Color(0xFF006D5B),
                                ),
                              ),
                              if (_itemRows.length > 1) ...[
                                const SizedBox(width: 4),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                    minWidth: 32,
                                    minHeight: 32,
                                  ),
                                  icon: Icon(
                                    Icons.delete_outline_rounded,
                                    size: 20,
                                    color: theme.colorScheme.error,
                                  ),
                                  tooltip: 'Remove item',
                                  onPressed: () => _removeItemRow(index),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 10),
                          TextFormField(
                            controller: row.nameController,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: InputDecoration(
                              labelText: 'Item Name *',
                              hintText: 'e.g. Consulting, Product...',
                              isDense: true,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            validator: (val) {
                              if (index == 0 &&
                                  (val == null || val.trim().isEmpty)) {
                                return 'Enter item name';
                              }
                              return null;
                            },
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: [
                              Expanded(
                                flex: 2,
                                child: TextFormField(
                                  controller: row.qtyController,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'^\d*\.?\d{0,2}'),
                                    ),
                                  ],
                                  decoration: InputDecoration(
                                    labelText: 'Qty',
                                    isDense: true,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                flex: 3,
                                child: TextFormField(
                                  controller: row.priceController,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                                  inputFormatters: [
                                    FilteringTextInputFormatter.allow(
                                      RegExp(r'^\d*\.?\d{0,2}'),
                                    ),
                                  ],
                                  decoration: InputDecoration(
                                    labelText:
                                        'Unit Price (${settings.currencySymbol})',
                                    isDense: true,
                                    border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                  ),
                                  validator: (val) {
                                    if (row.nameController.text
                                            .trim()
                                            .isNotEmpty &&
                                        (double.tryParse(val?.trim() ?? '') ??
                                                -1) <
                                            0) {
                                      return 'Invalid';
                                    }
                                    return null;
                                  },
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                }),

                const SizedBox(height: 18),

                // 4. Discount, Tax & Notes
                _sectionHeader(theme, 'Discount, Tax & Notes', Icons.tune_rounded),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextFormField(
                        controller: _discountController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                        ],
                        decoration: InputDecoration(
                          labelText: _isDiscountPercent
                              ? 'Discount (%)'
                              : 'Discount (${settings.currencySymbol})',
                          hintText: '0',
                          suffixIcon: Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: TextButton(
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                                backgroundColor: const Color(0xFF006D5B)
                                    .withValues(alpha: 0.12),
                                foregroundColor: const Color(0xFF006D5B),
                                minimumSize: const Size(44, 32),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              onPressed: () {
                                setState(
                                  () => _isDiscountPercent = !_isDiscountPercent,
                                );
                              },
                              child: Text(
                                _isDiscountPercent
                                    ? '%'
                                    : settings.currencySymbol,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ),
                          suffixIconConstraints: const BoxConstraints(
                            minHeight: 32,
                            minWidth: 48,
                          ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _taxController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
                        ],
                        decoration: InputDecoration(
                          labelText: 'Tax (%)',
                          hintText: '0',
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _notesController,
                  minLines: 2,
                  maxLines: 4,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: 'Notes / Payment Terms',
                    hintText: 'e.g. Bank / EasyPaisa details or thank you note',
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),

                const SizedBox(height: 22),

                // 5. Totals Summary Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: const Color(0xFF006D5B).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFF006D5B).withValues(alpha: 0.25),
                    ),
                  ),
                  child: Column(
                    children: [
                      _summaryRow(theme, 'Subtotal', fmtMoney(_subtotal)),
                      if (_discountAmount > 0) ...[
                        const SizedBox(height: 6),
                        _summaryRow(
                          theme,
                          _isDiscountPercent
                              ? 'Discount (${_trimTrailingZero(_discountValue)}%)'
                              : 'Discount',
                          '- ${fmtMoney(_discountAmount)}',
                        ),
                      ],
                      if (_taxAmount > 0) ...[
                        const SizedBox(height: 6),
                        _summaryRow(
                          theme,
                          'Tax (${_trimTrailingZero(_taxPercent)}%)',
                          fmtMoney(_taxAmount),
                        ),
                      ],
                      const Divider(height: 18),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Grand Total',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            fmtMoney(_grandTotal),
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF006D5B),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 22),

                // Save Button
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: ElevatedButton.icon(
                    onPressed: _isSaving ? null : _saveInvoice,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF006D5B),
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: _isSaving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.save_rounded),
                    label: Text(
                      _isSaving
                          ? 'Saving...'
                          : (_isEditing ? 'Update Invoice' : 'Save Invoice'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionHeader(ThemeData theme, String title, IconData icon) {
    return Row(
      children: [
        Icon(icon, size: 18, color: const Color(0xFF006D5B)),
        const SizedBox(width: 8),
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.bold,
            color: const Color(0xFF006D5B),
          ),
        ),
      ],
    );
  }

  Widget _summaryRow(ThemeData theme, String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        Text(
          value,
          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
      ],
    );
  }

  Widget _buildStatusOption({
    required ThemeData theme,
    required String label,
    required IconData icon,
    required bool selected,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    final bgColor = selected
        ? activeColor.withValues(alpha: 0.12)
        : theme.colorScheme.surfaceContainerLow;
    final borderColor = selected
        ? activeColor
        : theme.colorScheme.outlineVariant;
    final fgColor = selected
        ? activeColor
        : theme.colorScheme.onSurfaceVariant;

    return Material(
      color: bgColor,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: borderColor,
              width: selected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: fgColor),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: fgColor,
                    fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
