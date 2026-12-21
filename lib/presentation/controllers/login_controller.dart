import 'dart:async';

import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../domain/usecases/usecases.dart';
import '../../app/routes/app_routes.dart';
import '../../core/auth/auth_events.dart';
import '../../core/services/session_service.dart';
import '../../domain/results/action_result.dart';
import '../../utils/error_feedback.dart';
import 'session_controller.dart';

class LoginController extends GetxController {
  LoginController({required AuthUseCases auth}) : _auth = auth;

  final AuthUseCases _auth;

  // Form controllers — disposed in onClose
  final clientCodeController = TextEditingController();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();

  // Reactive state
  final isLoading = false.obs;
  final isUserLogin = false.obs;
  final isObscure = true.obs;
  final errorMessage = ''.obs;

  @override
  void onInit() {
    super.onInit();
    final arguments = Get.arguments;
    if (arguments is Map && arguments['sessionExpired'] == true) {
      isUserLogin.value = arguments['userLogin'] == true;
      errorMessage.value = 'error_session_expired'.tr;
    }
  }

  @override
  void onClose() {
    clientCodeController.dispose();
    emailController.dispose();
    passwordController.dispose();
    super.onClose();
  }

  void toggleLoginMode() {
    isUserLogin.value = !isUserLogin.value;
    errorMessage.value = '';
  }

  void toggleObscure() => isObscure.value = !isObscure.value;

  Future<void> loginClient() async {
    final code = clientCodeController.text.trim();
    if (code.isEmpty) {
      Get.snackbar(
        'error'.tr,
        'error_enter_client_code'.tr,
        backgroundColor: Colors.orange,
        colorText: Colors.white,
      );
      return;
    }
    errorMessage.value = '';
    isLoading.value = true;
    try {
      final response = await _auth.loginCustomer(code);

      final sessionService = Get.find<SessionService>();
      await sessionService.saveSession(
        code: code,
        role: 'client',
        token: response.sessionToken!,
      );
      AuthEvents.resetGuards();

      final session = Get.find<SessionController>();
      session.customer.value = response.customer;
      session.isUser.value = false;

      Get.offAllNamed(AppRoutes.main);
    } catch (e) {
      errorMessage.value = ErrorFeedback.isNetwork(e)
          ? 'connection_error'.tr
          : 'incorrect_code'.tr;
    } finally {
      isLoading.value = false;
    }
  }

  Future<void> loginUser() async {
    final email = emailController.text.trim();
    final password = passwordController.text.trim();
    if (email.isEmpty || password.isEmpty) {
      Get.snackbar(
        'error'.tr,
        'error_email_password_required'.tr,
        backgroundColor: Colors.orange,
        colorText: Colors.white,
      );
      return;
    }
    errorMessage.value = '';
    isLoading.value = true;
    try {
      final response = await _auth.login(email: email, password: password);
      final sid = response.user.sid;
      final code = response.user.email ?? email;
      final displayName = response.user.name?.trim() ?? '';

      final sessionService = Get.find<SessionService>();
      await sessionService.saveSession(
        code: code,
        role: 'user',
        token: sid,
        displayName: displayName,
      );
      AuthEvents.resetGuards();

      final session = Get.find<SessionController>();
      session.token.value = sid;
      session.userName.value = sessionService.userDisplayName;
      session.isUser.value = true;
      unawaited(session.loadUserNameIfMissing());

      Get.offAllNamed(AppRoutes.main);
    } on MissingTokenException {
      errorMessage.value = 'error_token_missing'.tr;
    } catch (e) {
      errorMessage.value = ErrorFeedback.isNetwork(e)
          ? 'connection_error'.tr
          : 'login_error'.tr;
    } finally {
      isLoading.value = false;
    }
  }
}
