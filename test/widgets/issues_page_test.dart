import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:optilens/core/network/api_client.dart';
import 'package:optilens/core/services/session_service.dart';
import 'package:optilens/core/services/token_vault.dart';
import 'package:optilens/presentation/controllers/session_controller.dart';
import 'package:optilens/utils/translations/app_translations.dart';
import 'package:optilens/views/user/issues_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

http.Response jsonResponse(Map<String, dynamic> body, {int status = 200}) =>
    http.Response(
      jsonEncode(body),
      status,
      headers: {'content-type': 'application/json'},
    );

const ticket = {
  'name': 'ISSUE-1',
  'subject': 'Imprimante en panne',
  'status': 'Open',
  'opening_date': '2026-11-17',
};

const deniedMessage =
    'Vos droits ERPNext ne permettent pas cet accès aux tickets.';

void main() {
  setUp(() async {
    Get.testMode = true;
    SharedPreferences.setMockInitialValues({});
    Get.put(await SessionService(tokenVault: MemoryTokenVault()).init());
    Get.put(SessionController()).token.value = 'test-sid';
  });
  tearDown(Get.reset);

  Future<void> mount(WidgetTester tester, MockClient client) async {
    Get.put(ApiClient(httpClient: client));
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('fr', 'FR'),
        translations: AppTranslations(),
        home: const IssuesPage(),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('a denied JSON response shows a message and recovers on retry', (
    tester,
  ) async {
    var attempts = 0;
    await mount(
      tester,
      MockClient((request) async {
        expect(request.url.path, endsWith('mobile_app.api.get_issues'));
        expect(request.url.queryParameters['token'], 'test-sid');
        attempts++;
        return attempts == 1
            ? jsonResponse({
                'message': {'error': 'Access denied'},
              })
            : jsonResponse({
                'message': {
                  'issues': [ticket],
                  'can_create': true,
                },
              });
      }),
    );

    expect(find.text(deniedMessage), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(tester.takeException(), isNull);

    await tester.tap(find.text('Réessayer'));
    await tester.pumpAndSettle();
    expect(attempts, 2);
    expect(find.text('Imprimante en panne'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.text(deniedMessage), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('an HTTP 403 response stays inside the list error state', (
    tester,
  ) async {
    await mount(
      tester,
      MockClient(
        (_) async => jsonResponse({
          'exc_type': 'PermissionError',
          'exception': 'frappe.exceptions.PermissionError: Access denied',
        }, status: 403),
      ),
    );

    expect(find.text(deniedMessage), findsOneWidget);
    expect(find.text('Réessayer'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsNothing);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty accessible tickets show an empty state', (tester) async {
    await mount(
      tester,
      MockClient(
        (_) async => jsonResponse({
          'message': {'issues': [], 'can_create': false},
        }),
      ),
    );

    expect(find.text('Aucun ticket à afficher'), findsOneWidget);
    expect(find.text(deniedMessage), findsNothing);
    expect(find.text('Réessayer'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('revoked detail access displays feedback and keeps the list', (
    tester,
  ) async {
    await mount(
      tester,
      MockClient((request) async {
        if (request.url.path.endsWith('get_issue')) {
          return jsonResponse({
            'message': {'error': 'Access denied'},
          });
        }
        return jsonResponse({
          'message': {
            'issues': [ticket],
            'can_create': false,
          },
        });
      }),
    );

    await tester.tap(find.text('Imprimante en panne'));
    await tester.pumpAndSettle();

    expect(find.text(deniedMessage), findsOneWidget);
    expect(find.text('Imprimante en panne'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    expect(find.byType(ErrorWidget), findsNothing);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
