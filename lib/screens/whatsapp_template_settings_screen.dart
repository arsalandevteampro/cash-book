import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../services/settings_service.dart';
import '../services/transaction_service.dart';
import '../utils/follow_up_launcher.dart';

class WhatsAppTemplateSettingsScreen extends StatefulWidget {
  const WhatsAppTemplateSettingsScreen({super.key});

  @override
  State<WhatsAppTemplateSettingsScreen> createState() =>
      _WhatsAppTemplateSettingsScreenState();
}

class _WhatsAppTemplateSettingsScreenState
    extends State<WhatsAppTemplateSettingsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  late TextEditingController _receiveController;
  late TextEditingController _payController;

  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);

    final settings = Provider.of<SettingsService>(context, listen: false);
    _receiveController =
        TextEditingController(text: settings.reminderTemplateToReceive);
    _payController =
        TextEditingController(text: settings.reminderTemplateToPay);

    _receiveController.addListener(() => setState(() {}));
    _payController.addListener(() => setState(() {}));
    _tabController.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _tabController.dispose();
    _receiveController.dispose();
    _payController.dispose();
    super.dispose();
  }

  TextEditingController get _currentController =>
      _tabController.index == 0 ? _receiveController : _payController;

  void _insertToken(String token) {
    final controller = _currentController;
    final text = controller.text;
    final selection = controller.selection;

    if (selection.start >= 0 && selection.end >= 0) {
      final newText = text.replaceRange(selection.start, selection.end, token);
      controller.value = TextEditingValue(
        text: newText,
        selection: TextSelection.collapsed(
          offset: selection.start + token.length,
        ),
      );
    } else {
      controller.text += token;
      controller.selection = TextSelection.collapsed(
        offset: controller.text.length,
      );
    }
  }

  void _resetCurrentTabToDefault() {
    if (_tabController.index == 0) {
      _receiveController.text = FollowUpLauncher.defaultToReceiveTemplate;
    } else {
      _payController.text = FollowUpLauncher.defaultToPayTemplate;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Reset to default English template'),
        duration: Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _resetAllToDefault() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset All Templates?'),
        content: const Text(
          'This will restore both "To Receive" and "To Pay" templates to standard English defaults.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Reset All'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      final settings = Provider.of<SettingsService>(context, listen: false);
      await settings.resetReminderTemplates();
      setState(() {
        _receiveController.text = FollowUpLauncher.defaultToReceiveTemplate;
        _payController.text = FollowUpLauncher.defaultToPayTemplate;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('All templates restored to default English.'),
            backgroundColor: Color(0xFF006D5B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<void> _saveTemplates() async {
    final settings = Provider.of<SettingsService>(context, listen: false);
    setState(() => _isSaving = true);

    try {
      await settings.setReminderTemplateToReceive(_receiveController.text);
      await settings.setReminderTemplateToPay(_payController.text);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('WhatsApp templates saved successfully!'),
            backgroundColor: Color(0xFF006D5B),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save templates: $e'),
            backgroundColor: Theme.of(context).colorScheme.error,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  String _generatePreviewText({
    required String template,
    required String currencySymbol,
    required String bookName,
  }) {
    final sampleDate = DateFormat('dd MMM yyyy, hh:mm a').format(
      DateTime.now().add(const Duration(days: 3, hours: 2)),
    );
    return FollowUpLauncher.formatTemplate(
      template: template.trim().isNotEmpty
          ? template
          : (_tabController.index == 0
              ? FollowUpLauncher.defaultToReceiveTemplate
              : FollowUpLauncher.defaultToPayTemplate),
      name: 'Ahmed Khan',
      amount: '$currencySymbol 5,000',
      date: sampleDate,
      book: bookName.trim().isNotEmpty ? bookName : 'Cash Book',
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settings = Provider.of<SettingsService>(context);
    final txService = Provider.of<TransactionService>(context, listen: false);
    final currentBookName =
        txService.currentBookName.isNotEmpty ? txService.currentBookName : 'Cash Book';

    return Scaffold(
      appBar: AppBar(
        title: const Text('WhatsApp Templates'),
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.restart_alt_rounded),
            tooltip: 'Reset All to Default',
            onPressed: _resetAllToDefault,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: const Color(0xFF25D366),
          indicatorWeight: 3,
          labelColor: const Color(0xFF25D366),
          unselectedLabelColor: theme.colorScheme.onSurfaceVariant,
          tabs: const [
            Tab(
              icon: Icon(Icons.arrow_downward_rounded, size: 18),
              text: 'To Receive',
            ),
            Tab(
              icon: Icon(Icons.arrow_upward_rounded, size: 18),
              text: 'To Pay',
            ),
          ],
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16.0, 16.0, 16.0, 32.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hint Banner
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF25D366).withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFF25D366).withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(
                      Icons.info_outline_rounded,
                      size: 20,
                      color: Color(0xFF25D366),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Tap the token chips below to quickly insert dynamic values into your reminder text.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Dynamic Token Chips
              Text(
                'Available Dynamic Tokens',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildTokenChip('{name}', 'Customer Name'),
                  _buildTokenChip('{amount}', 'Due Amount'),
                  _buildTokenChip('{date}', 'Due Date & Time'),
                  _buildTokenChip('{book}', 'Book / Store Name'),
                ],
              ),
              const SizedBox(height: 20),

              // Template Editor Input
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _tabController.index == 0
                        ? 'To Receive Template (Receivables)'
                        : 'To Pay Template (Payables)',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      foregroundColor: theme.colorScheme.secondary,
                    ),
                    onPressed: _resetCurrentTabToDefault,
                    icon: const Icon(Icons.restore_rounded, size: 16),
                    label: const Text('Reset this'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _currentController,
                minLines: 5,
                maxLines: 9,
                decoration: InputDecoration(
                  hintText: 'Enter your custom reminder template...',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(
                      color: Color(0xFF25D366),
                      width: 2,
                    ),
                  ),
                  filled: true,
                  fillColor: theme.colorScheme.surfaceContainerHighest
                      .withValues(alpha: 0.35),
                ),
              ),
              const SizedBox(height: 24),

              // Live Preview Card
              Text(
                'Live WhatsApp Preview',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: theme.colorScheme.primary,
                ),
              ),
              const SizedBox(height: 8),
              _buildWhatsAppPreviewCard(
                context,
                previewText: _generatePreviewText(
                  template: _currentController.text,
                  currencySymbol: settings.currencySymbol,
                  bookName: currentBookName,
                ),
              ),
              const SizedBox(height: 32),

              // Save Button
              SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF006D5B),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  onPressed: _isSaving ? null : _saveTemplates,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : const Icon(Icons.save_rounded),
                  label: Text(
                    _isSaving ? 'Saving...' : 'Save Templates',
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
    );
  }

  Widget _buildTokenChip(String token, String description) {
    return ActionChip(
      avatar: const Icon(
        Icons.add_circle_outline_rounded,
        size: 16,
        color: Color(0xFF25D366),
      ),
      label: Text('$token ($description)'),
      labelStyle: const TextStyle(
        fontFamily: 'monospace',
        fontSize: 12,
        fontWeight: FontWeight.w600,
      ),
      backgroundColor: const Color(0xFF25D366).withValues(alpha: 0.08),
      side: BorderSide(
        color: const Color(0xFF25D366).withValues(alpha: 0.3),
      ),
      onPressed: () => _insertToken(token),
    );
  }

  Widget _buildWhatsAppPreviewCard(
    BuildContext context, {
    required String previewText,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bubbleColor = isDark ? const Color(0xFF005C4B) : const Color(0xFFE7FFDB);
    final textColor = isDark ? Colors.white : Colors.black87;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1F2C34) : const Color(0xFFEFEAE2),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.1)
              : Colors.black.withValues(alpha: 0.08),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.chat_bubble_rounded,
                size: 16,
                color: Color(0xFF25D366),
              ),
              const SizedBox(width: 6),
              Text(
                'WhatsApp Message Preview',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white70 : Colors.black54,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: bubbleColor,
                borderRadius: const BorderRadius.only(
                  topLeft: Radius.circular(12),
                  topRight: Radius.circular(12),
                  bottomRight: Radius.circular(12),
                  bottomLeft: Radius.circular(2),
                ),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              child: Text(
                previewText,
                style: TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  color: textColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
