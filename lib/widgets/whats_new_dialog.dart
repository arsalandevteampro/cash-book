import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

const String _whatsNewKey = 'whats_new_last_seen_id';

/// Update this identifier on future major releases to show a fresh What's New dialog.
const String currentWhatsNewId = 'v1_1_3_more_apps';

/// Shows a one-time What's New announcement dialog for the current release.
/// Returns `true` if the dialog was shown.
Future<bool> maybeShowWhatsNewDialog(
  BuildContext context, {
  required Future<void> Function() onExploreMoreApps,
}) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getString(_whatsNewKey) == currentWhatsNewId) {
    return false;
  }

  String version = '1.1.3';
  try {
    final info = await PackageInfo.fromPlatform();
    if (info.version.trim().isNotEmpty) {
      version = info.version.trim();
    }
  } catch (_) {}

  await Future<void>.delayed(const Duration(milliseconds: 700));
  if (!context.mounted) {
    return false;
  }

  await prefs.setString(_whatsNewKey, currentWhatsNewId);

  if (!context.mounted) {
    return false;
  }

  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (dialogContext) => _WhatsNewDialog(
      version: version,
      onExploreMoreApps: onExploreMoreApps,
    ),
  );

  return true;
}

class _WhatsNewDialog extends StatelessWidget {
  final String version;
  final Future<void> Function() onExploreMoreApps;

  const _WhatsNewDialog({
    required this.version,
    required this.onExploreMoreApps,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 26, 20, 18),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: const Color(0xFF006D5B).withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  color: Color(0xFF00D084),
                  size: 36,
                ),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF006D5B).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'NEW UPDATE • v$version',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.5,
                    color: Color(0xFF006D5B),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                "What's New in Cash Book",
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF006D5B),
                ),
              ),
              const SizedBox(height: 18),
              const _HighlightItem(
                icon: Icons.apps_rounded,
                title: 'Explore More Apps',
                subtitle:
                    'Discover our other useful apps & early access releases right inside Settings.',
              ),
              const SizedBox(height: 12),
              const _HighlightItem(
                icon: Icons.chat_bubble_outline_rounded,
                title: 'Custom WhatsApp Reminders',
                subtitle:
                    'Personalize English payment reminders with smart tags and live preview.',
              ),
              const SizedBox(height: 12),
              const _HighlightItem(
                icon: Icons.bolt_rounded,
                title: 'Performance & Smoothness',
                subtitle:
                    'Faster experience with optimized background data usage.',
              ),
              const SizedBox(height: 22),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () async {
                    Navigator.of(context).pop();
                    await onExploreMoreApps();
                  },
                  icon: const Icon(Icons.apps_rounded, size: 20),
                  label: const Text('Explore More Apps'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF006D5B),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Got It'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HighlightItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _HighlightItem({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xFF006D5B).withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 20,
            color: const Color(0xFF006D5B),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
