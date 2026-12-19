import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../ads/invoice_interstitial_ad_manager.dart';
import '../models/follow_up.dart';
import '../models/invoice.dart';
import '../models/transaction.dart';
import '../services/connectivity_helper.dart';
import '../services/follow_up_service.dart';
import '../services/invoice_pdf_service.dart';
import '../services/invoice_service.dart';
import '../services/settings_service.dart';
import '../services/transaction_service.dart';
import 'create_invoice_screen.dart';
import 'invoice_preview_screen.dart';

enum _InvoiceFilter {
  all,
  unpaid,
  paid,
  overdue,
}

/// Main Invoice Generator hub showing KPIs, filters, business profile setup, and invoice actions.
class InvoicesScreen extends StatefulWidget {
  const InvoicesScreen({super.key});

  @override
  State<InvoicesScreen> createState() => _InvoicesScreenState();
}

class _InvoicesScreenState extends State<InvoicesScreen> {
  final TextEditingController _searchController = TextEditingController();
  _InvoiceFilter _selectedFilter = _InvoiceFilter.all;
  bool _isSearching = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        Provider.of<InvoiceService>(context, listen: false).loadInvoices();
      }
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Invoice> _applyFilters(List<Invoice> all) {
    final query = _searchController.text.trim().toLowerCase();
    return all.where((inv) {
      final matchesFilter = switch (_selectedFilter) {
        _InvoiceFilter.all => true,
        _InvoiceFilter.unpaid => !inv.isPaid,
        _InvoiceFilter.paid => inv.isPaid,
        _InvoiceFilter.overdue => inv.isOverdue,
      };
      if (!matchesFilter) return false;
      if (query.isEmpty) return true;
      return inv.customerName.toLowerCase().contains(query) ||
          inv.invoiceNumber.toLowerCase().contains(query) ||
          (inv.customerPhone?.toLowerCase().contains(query) ?? false);
    }).toList();
  }

  Future<void> _showBusinessProfileSheet() async {
    final messenger = ScaffoldMessenger.of(context);
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (_) => _BusinessProfileSheet(parentMessenger: messenger),
    );
  }

  Future<void> _handleMarkAsPaid(Invoice invoice) async {
    final txService = Provider.of<TransactionService>(context, listen: false);
    final invoiceService = Provider.of<InvoiceService>(context, listen: false);
    final settings = Provider.of<SettingsService>(context, listen: false);

    final bool alreadyLinked = invoice.linkedTransactionId != null;
    bool recordInLedger = false;
    PaymentMethod selectedMethod = PaymentMethod.cash;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Mark Invoice as Paid?'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Invoice ${invoice.invoiceNumber} (${settings.formatCurrency(invoice.grandTotal)}) from ${invoice.customerName}.',
              ),
              const SizedBox(height: 12),
              if (alreadyLinked)
                Row(
                  children: [
                    const Icon(
                      Icons.link_rounded,
                      size: 16,
                      color: Color(0xFF006D5B),
                    ),
                    const SizedBox(width: 6),
                    const Expanded(
                      child: Text(
                        'Already linked to a Cash Book entry.',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: Color(0xFF006D5B),
                        ),
                      ),
                    ),
                  ],
                )
              else ...[
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: recordInLedger,
                  activeColor: const Color(0xFF006D5B),
                  onChanged: (val) =>
                      setDialogState(() => recordInLedger = val ?? false),
                  title: Text(
                    'Add as Cash In in "${txService.currentBookName}"',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text(
                    'Automatically logs income to your active ledger.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
                if (recordInLedger) ...[
                  const SizedBox(height: 8),
                  DropdownButtonFormField<PaymentMethod>(
                    initialValue: selectedMethod,
                    decoration: InputDecoration(
                      labelText: 'Payment Method',
                      isDense: true,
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
                        setDialogState(() => selectedMethod = val);
                      }
                    },
                  ),
                ],
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF006D5B),
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Mark Paid'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !mounted) return;

    final bool shouldRecord = !alreadyLinked && recordInLedger;
    String? txId;
    if (shouldRecord) {
      await txService.addTransaction(
        'Invoice ${invoice.invoiceNumber} - ${invoice.customerName}',
        invoice.grandTotal,
        TransactionType.income,
        DateTime.now(),
        selectedMethod,
        'Sales',
      );
      if (txService.transactions.isNotEmpty) {
        txId = txService.transactions.first.id;
      }
    }

    await invoiceService.markAsPaid(
      invoice.id,
      linkedTransactionId: txId ?? invoice.linkedTransactionId,
    );

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            shouldRecord
                ? 'Invoice marked Paid & Cash In recorded!'
                : 'Invoice marked as Paid!',
          ),
          backgroundColor: const Color(0xFF006D5B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _handleScheduleFollowUp(Invoice invoice) async {
    final followUpService =
        Provider.of<FollowUpService>(context, listen: false);
    final invoiceService = Provider.of<InvoiceService>(context, listen: false);

    final now = DateTime.now();
    final due = invoice.dueDate ?? now.add(const Duration(days: 3));
    DateTime reminderTime = DateTime(due.year, due.month, due.day, 9, 0);
    if (!reminderTime.isAfter(now)) {
      final tomorrow = now.add(const Duration(days: 1));
      reminderTime = DateTime(tomorrow.year, tomorrow.month, tomorrow.day, 9, 0);
    }

    await followUpService.addFollowUp(
      title: 'Invoice ${invoice.invoiceNumber}',
      contactName: invoice.customerName,
      phoneNumber: invoice.customerPhone,
      amount: invoice.grandTotal,
      dueDate: reminderTime,
      type: FollowUpType.toReceive,
      note: 'Scheduled from Invoice ${invoice.invoiceNumber}',
    );

    final created = followUpService.followUps
        .where((f) =>
            f.title == 'Invoice ${invoice.invoiceNumber}' &&
            f.contactName == invoice.customerName)
        .toList();
    if (created.isNotEmpty) {
      created.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      await invoiceService.linkFollowUp(invoice.id, created.first.id);
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Follow-up reminder scheduled for this invoice!'),
          backgroundColor: Color(0xFF006D5B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _confirmDelete(Invoice invoice) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Invoice?'),
        content: Text(
          'Delete ${invoice.invoiceNumber} for ${invoice.customerName}? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await Provider.of<InvoiceService>(context, listen: false)
          .deleteInvoice(invoice.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Invoice deleted'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _openPdfSheet(Invoice invoice) {
    final messenger = ScaffoldMessenger.of(context);
    showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => _InvoicePdfActionSheet(
        invoice: invoice,
        parentMessenger: messenger,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final invoiceService = context.watch<InvoiceService>();
    final settings = context.watch<SettingsService>();
    final filtered = _applyFilters(invoiceService.invoices);

    return Scaffold(
      appBar: AppBar(
        title: _isSearching
            ? TextField(
                controller: _searchController,
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Search by customer or INV-...',
                  border: InputBorder.none,
                ),
                onChanged: (_) => setState(() {}),
              )
            : const Text('Invoice Generator'),
        elevation: 0,
        actions: [
          IconButton(
            icon: Icon(_isSearching ? Icons.close_rounded : Icons.search_rounded),
            tooltip: _isSearching ? 'Close Search' : 'Search',
            onPressed: () {
              setState(() {
                if (_isSearching) {
                  _searchController.clear();
                }
                _isSearching = !_isSearching;
              });
            },
          ),
          IconButton(
            icon: const Icon(Icons.storefront_rounded),
            tooltip: 'Business Profile',
            onPressed: _showBusinessProfileSheet,
          ),
        ],
      ),
      body: Column(
        children: [
          // Top KPI Card
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: _buildKpiHeader(theme, invoiceService, settings),
          ),

          // Filter Chips
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _filterChip(
                  'All (${invoiceService.invoices.length})',
                  _InvoiceFilter.all,
                ),
                const SizedBox(width: 8),
                _filterChip(
                  'Unpaid (${invoiceService.unpaidCount})',
                  _InvoiceFilter.unpaid,
                ),
                const SizedBox(width: 8),
                _filterChip(
                  'Paid (${invoiceService.paidCount})',
                  _InvoiceFilter.paid,
                ),
                const SizedBox(width: 8),
                _filterChip(
                  'Overdue (${invoiceService.overdueCount})',
                  _InvoiceFilter.overdue,
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),

          // Invoice List
          Expanded(
            child: invoiceService.isLoading
                ? const Center(child: CircularProgressIndicator())
                : filtered.isEmpty
                    ? _buildEmptyState(theme, invoiceService.businessProfile)
                    : RefreshIndicator(
                        onRefresh: () => invoiceService.loadInvoices(),
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 90),
                          itemCount: filtered.length,
                          itemBuilder: (_, index) => _buildInvoiceCard(
                            theme,
                            filtered[index],
                            settings,
                          ),
                        ),
                      ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF006D5B),
        foregroundColor: Colors.white,
        onPressed: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => const CreateInvoiceScreen(),
            ),
          );
        },
        icon: const Icon(Icons.add_rounded),
        label: const Text('New Invoice'),
      ),
    );
  }

  Widget _buildKpiHeader(
    ThemeData theme,
    InvoiceService service,
    SettingsService settings,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF006D5B), Color(0xFF004D40)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Expanded(
            child: _kpiTile(
              'Total Billed',
              settings.formatCurrency(service.totalBilled),
              Colors.white,
            ),
          ),
          Container(
            width: 1,
            height: 34,
            color: Colors.white.withValues(alpha: 0.2),
          ),
          Expanded(
            child: _kpiTile(
              'Collected',
              settings.formatCurrency(service.totalPaid),
              const Color(0xFF69F0AE),
            ),
          ),
          Container(
            width: 1,
            height: 34,
            color: Colors.white.withValues(alpha: 0.2),
          ),
          Expanded(
            child: _kpiTile(
              'Pending',
              settings.formatCurrency(service.totalPending),
              const Color(0xFFFFD180),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kpiTile(String label, String value, Color valueColor) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              color: Colors.white.withValues(alpha: 0.8),
            ),
          ),
          const SizedBox(height: 4),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: valueColor,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _filterChip(String label, _InvoiceFilter filter) {
    final selected = _selectedFilter == filter;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: const Color(0xFF006D5B).withValues(alpha: 0.16),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: selected ? FontWeight.bold : FontWeight.w500,
        color: selected ? const Color(0xFF006D5B) : null,
      ),
      onSelected: (_) => setState(() => _selectedFilter = filter),
    );
  }

  Widget _buildEmptyState(ThemeData theme, BusinessProfile profile) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: const Color(0xFF006D5B).withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.receipt_long_rounded,
                size: 46,
                color: Color(0xFF006D5B),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No Invoices Found',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Create professional PDF invoices and share them with customers in one tap.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            if (!profile.isConfigured) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                onPressed: _showBusinessProfileSheet,
                icon: const Icon(Icons.storefront_rounded, size: 18),
                label: const Text('Setup Business Profile'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInvoiceCard(
    ThemeData theme,
    Invoice invoice,
    SettingsService settings,
  ) {
    final dateFmt = DateFormat('dd MMM yyyy');
    final isOverdue = invoice.isOverdue;
    final statusColor = invoice.isPaid
        ? const Color(0xFF00A86B)
        : (isOverdue ? Colors.red.shade700 : Colors.orange.shade800);
    final statusLabel = invoice.isPaid
        ? 'PAID'
        : (isOverdue ? 'OVERDUE' : 'UNPAID');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.55),
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () {
          Navigator.of(context).push(
            MaterialPageRoute(
              builder: (_) => InvoicePreviewScreen(invoice: invoice),
            ),
          );
        },
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Invoice # + Status + Amount + Menu
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF006D5B).withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    invoice.invoiceNumber,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF006D5B),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  settings.formatCurrency(invoice.grandTotal),
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF006D5B),
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert_rounded, size: 20),
                  onSelected: (val) {
                    if (val == 'edit') {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              CreateInvoiceScreen(invoiceToEdit: invoice),
                        ),
                      );
                    } else if (val == 'duplicate') {
                      Navigator.of(context).push(
                        MaterialPageRoute(
                          builder: (_) =>
                              CreateInvoiceScreen(copyFrom: invoice),
                        ),
                      );
                    } else if (val == 'unpaid') {
                      Provider.of<InvoiceService>(context, listen: false)
                          .markAsUnpaid(invoice.id);
                    } else if (val == 'delete') {
                      _confirmDelete(invoice);
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    const PopupMenuItem(
                      value: 'duplicate',
                      child: Text('Duplicate'),
                    ),
                    if (invoice.isPaid)
                      const PopupMenuItem(
                        value: 'unpaid',
                        child: Text('Mark as Unpaid'),
                      ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete', style: TextStyle(color: Colors.red)),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),

            // Row 2: Customer Name & Date Meta
            Text(
              invoice.customerName,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'Issued ${dateFmt.format(invoice.issueDate)}'
              '${invoice.dueDate != null ? ' • Due ${dateFmt.format(invoice.dueDate!)}' : ''}'
              ' • ${invoice.items.length} item${invoice.items.length == 1 ? '' : 's'}',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),

            const SizedBox(height: 12),

            // Row 3: Quick Action Buttons
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    foregroundColor: const Color(0xFF006D5B),
                    side: BorderSide(
                      color: const Color(0xFF006D5B).withValues(alpha: 0.4),
                    ),
                  ),
                  onPressed: () => _openPdfSheet(invoice),
                  icon: const Icon(Icons.picture_as_pdf_rounded, size: 16),
                  label: const Text('PDF / Share'),
                ),
                if (!invoice.isPaid) ...[
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      backgroundColor: const Color(0xFF006D5B),
                      foregroundColor: Colors.white,
                      elevation: 0,
                    ),
                    onPressed: () => _handleMarkAsPaid(invoice),
                    icon: const Icon(Icons.check_circle_outline_rounded, size: 16),
                    label: const Text('Mark Paid'),
                  ),
                  if (invoice.linkedFollowUpId == null)
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _handleScheduleFollowUp(invoice),
                      icon: const Icon(Icons.event_note_rounded, size: 16),
                      label: const Text('Follow-up'),
                    ),
                ],
              ],
            ),
          ],
        ),
        ),
      ),
    );
  }
}

