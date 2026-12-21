import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../presentation/controllers/invoice_detail_controller.dart';
import '../../../presentation/controllers/language_controller.dart';
import '../../core/theme/app_colors.dart';

class InvoiceDetailPage extends StatelessWidget {
  const InvoiceDetailPage({super.key});

  @override
  Widget build(BuildContext context) {
    final c = Get.find<InvoiceDetailController>();

    return GetBuilder<LanguageController>(
      builder: (_) => Scaffold(
        backgroundColor: AppColors.scaffold,
        appBar: AppBar(
          title: const Text('',
              style: TextStyle(
                  color: AppColors.primary, fontWeight: FontWeight.bold)),
          backgroundColor: AppColors.scaffold,
          elevation: 0,
          centerTitle: true,
          iconTheme: const IconThemeData(color: Colors.black),
        ),

        body: Obx(() {
          if (c.isLoading.value) {
            return const Center(
                child: CircularProgressIndicator(
                    color: AppColors.primary));
          }
          if (c.error.value != null) {
            return Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(c.error.value!, textAlign: TextAlign.center),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: c.loadInvoiceDetails,
                      icon: const Icon(Icons.refresh),
                      label: Text('erp_task_retry'.tr),
                    ),
                  ],
                ),
              ),
            );
          }
          final inv = c.invoiceData.value!;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Padding(
              padding: const EdgeInsets.only(bottom: 80),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Invoice #${inv.invoice.name}',
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 4),
                  Text('${'issue_date_label'.tr}${inv.invoice.postingDate}',
                      style: TextStyle(
                          color: Colors.grey.shade600, fontSize: 15)),

                  const SizedBox(height: 30),
                  Text('items_title'.tr,
                      style: const TextStyle(
                          fontSize: 19, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 10),

                  ListView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    itemCount: inv.items.length,
                    itemBuilder: (context, index) {
                      final item = inv.items[index];
                      return Container(
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        decoration: BoxDecoration(
                            border: Border(
                                bottom: BorderSide(
                                    color: Colors.grey.shade200))),
                        child: Row(
                          mainAxisAlignment:
                              MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(item.itemName,
                                      style: const TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w600)),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${'qty_label'.tr}${item.qty.toInt()}   ${'unit_price_label'.tr}${item.rate.toStringAsFixed(2)} DA',
                                    style: TextStyle(
                                        color: Colors.grey.shade600,
                                        fontSize: 13),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                                '${item.amount.toStringAsFixed(2)} DA',
                                style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold)),
                          ],
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 35),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text('total_colon'.tr,
                          style: const TextStyle(
                              fontSize: 18, fontWeight: FontWeight.bold)),
                      const SizedBox(width: 10),
                      Text(
                          '${inv.invoice.grandTotal.toStringAsFixed(2)} DA',
                          style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w900)),
                    ],
                  ),

                  const SizedBox(height: 40),

                  Center(
                    child: Text(
                      '${'status_colon'.tr}${inv.invoice.status}',
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                          color: c.getStatusColor(inv.invoice.status)),
                    ),
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          );
        }),
      ),
    );
  }

}
