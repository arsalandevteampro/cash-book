import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';
import 'package:provider/provider.dart';

import '../ads/invoice_interstitial_ad_manager.dart';
import '../models/invoice.dart';
import '../services/connectivity_helper.dart';
import '../services/invoice_pdf_service.dart';
import '../services/invoice_service.dart';
import '../services/settings_service.dart';

/// Displays the exact generated A4 PDF document rendered by [InvoicePdfService],
/// with Print, Download PDF, and Share / WhatsApp actions.
class InvoicePreviewScreen extends StatefulWidget {
  final Invoice invoice;
  final BusinessProfile? profileOverride;
  final bool isDraftPreview;

  const InvoicePreviewScreen({
    super.key,
    required this.invoice,
    this.profileOverride,
    this.isDraftPreview = false,
  });

  @override
  State<InvoicePreviewScreen> createState() => _InvoicePreviewScreenState();
}

class _InvoicePreviewScreenState extends State<InvoicePreviewScreen> {
  static const Color _primary = Color(0xFF006D5B);

  bool _isWorking = false;
  Future<Uint8List>? _pdfBytesFuture;

  Future<Uint8List> _getPdfBytes() {
    if (_pdfBytesFuture != null) return _pdfBytesFuture!;

    final invoiceService = Provider.of<InvoiceService>(context, listen: false);
    final settings = Provider.of<SettingsService>(context, listen: false);
    final profile = widget.profileOverride ?? invoiceService.businessProfile;

    _pdfBytesFuture = InvoicePdfService.buildPdfBytes(
      invoice: widget.invoice,
      profile: profile,
      currencySymbol: settings.currencySymbol,
      formatCurrency: settings.formatCurrency,
    );
    return _pdfBytesFuture!;
  }

  Future<void> _executePrintPdf() async {
    try {
      await Printing.layoutPdf(
        onLayout: (_) => _getPdfBytes(),
        name: 'CashBook_Invoice_${widget.invoice.invoiceNumber}',
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open print dialog: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _executePdfAction({required bool isShare}) async {
    final invoiceService = Provider.of<InvoiceService>(context, listen: false);
    final settings = Provider.of<SettingsService>(context, listen: false);
    final profile = widget.profileOverride ?? invoiceService.businessProfile;

    try {
      if (isShare) {
        await InvoicePdfService.sharePdf(
          invoice: widget.invoice,
          profile: profile,
          currencySymbol: settings.currencySymbol,
          formatCurrency: settings.formatCurrency,
        );
      } else {
        final path = await InvoicePdfService.downloadPdf(
          invoice: widget.invoice,
          profile: profile,
          currencySymbol: settings.currencySymbol,
          formatCurrency: settings.formatCurrency,
        );
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('PDF saved: $path'),
              backgroundColor: _primary,
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to generate PDF: $e'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _runAdGatedAction({
    required String offlineMessage,
    required Future<void> Function() onProceed,
  }) async {
    if (_isWorking) return;
    setState(() => _isWorking = true);

    final hasInternet = await ConnectivityHelper.hasInternetConnection();
    if (!mounted) return;
    if (!hasInternet) {
      setState(() => _isWorking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(offlineMessage),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    await InvoiceInterstitialAdManager.instance.showAdThen(
      onComplete: () {
        unawaited(_finishProceed(onProceed));
      },
    );
  }

  Future<void> _finishProceed(Future<void> Function() onProceed) async {
    try {
      if (mounted) {
        await onProceed();
      }
    } finally {
      if (mounted) {
        setState(() => _isWorking = false);
      }
    }
  }

  Future<void> _onPrintTap() => _runAdGatedAction(
        offlineMessage:
            'Please check your internet connection to print this invoice.',
        onProceed: _executePrintPdf,
      );

  Future<void> _onDownloadTap() => _runAdGatedAction(
        offlineMessage:
            'Please check your internet connection to download this invoice.',
        onProceed: () => _executePdfAction(isShare: false),
      );

  Future<void> _onShareTap() => _runAdGatedAction(
        offlineMessage:
            'Please check your internet connection to share this invoice.',
        onProceed: () => _executePdfAction(isShare: true),
      );

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isDraftPreview
              ? 'PDF Preview (Draft)'
              : 'PDF Preview • ${widget.invoice.invoiceNumber}',
        ),
        elevation: 0,
        actions: [
          if (!widget.isDraftPreview)
            IconButton(
              icon: const Icon(Icons.print_rounded),
              tooltip: 'Print PDF',
              onPressed: _isWorking ? null : _onPrintTap,
            ),
        ],
      ),
      body: PdfPreview(
        build: (_) => _getPdfBytes(),
        useActions: false,
        allowPrinting: false,
        allowSharing: false,
        canChangeOrientation: false,
        canChangePageFormat: false,
        canDebug: false,
        dpi: 180,
        maxPageWidth: 700,
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        previewPageMargin: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        loadingWidget: const Center(child: CircularProgressIndicator()),
        pdfPreviewPageDecoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(6),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.10),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        scrollViewDecoration: BoxDecoration(
          color: isDark ? const Color(0xFF0F172A) : const Color(0xFFEFF3F2),
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          decoration: BoxDecoration(
            color: Theme.of(context).scaffoldBackgroundColor,
            border: Border(
              top: BorderSide(
                color: Theme.of(context)
                    .colorScheme
                    .outlineVariant
                    .withValues(alpha: 0.4),
              ),
            ),
          ),
          child: widget.isDraftPreview
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Live PDF Preview — save invoice to download or share',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _primary,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.edit_rounded, size: 18),
                        label: const Text('Back to Edit'),
                      ),
                    ),
                  ],
                )
              : (_isWorking
                  ? SizedBox(
                      height: 46,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'Preparing invoice...',
                            style: Theme.of(context)
                                .textTheme
                                .bodyMedium
                                ?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              side: const BorderSide(
                                color: _primary,
                                width: 1.5,
                              ),
                              foregroundColor: _primary,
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
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              backgroundColor: _primary,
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
                    )),
        ),
      ),
    );
  }
}
