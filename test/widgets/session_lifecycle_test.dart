import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:optilens/app/routes/app_routes.dart';
import 'package:optilens/core/auth/auth_events.dart';
import 'package:optilens/core/network/api_client.dart';
import 'package:optilens/core/services/session_service.dart';
import 'package:optilens/core/services/token_vault.dart';
import 'package:optilens/data/repositories/announcement_repository.dart';
import 'package:optilens/data/repositories/customer_repository.dart';
import 'package:optilens/data/repositories/invoice_detail_repository.dart';
import 'package:optilens/data/repositories/invoice_repository.dart';
import 'package:optilens/data/repositories/login_repository.dart';
import 'package:optilens/domain/usecases/usecases.dart';
import 'package:optilens/presentation/controllers/dashboard_controller.dart';
import 'package:optilens/presentation/controllers/login_controller.dart';
import 'package:optilens/presentation/controllers/session_controller.dart';
import 'package:optilens/utils/translations/app_translations.dart';
import 'package:optilens/views/client/login_view.dart';
import 'package:optilens/widgets/client_session_gate.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late SessionService service;
  late ApiClient api;
  late SessionController session;
  late AuthUseCases auth;
  late Future<http.Response> Function(http.Request) respond;
  late int expirationEvents;
  late int loginVisits;

  http.Response profile() => http.Response(
    jsonEncode({
      'message': {
        'customer': {'name': 'Customer A', 'custom_debt': 0.0},
      },
    }),
    200,
  );

  setUp(() async {
    Get.testMode = true;
    Get.addTranslations(AppTranslations().keys);
    Get.locale = const Locale('fr', 'FR');
    AuthEvents.resetGuards();
    SharedPreferences.setMockInitialValues({});
    service = await SessionService(
      tokenVault: MemoryTokenVault(),
      customerCodeVault: MemoryTokenVault(),
    ).init();
    await service.saveSession(
      code: 'local-customer-code',
      role: 'client',
      token: 'customer-session',
    );
    Get.put(service);
    respond = (_) async => profile();
    api = ApiClient(
      customerSessionProvider: () => service.customerSession,
      tokenProvider: () => service.authToken,
      httpClient: MockClient((request) => respond(request)),
    );
    auth = AuthUseCases(LoginRepositoryImpl(api), CustomerRepositoryImpl(api));
    Get.put(auth);
    expirationEvents = 0;
    loginVisits = 0;
    AuthEvents.onInvalidSession = () {
      expirationEvents++;
      session.logout(sessionExpired: true);
    };
  });

  tearDown(() {
    AuthEvents.onInvalidSession = null;
    AuthEvents.onAccessDenied = null;
    AuthEvents.resetGuards();
    Get.reset();
  });

  Future<void> mount(WidgetTester tester) async {
    session = Get.put(SessionController(), permanent: true);
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('fr', 'FR'),
        translations: AppTranslations(),
        initialRoute: AppRoutes.main,
        getPages: [
          GetPage(
            name: AppRoutes.main,
            page: () => ClientSessionGate(
              builder: (customer) => Scaffold(body: Text(customer.name)),
            ),
          ),
          GetPage(
            name: AppRoutes.login,
            binding: BindingsBuilder(() {
              loginVisits++;
              Get.put(LoginController(auth: auth));
            }),
            page: () => const LoginPage(),
          ),
        ],
      ),
    );
    await tester.pumpAndSettle();
  }

  for (final serverError in [false, true]) {
    testWidgets(
      '${serverError ? "server failure" : "offline startup"} preserves the session and allows retry',
      (tester) async {
        respond = (_) async {
          if (serverError) return http.Response('Unavailable', 503);
          throw http.ClientException('Connection refused');
        };
        await mount(tester);
        expect(service.customerSession, 'customer-session');
        expect(service.isSessionValid(), isTrue);
        expect(expirationEvents, 0);
        expect(loginVisits, 0);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.text('Réessayer'), findsOneWidget);

        var profileReads = 0;
        respond = (request) async {
          profileReads++;
          expectSync(
            request.headers['X-Mobile-Customer-Session'],
            'customer-session',
          );
          expectSync(request.url.path, endsWith('.get_customer_profile'));
          return profile();
        };
        await tester.tap(find.text('Réessayer'));
        await tester.pumpAndSettle();
        expect(profileReads, 1);
        expect(find.text('Customer A'), findsOneWidget);
        expect(service.customerSession, 'customer-session');
        expect(expirationEvents, 0);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'parallel dashboard failures redirect once without queued snackbars',
    (tester) async {
      await mount(tester);
      expect(find.text('Customer A'), findsOneWidget);
      var dashboardRequests = 0;
      respond = (_) async {
        dashboardRequests++;
        return http.Response('{"message":{"error":"Invalid session"}}', 200);
      };
      Get.put(
        DashboardController(
          invoices: InvoiceUseCases(
            InvoiceRepositoryImpl(api),
            InvoiceDetailRepositoryImpl(api),
          ),
          announcementUseCases: AnnouncementUseCases(
            AnnouncementRepositoryImpl(api),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(dashboardRequests, 2);
      expect(expirationEvents, 1);
      expect(loginVisits, 1);
      expect(service.customerSession, isEmpty);
      expect(session.customer.value, isNull);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(
        find.text('Votre session a expiré. Veuillez vous reconnecter.'),
        findsOneWidget,
      );
      expect(find.byType(SnackBar), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.pump(const Duration(seconds: 10));
      expect(find.byType(SnackBar), findsNothing);
      expect(expirationEvents, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'invalid restored profile redirects to login without retrying the code',
    (tester) async {
      var requests = 0;
      respond = (request) async {
        requests++;
        expectSync(request.url.path, endsWith('.get_customer_profile'));
        return http.Response('{"message":{"error":"Invalid session"}}', 200);
      };
      await mount(tester);
      expect(requests, 1);
      expect(expirationEvents, 1);
      expect(loginVisits, 1);
      expect(find.byType(LoginPage), findsOneWidget);
      expect(
        find.text('Votre session a expiré. Veuillez vous reconnecter.'),
        findsOneWidget,
      );
      expect(service.isSessionValid(), isFalse);
      expect(tester.takeException(), isNull);
    },
  );
}
