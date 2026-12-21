import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_zoom_drawer/flutter_zoom_drawer.dart';
import 'package:get/get.dart';
import '../../domain/entities/customer.dart';
import '../../app/routes/app_routes.dart';
import '../../core/services/session_service.dart';
import '../../domain/failures/failures.dart';
import '../../domain/usecases/usecases.dart';
import '../../utils/error_feedback.dart';

/// Global singleton that holds the current user/client session.
/// Registered with Get.put() in main.dart so it is always available.
class SessionController extends GetxController {
  final customer = Rxn<Customer>();
  final token = ''.obs;
  final userName = ''.obs;
  final isUser = false.obs;
  final isRestoring = false.obs;
  final restoreError = ''.obs;
  Future<void>? _logoutFuture;

  /// Shared ZoomDrawer controller so ZoomDrawerPage can be a StatelessWidget.
  final zoomDrawerCtrl = ZoomDrawerController();

  /// Opens the side drawer from any screen (including pushed routes).
  void openDrawer() {
    void open() => zoomDrawerCtrl.open?.call();

    if (Get.currentRoute == AppRoutes.main) {
      open();
      return;
    }

    Get.until(
      (route) => route.settings.name == AppRoutes.main || route.isFirst,
    );

    Future.delayed(const Duration(milliseconds: 80), () {
      if (Get.currentRoute == AppRoutes.main) {
        open();
      }
    });
  }

  @override
  void onInit() {
    super.onInit();
    restoreSession();
  }

  Future<void> restoreSession() async {
    if (isRestoring.value) return;
    final service = Get.find<SessionService>();
    if (service.isSessionValid()) {
      isUser.value = service.userRole == 'user';
      token.value = service.authToken;
      if (isUser.value) {
        userName.value = service.userDisplayName;
        await loadUserNameIfMissing();
      } else {
        isRestoring.value = true;
        restoreError.value = '';
        final restoringSession = service.customerSession;
        try {
          final response = await Get.find<AuthUseCases>().fetchCustomer(
            service.userCode,
          );
          if (service.customerSession == restoringSession) {
            customer.value = response.customer;
          }
        } on InvalidSessionException {
          if (service.customerSession == restoringSession) {
            await logout(sessionExpired: true);
          }
        } catch (error) {
          if (service.customerSession == restoringSession) {
            restoreError.value = ErrorFeedback.message(
              error,
              fallbackKey: 'error_occurred',
            );
          }
        } finally {
          isRestoring.value = false;
        }
      }
    }
  }

  Future<void> loadUserNameIfMissing() async {
    final service = Get.find<SessionService>();
    final sid = service.authToken;
    if (!isUser.value || sid.isEmpty || userName.value.isNotEmpty) return;

    try {
      final name = await Get.find<AuthUseCases>().fetchUserDisplayName(sid);
      if (name.isEmpty || service.authToken != sid || !isUser.value) return;
      await service.saveUserDisplayName(name);
      if (service.authToken == sid && isUser.value) {
        userName.value = service.userDisplayName;
      }
    } catch (_) {
      // The welcome screen can show a greeting while ERPNext is unreachable.
    }
  }

  Future<void> logout({bool sessionExpired = false}) {
    return _logoutFuture ??= _performLogout(
      sessionExpired: sessionExpired,
    ).whenComplete(() => _logoutFuture = null);
  }

  Future<void> _performLogout({required bool sessionExpired}) async {
    final sessionService = Get.find<SessionService>();
    final wasUser = isUser.value;
    if (!sessionExpired && sessionService.customerSession.isNotEmpty) {
      // Clear the local credentials even when the server is unreachable.
      unawaited(
        Get.find<AuthUseCases>().logoutCustomer().catchError((Object _) {}),
      );
    }
    await sessionService.clearSession();
    customer.value = null;
    token.value = '';
    userName.value = '';
    isUser.value = false;
    restoreError.value = '';
    // Restoration can fail before the first frame has installed the navigator.
    await WidgetsBinding.instance.endOfFrame;
    Get.offAllNamed(
      AppRoutes.login,
      arguments: {'sessionExpired': sessionExpired, 'userLogin': wasUser},
    );
  }
}
