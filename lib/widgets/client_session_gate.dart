import 'package:flutter/material.dart';
import 'package:get/get.dart';

import '../../presentation/controllers/session_controller.dart';
import '../../domain/entities/customer.dart';
import '../../core/theme/app_colors.dart';

/// Waits for a restored client session before building pages that need [Customer].
class ClientSessionGate extends StatelessWidget {
  const ClientSessionGate({super.key, required this.builder});

  final Widget Function(Customer customer) builder;

  @override
  Widget build(BuildContext context) {
    final session = Get.find<SessionController>();
    return Obx(() {
      final customer = session.customer.value;
      if (session.isRestoring.value) {
        return const Scaffold(
          backgroundColor: AppColors.scaffold,
          body: Center(child: CircularProgressIndicator()),
        );
      }
      if (customer == null) {
        return Scaffold(
          backgroundColor: AppColors.scaffold,
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.cloud_off_outlined,
                    size: 40,
                    color: AppColors.muted,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    session.restoreError.value.isNotEmpty
                        ? session.restoreError.value
                        : 'error_occurred'.tr,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: session.restoreSession,
                    icon: const Icon(Icons.refresh),
                    label: Text('erp_task_retry'.tr),
                  ),
                ],
              ),
            ),
          ),
        );
      }
      return builder(customer);
    });
  }
}
