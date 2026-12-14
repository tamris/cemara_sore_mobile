import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../data/providers/api_provider.dart';
import '../../../../data/models/printer_profile_model.dart';
import '../../../../data/services/esc_pos_printer_service.dart';
import '../../../transactions/views/widgets/receipt_view_dialog.dart';
import '../../controllers/cart_controller.dart';

class PaymentSuccessDialog {
  static void show({
    required String invoiceNumber,
    required double total,
    required double paid,
    required double change,
    required String paymentMethod,
    bool isOffline = false,
    Map<String, dynamic>? receiptPayload,
    Map<String, dynamic>? kitchenPayload,
    Map<String, dynamic>? customerData,
    Map<String, dynamic>? loyaltyData,
    int? transactionId,
  }) {
    final printerService = Get.find<EscPosPrinterService>();

    // Tactile confirmation upon successful transaction
    HapticFeedback.mediumImpact();

    Get.dialog(
      Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
            decoration: BoxDecoration(
              color: AppColors.card(Get.context!),
              borderRadius: BorderRadius.circular(24),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(20),
                  blurRadius: 30,
                  offset: const Offset(0, 10),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // 1. Success Animated Circle Icon
                Container(
                  width: 70,
                  height: 70,
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft(Get.context!),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppColors.primaryLight, width: 2.5),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.accent(Get.context!).withAlpha(25),
                        blurRadius: 18,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Icon(
                    Icons.check_rounded,
                    color: AppColors.accent(Get.context!),
                    size: 42,
                  ),
                ),
                const SizedBox(height: 14),

                // 2. Title
                Text(
                  'Pembayaran Berhasil',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textMain(Get.context!),
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 6),

                // 3. Invoice & Status Pill
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  decoration: BoxDecoration(
                    color: isOffline ? AppColors.warningBg(Get.context!) : AppColors.surface(Get.context!),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isOffline
                          ? (AppColors.isDark(Get.context!)
                              ? AppColors.warning.withAlpha(110)
                              : Colors.amber.shade300)
                          : AppColors.border(Get.context!),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isOffline ? Icons.cloud_off_rounded : Icons.receipt_long_rounded,
                        size: 13,
                        color: isOffline
                            ? (AppColors.isDark(Get.context!)
                                ? Colors.amber.shade300
                                : Colors.amber.shade800)
                            : AppColors.textSub(Get.context!),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        invoiceNumber,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: isOffline
                              ? (AppColors.isDark(Get.context!)
                                  ? Colors.amber.shade200
                                  : Colors.amber.shade900)
                              : AppColors.textSub(Get.context!),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // 4. Hero Kembalian Banner (Jika Tunai)
                if (paymentMethod.toUpperCase().contains('CASH') || paymentMethod.toUpperCase().contains('TUNAI')) ...[
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft(Get.context!),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: change > 0 ? AppColors.accent(Get.context!) : AppColors.primaryLight,
                        width: change > 0 ? 1.5 : 1.0,
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              change > 0 ? Icons.payments_rounded : Icons.check_circle_rounded,
                              size: 15,
                              color: AppColors.accentDark(Get.context!),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              change > 0 ? 'KEMBALIAN KASIR' : 'STATUS PEMBAYARAN',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppColors.accentDark(Get.context!),
                                letterSpacing: 1.2,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          change > 0 ? CurrencyFormatter.format(change) : 'UANG PAS (LUNAS)',
                          style: TextStyle(
                            fontSize: change > 0 ? 26 : 16,
                            fontWeight: FontWeight.w900,
                            color: AppColors.accentDark(Get.context!),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // 5. Transaction Details Summary
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.surface(Get.context!),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border(Get.context!)),
                  ),
                  child: Column(
                    children: [
                      _buildRow('Total Tagihan', CurrencyFormatter.format(total)),
                      _buildRow('Metode Bayar', paymentMethod),
                      _buildRow('Uang Diterima', CurrencyFormatter.format(paid)),
                      if (!paymentMethod.toUpperCase().contains('CASH') && !paymentMethod.toUpperCase().contains('TUNAI')) ...[
                        const Divider(height: 14),
                        _buildRow('Status', 'LUNAS', isBold: true, valueColor: AppColors.accentDark(Get.context!)),
                      ],
                    ],
                  ),
                ),

                // 5b. Loyalty & Membership Points Outcome Banner
                if (customerData != null || (loyaltyData != null && ((loyaltyData['points_earned'] ?? 0) > 0 || (loyaltyData['points_redeemed'] ?? 0) > 0))) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft(Get.context!),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.primaryLight.withAlpha(120)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: AppColors.warningBg(Get.context!),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.stars_rounded,
                            color: Colors.amber,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                customerData != null
                                    ? ((customerData['name'] != null && customerData['name'].toString().isNotEmpty)
                                        ? customerData['name'].toString()
                                        : 'Member (${customerData['phone'] ?? ''})')
                                    : 'Loyalitas Member',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textMain(Get.context!),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                () {
                                  final earned = loyaltyData?['points_earned'] ?? 0;
                                  final redeemed = loyaltyData?['points_redeemed'] ?? 0;
                                  final balance = customerData?['points_balance'] ?? 0;

                                  List<String> parts = [];
                                  if (redeemed > 0) parts.add('-$redeemed Poin ditukar');
                                  if (earned > 0) parts.add('+$earned Poin didapat');
                                  if (customerData != null) parts.add('Saldo: $balance Poin');
                                  return parts.isNotEmpty ? parts.join(' • ') : 'Poin berhasil dicatat';
                                }(),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.accentDark(Get.context!),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (loyaltyData != null && loyaltyData['claim_token'] != null) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.infoBg(Get.context!),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.info.withAlpha(80)),
                    ),
                    child: const Row(
                      children: [
                        Icon(Icons.qr_code_2_rounded, size: 18, color: AppColors.info),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Pelanggan dapat scan QR / klaim poin di struk kasir.',
                            style: TextStyle(fontSize: 11, color: AppColors.info, fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 20),

                // 6. Print Actions (Struk Kasir & Struk Dapur)
                Row(
                  children: [
                    // Tombol Struk Kasir
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () async {
                          HapticFeedback.lightImpact();
                          if (receiptPayload != null) {
                            if (printerService.isConnected.value) {
                              await printerService.printReceipt(receiptPayload);
                            } else {
                              ReceiptViewDialog.show(receiptPayload);
                            }
                          } else {
                            final fallbackReceipt = {
                              'header': {'shop_name': 'CEMARA SORE', 'address': 'POS Kasir'},
                              'invoice_number': invoiceNumber,
                              'date': DateTime.now().toString().substring(0, 16),
                              'cashier_name': 'Kasir',
                              'order_type': 'TRANSAKSI',
                              'items': [],
                              'summary': {
                                'total': total,
                                'paid': paid,
                                'change': change,
                                'payment_method': paymentMethod,
                              },
                            };
                            ReceiptViewDialog.show(fallbackReceipt);
                          }
                        },
                        icon: Icon(Icons.print_rounded, size: 16, color: AppColors.accentDark(Get.context!)),
                        label: Text(
                          'Struk Kasir',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.accentDark(Get.context!)),
                        ),
                        style: OutlinedButton.styleFrom(
                          backgroundColor: AppColors.accentSoft(Get.context!),
                          side: const BorderSide(color: AppColors.primaryLight),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Tombol Struk Dapur / Tiket Barista
                    Expanded(
                      child: Builder(
                        builder: (ctx) {
                          final isBaristaManualOnly =
                              !printerService.hasPrinterForRole(PrinterRole.barista) &&
                              printerService.hasPrinterForRole(PrinterRole.kitchen);
                          return OutlinedButton.icon(
                            onPressed: () async {
                              HapticFeedback.lightImpact();
                              if (kitchenPayload != null) {
                                final hasAnyPrinter = printerService.isConnected.value ||
                                    printerService.hasPrinterForRole(PrinterRole.customer) ||
                                    printerService.hasPrinterForRole(PrinterRole.barista) ||
                                    printerService.hasPrinterForRole(PrinterRole.kitchen);
                                if (hasAnyPrinter) {
                                  final txId = transactionId ??
                                      int.tryParse((receiptPayload?['transaction_id'] ?? receiptPayload?['id'])?.toString() ?? '');
                                  bool printedSplit = false;
                                  if (txId != null && txId > 0 && Get.isRegistered<ApiProvider>()) {
                                    try {
                                      final kRes = await Get.find<ApiProvider>().get(ApiConstants.kitchenTickets(txId));
                                      if (kRes.statusCode == 200 && kRes.data['success'] == true) {
                                        final kData = kRes.data['data'] as Map<String, dynamic>;
                                        final barista = kData['barista'] as Map<String, dynamic>?;
                                        final kitchen = kData['kitchen'] as Map<String, dynamic>?;
                                        int printed = 0;
                                        if (barista != null && barista['has_items'] == true && barista['escpos_base64'] != null) {
                                          final baristaRole = printerService.hasPrinterForRole(PrinterRole.barista)
                                              ? PrinterRole.barista
                                              : PrinterRole.customer;
                                          await printerService.printRawBase64(
                                            barista['escpos_base64'].toString(),
                                            label: 'Tiket Barista',
                                            role: baristaRole,
                                          );
                                          printed++;
                                        }
                                        // Jika mode manual khusus Barista (Dapur sudah auto-print ke printer sendiri), jangan dobel cetak Dapur
                                        if (!isBaristaManualOnly &&
                                            kitchen != null &&
                                            kitchen['has_items'] == true &&
                                            kitchen['escpos_base64'] != null) {
                                          if (printed > 0) await Future.delayed(const Duration(milliseconds: 500));
                                          final kitchenRole = printerService.hasPrinterForRole(PrinterRole.kitchen)
                                              ? PrinterRole.kitchen
                                              : PrinterRole.customer;
                                          await printerService.printRawBase64(
                                            kitchen['escpos_base64'].toString(),
                                            label: 'Tiket Dapur',
                                            role: kitchenRole,
                                          );
                                          printed++;
                                        }
                                        if (printed > 0) printedSplit = true;
                                      }
                                    } catch (_) {}
                                  }
                                  if (!printedSplit && !isBaristaManualOnly) {
                                    await printerService.printKitchenReceipt(kitchenPayload);
                                  }
                                } else {
                                  ReceiptViewDialog.showKitchen(kitchenPayload);
                                }
                              } else {
                                final fallbackKitchen = {
                                  'invoice_number': invoiceNumber,
                                  'date': DateTime.now().toString().substring(0, 16),
                                  'order_type': 'DINE IN / TAKE AWAY',
                                  'items': [],
                                };
                                ReceiptViewDialog.showKitchen(fallbackKitchen);
                              }
                            },
                            icon: Icon(
                              isBaristaManualOnly ? Icons.local_cafe_rounded : Icons.soup_kitchen_rounded,
                              size: 16,
                              color: AppColors.accentDark(ctx),
                            ),
                            label: Text(
                              isBaristaManualOnly ? 'Tiket Barista' : 'Struk Dapur',
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: AppColors.accentDark(ctx)),
                            ),
                            style: OutlinedButton.styleFrom(
                              backgroundColor: AppColors.accentSoft(ctx),
                              side: const BorderSide(color: AppColors.primaryLight),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // 7. Full-Width Primary Selesai / Transaksi Baru Button
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      Get.back();
                      if (Get.isBottomSheetOpen ?? false) {
                        Get.back();
                      }
                      if (Get.isRegistered<CartController>()) {
                        Get.find<CartController>().clearCart();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentFill(Get.context!),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.check_circle_outline_rounded, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Transaksi Baru',
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      barrierDismissible: false,
    );
  }

  static Widget _buildRow(String label, String value, {bool isBold = false, Color? valueColor}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3.5),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              color: isBold ? AppColors.textMain(Get.context!) : AppColors.textSub(Get.context!),
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontSize: 12.5,
              color: valueColor ?? (isBold ? AppColors.textMain(Get.context!) : AppColors.textMain(Get.context!)),
              fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
