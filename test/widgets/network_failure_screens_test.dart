import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:optilens/core/network/api_client.dart';
import 'package:optilens/core/services/session_service.dart';
import 'package:optilens/core/services/token_vault.dart';
import 'package:optilens/data/repositories/invoice_detail_repository.dart';
import 'package:optilens/data/repositories/invoice_repository.dart';
import 'package:optilens/data/repositories/job_profile_repository.dart';
import 'package:optilens/data/repositories/material_request_repository.dart';
import 'package:optilens/data/repositories/stock_entry_details_repository.dart';
import 'package:optilens/data/repositories/stock_entry_repository.dart';
import 'package:optilens/domain/failures/failures.dart';
import 'package:optilens/domain/usecases/invoice_usecases.dart';
import 'package:optilens/domain/usecases/job_profile_usecases.dart';
import 'package:optilens/domain/usecases/material_request_usecases.dart';
import 'package:optilens/domain/usecases/stock_entry_usecases.dart';
import 'package:optilens/presentation/controllers/invoice_detail_controller.dart';
import 'package:optilens/presentation/controllers/job_profile_controller.dart';
import 'package:optilens/presentation/controllers/language_controller.dart';
import 'package:optilens/presentation/controllers/material_request_detail_controller.dart';
import 'package:optilens/presentation/controllers/stock_entry_details_controller.dart';
import 'package:optilens/utils/error_feedback.dart';
import 'package:optilens/utils/translations/app_translations.dart';
import 'package:optilens/views/client/invoice_detail_page.dart';
import 'package:optilens/views/user/job_profile_page.dart';
import 'package:optilens/views/user/material_request_detail_page.dart';
import 'package:optilens/views/user/stock_entry.dart';
import 'package:optilens/widgets/material_request/pick_mr_items_sheet.dart';
import 'package:optilens/widgets/stock/add_stock_item_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() async {
    Get.testMode = true;
    Get.addTranslations(AppTranslations().keys);
    Get.locale = const Locale('fr', 'FR');
    SharedPreferences.setMockInitialValues({});
    Get.put(await SessionService(tokenVault: MemoryTokenVault()).init());
    Get.put(LanguageController());
  });
  tearDown(Get.reset);

  Future<void> mount(WidgetTester tester, Widget page) async {
    await tester.pumpWidget(
      GetMaterialApp(
        locale: const Locale('fr', 'FR'),
        translations: AppTranslations(),
        home: page,
      ),
    );
    await tester.pumpAndSettle();
  }

  final screens = <String, Widget Function(ApiClient)>{
    'invoice': (api) {
      Get.put(
        InvoiceDetailController(
          invoices: InvoiceUseCases(
            InvoiceRepositoryImpl(api),
            InvoiceDetailRepositoryImpl(api),
          ),
        ),
      );
      return const InvoiceDetailPage();
    },
    'material request': (api) {
      Get.put(
        MaterialRequestDetailController(
          'MR-1',
          materialRequests: MaterialRequestUseCases(
            MaterialRequestRepositoryImpl(api),
          ),
        ),
      );
      return const MaterialRequestDetailPage();
    },
    'stock entry': (api) {
      Get.put(
        StockEntryDetailsController(
          stock: StockEntryUseCases(
            StockEntryRepositoryImpl(api),
            StockEntryDetailsRepositoryImpl(api),
          ),
        ),
      );
      return const StockEntryPage();
    },
    'job profile': (api) {
      Get.put(
        JobProfileController(
          jobProfiles: JobProfileUseCases(JobProfileRepositoryImpl(api)),
        ),
      );
      return const JobProfilePage();
    },
  };

  for (final entry in screens.entries) {
    testWidgets(
      '${entry.key} displays denied access without a framework error',
      (tester) async {
        final api = ApiClient(
          httpClient: MockClient((_) async => http.Response('Forbidden', 403)),
        );
        await mount(tester, entry.value(api));
        expect(find.text('Accès refusé'), findsWidgets);
        expect(find.textContaining('RepositoryException'), findsNothing);
        expect(find.byType(ErrorWidget), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(tester.takeException(), isNull);
        if (entry.key != 'job profile') {
          await tester.tap(find.text('Réessayer'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        }
        expect(
          ErrorFeedback.message(
            const InvalidSessionException(),
            fallbackKey: 'error_occurred',
          ),
          'Votre session a expiré. Veuillez vous reconnecter.',
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  for (final stock in [true, false]) {
    testWidgets(
      '${stock ? "stock" : "material request"} item picker recovers after denied search',
      (tester) async {
        var denied = true;
        Future<List<Map<String, String>>> search(String _) async {
          if (denied) throw const AccessDeniedException();
          return [
            {'item_code': 'ITEM-1', 'item_name': 'Verre'},
          ];
        }

        final picker = stock
            ? AddStockItemSheet(searchItems: search)
            : PickMrItemsSheet(
                searchItems: search,
                selectedItems: const [],
                onAdd: (_, _) {},
                onQtyChanged: (_, _) {},
                onRemove: (_) {},
              );
        await mount(
          tester,
          Scaffold(
            body: Align(alignment: Alignment.bottomCenter, child: picker),
          ),
        );
        final searchField = find.byType(TextField).first;
        await tester.enterText(searchField, 'verre');
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(find.text('Accès refusé'), findsOneWidget);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(tester.takeException(), isNull);

        denied = false;
        await tester.enterText(searchField, 'verres');
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pumpAndSettle();
        expect(find.text('Accès refusé'), findsNothing);
        expect(find.textContaining('ITEM-1'), findsWidgets);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets('clearing an item query invalidates a pending response', (
    tester,
  ) async {
    final response = Completer<List<Map<String, String>>>();
    await mount(
      tester,
      Scaffold(body: AddStockItemSheet(searchItems: (_) => response.future)),
    );
    final search = find.byType(TextField).first;
    await tester.enterText(search, 'verre');
    await tester.pump(const Duration(milliseconds: 500));
    await tester.enterText(search, '');
    response.complete([
      {'item_code': 'STALE', 'item_name': 'Old result'},
    ]);
    await tester.pumpAndSettle();
    expect(find.textContaining('STALE'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