class _InvoicePdfActionSheet extends StatefulWidget {
  final Invoice invoice;
  final ScaffoldMessengerState parentMessenger;

  const _InvoicePdfActionSheet({
    required this.invoice,
    required this.parentMessenger,
  });

  @override
  State<_InvoicePdfActionSheet> createState() => _InvoicePdfActionSheetState();
}

class _InvoicePdfActionSheetState extends State<_InvoicePdfActionSheet> {
  bool _isWorking = false;

  Future<void> _executeAction({required bool isShare}) async {
    if (!mounted) return;

    final invoiceService = Provider.of<InvoiceService>(context, listen: false);
    final settings = Provider.of<SettingsService>(context, listen: false);

    try {
      if (isShare) {
        await InvoicePdfService.sharePdf(
          invoice: widget.invoice,
          profile: invoiceService.businessProfile,
          currencySymbol: settings.currencySymbol,
          formatCurrency: settings.formatCurrency,
        );
        if (mounted) Navigator.pop(context);
      } else {
        final path = await InvoicePdfService.downloadPdf(
          invoice: widget.invoice,
          profile: invoiceService.businessProfile,
          currencySymbol: settings.currencySymbol,
          formatCurrency: settings.formatCurrency,
        );
        if (mounted) Navigator.pop(context);
        widget.parentMessenger.showSnackBar(
          SnackBar(
            content: Text('PDF saved: $path'),
            backgroundColor: const Color(0xFF006D5B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) setState(() => _isWorking = false);
      widget.parentMessenger.showSnackBar(
        SnackBar(
          content: Text('Failed to generate PDF: $e'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _runAdGatedAction({
    required bool isShare,
    required String offlineMessage,
  }) async {
    if (_isWorking) return;
    setState(() => _isWorking = true);

    final hasInternet = await ConnectivityHelper.hasInternetConnection();
    if (!mounted) return;
    if (!hasInternet) {
      Navigator.of(context).pop();
      widget.parentMessenger.showSnackBar(
        SnackBar(
          content: Text(offlineMessage),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    unawaited(
      InvoiceInterstitialAdManager.instance.showAdThen(
        onComplete: () => unawaited(_executeAction(isShare: isShare)),
      ),
    );
  }

  Future<void> _onDownloadTap() => _runAdGatedAction(
        isShare: false,
        offlineMessage:
            'Please check your internet connection to download this invoice.',
      );

  Future<void> _onShareTap() => _runAdGatedAction(
        isShare: true,
        offlineMessage:
            'Please check your internet connection to share this invoice.',
      );

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsService>(context, listen: false);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Invoice ${widget.invoice.invoiceNumber}',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              '${widget.invoice.customerName} • ${settings.formatCurrency(widget.invoice.grandTotal)}',
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
            const SizedBox(height: 20),
            if (_isWorking)
              const Center(
                child: Padding(
                  padding: EdgeInsets.symmetric(vertical: 16),
                  child: CircularProgressIndicator(),
                ),
              )
            else
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        side: const BorderSide(
                          color: Color(0xFF006D5B),
                          width: 1.5,
                        ),
                        foregroundColor: const Color(0xFF006D5B),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _onDownloadTap,
                      icon: const Icon(Icons.file_download_rounded),
                      label: const Text('Download PDF'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: const Color(0xFF006D5B),
                        foregroundColor: Colors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: _onShareTap,
                      icon: const Icon(Icons.share_rounded),
                      label: const Text('Share / WhatsApp'),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _BusinessProfileSheet extends StatefulWidget {
  final ScaffoldMessengerState parentMessenger;

  const _BusinessProfileSheet({required this.parentMessenger});

  @override
  State<_BusinessProfileSheet> createState() => _BusinessProfileSheetState();
}

class _BusinessProfileSheetState extends State<_BusinessProfileSheet> {
  late final TextEditingController _nameCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _addressCtrl;
  late final TextEditingController _prefixCtrl;
  late final TextEditingController _footerCtrl;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    final current =
        Provider.of<InvoiceService>(context, listen: false).businessProfile;
    _nameCtrl = TextEditingController(text: current.businessName);
    _phoneCtrl = TextEditingController(text: current.phone);
    _addressCtrl = TextEditingController(text: current.address);
    _prefixCtrl = TextEditingController(text: current.invoicePrefix);
    _footerCtrl = TextEditingController(text: current.footerNote);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _phoneCtrl.dispose();
    _addressCtrl.dispose();
    _prefixCtrl.dispose();
    _footerCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      final prefix = _prefixCtrl.text.trim();
      final updated = BusinessProfile(
        businessName: _nameCtrl.text.trim(),
        phone: _phoneCtrl.text.trim(),
        address: _addressCtrl.text.trim(),
        footerNote: _footerCtrl.text.trim(),
        invoicePrefix: prefix.isNotEmpty ? prefix : 'INV',
      );
      await Provider.of<InvoiceService>(context, listen: false)
          .saveBusinessProfile(updated);
      if (mounted) {
        Navigator.of(context).pop();
      }
      widget.parentMessenger.showSnackBar(
        const SnackBar(
          content: Text('Business profile saved!'),
          backgroundColor: Color(0xFF006D5B),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          20,
          20,
          MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: const Color(0xFF006D5B).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.storefront_rounded,
                      color: Color(0xFF006D5B),
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Business Profile',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text(
                          'Printed on the header & footer of your PDF invoices',
                          style: TextStyle(fontSize: 12, color: Colors.grey),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _nameCtrl,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Business / Shop Name',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: TextField(
                      controller: _phoneCtrl,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        labelText: 'Phone Number',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _prefixCtrl,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        labelText: 'Prefix',
                        hintText: 'INV',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _addressCtrl,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Business Address',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _footerCtrl,
                minLines: 2,
                maxLines: 3,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Default Notes / Footer Message',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF006D5B),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _isSaving ? null : _save,
                  icon: const Icon(Icons.save_rounded),
                  label: const Text('Save Profile'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
