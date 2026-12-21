import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:get/get.dart';

import '../domain/failures/failures.dart';
import 'html_plain_text.dart';

/// Maps API failures to translated snackbars / messages.
class ErrorFeedback {
  static bool isNetwork(Object error) {
    final message = error is RepositoryException
        ? error.message.toLowerCase()
        : error.toString().toLowerCase();
    return message.contains('network') ||
        message.contains('timeout') ||
        message.contains('socket') ||
        message.contains('connection refused') ||
        message.contains('connection reset');
  }

  static String message(Object error, {required String fallbackKey}) {
    if (isNetwork(error)) return 'connection_error'.tr;
    if (error is RepositoryException &&
        error.message.isNotEmpty &&
        error.message != 'Unknown response format') {
      final message = stripHtmlToPlainText(error.message);
      switch (message.toLowerCase()) {
        case 'access denied':
          return 'error_access_denied'.tr;
        case 'invalid session':
          return 'error_session_expired'.tr;
      }
      final limit = RegExp(
        r'Maximum Attachment Limit of\s+(\d+)',
        caseSensitive: false,
      ).firstMatch(message)?.group(1);
      if (limit != null) {
        return 'attachment_document_limit_reached'.trParams({'limit': limit});
      }
      if (message.isNotEmpty) return message;
    }
    return fallbackKey.tr;
  }

  static void snackbar(Object error, {required String fallbackKey}) {
    // Expiration is handled once by the session controller, on the login page.
    // Parallel requests must not queue the same message on the old screen.
    if (error is InvalidSessionException) return;
    _showMessage(() => message(error, fallbackKey: fallbackKey));
  }

  static void errorKey(String messageKey) => _showMessage(() => messageKey.tr);

  static void _showMessage(String Function() text) {
    void show() {
      final context = Get.context;
      if (context == null || !context.mounted) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger == null) return;
      messenger.showSnackBar(
        SnackBar(
          content: Text(text(), style: TextStyle(color: Colors.red.shade900)),
          backgroundColor: Colors.red.shade100,
        ),
      );
    }

    if (Get.context == null ||
        WidgetsBinding.instance.schedulerPhase ==
            SchedulerPhase.persistentCallbacks) {
      WidgetsBinding.instance.addPostFrameCallback((_) => show());
    } else {
      show();
    }
  }
}
