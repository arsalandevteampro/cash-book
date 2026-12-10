import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';

/// Checks Google Play Store for app updates on Android and handles flexible/immediate updates.
class AppUpdateService {
  AppUpdateService._();

  static bool _hasCheckedThisSession = false;

  /// Checks for an available Play Store update once per app session.
  /// Returns `true` if an update prompt or install snackbar was shown.
  static Future<bool> checkForUpdate(BuildContext context) async {
    if (kIsWeb || !Platform.isAndroid || _hasCheckedThisSession) {
      return false;
    }
    _hasCheckedThisSession = true;

    try {
      final info = await InAppUpdate.checkForUpdate();

      if (info.installStatus == InstallStatus.downloaded) {
        if (context.mounted) {
          _showRestartToUpdateSnackBar(context);
        }
        return true;
      }

      if (info.updateAvailability == UpdateAvailability.updateAvailable) {
        if (info.flexibleUpdateAllowed) {
          final result = await InAppUpdate.startFlexibleUpdate();
          if (result == AppUpdateResult.success && context.mounted) {
            _showRestartToUpdateSnackBar(context);
          }
          return true;
        } else if (info.immediateUpdateAllowed) {
          await InAppUpdate.performImmediateUpdate();
          return true;
        }
      }
    } catch (e) {
      // Expected on debug, emulator, or sideloaded builds not installed via Play Store.
      debugPrint('[AppUpdate] Skipping in-app update check: $e');
    }

    return false;
  }

  static void _showRestartToUpdateSnackBar(BuildContext context) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 8),
        content: const Text('A new Cash Book update is ready to install.'),
        action: SnackBarAction(
          label: 'Restart',
          onPressed: () {
            InAppUpdate.completeFlexibleUpdate().catchError((Object e) {
              debugPrint('[AppUpdate] Failed to complete flexible update: $e');
            });
          },
        ),
      ),
    );
  }
}
