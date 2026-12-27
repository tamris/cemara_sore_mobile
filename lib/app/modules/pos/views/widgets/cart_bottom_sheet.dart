import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../controllers/cart_controller.dart';
import 'payment_modal_view.dart';
import 'product_customization_sheet.dart';
import 'order_header_card.dart';
import 'table_selector_sheet.dart';
import 'voucher_validation_dialog.dart';

class CartBottomSheet extends StatelessWidget {
  const CartBottomSheet({super.key});

  static void show(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const CartBottomSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cartController = Get.find<CartController>();

    return Container(
      height: MediaQuery.of(context).size.height * 0.85,
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // Header Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 12, 12),
            child: Column(
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border(context),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.shopping_bag_outlined,
                          color: AppColors.accent(context),
                        ),
                        const SizedBox(width: 8),
                        Obx(
                          () => Text(
                            'Keranjang Pesanan (${cartController.totalItemsCount})',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.delete_sweep_outlined,
                        color: AppColors.danger,
                      ),
                      tooltip: 'Kosongkan Keranjang',
                      onPressed: () {
                        if (!cartController.isCartEmpty) {
                          HapticFeedback.mediumImpact();
                          _confirmClearCart(context);
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // Active Open Bill Banner (jika sedang mengedit bill terbuka)
          Obx(() {
            if (cartController.activeOpenBillId.value == null) {
              return const SizedBox.shrink();
            }
            return Container(
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.warningBg(context),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.warning.withAlpha(150)),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.edit_note_rounded,
                    color: AppColors.warning,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Bill ${cartController.activeOpenBillTitle} Aktif (Sedang Diedit)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.warning,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      cartController.activeOpenBillId.value = null;
                      cartController.clearCart();
                      if (context.mounted && Navigator.canPop(context)) {
                        Navigator.of(context).pop();
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.card(context),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: AppColors.border(context)),
                      ),
                      child: Text(
                        'Tutup',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textSub(context),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),

          // Order Info & Member Card (Unified Single Card)
          const OrderHeaderCard(isMobile: true),

          // Cart Items List
          Expanded(
            child: Obx(() {
              if (cartController.items.isEmpty) {
                return Center(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.remove_shopping_cart_outlined,
                        size: 50,
                        color: AppColors.textMuted,
                      ),
                      SizedBox(height: 8),
                      Text(
                        'Keranjang masih kosong',
                        style: TextStyle(color: AppColors.textSub(context)),
                      ),
                    ],
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                itemCount: cartController.items.length,
                separatorBuilder: (_, __) => const Divider(height: 16),
                itemBuilder: (context, index) {
                  final item = cartController.items[index];
                  return Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.surface(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Header Item: Nama Menu & Tombol Aksi
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () => ProductCustomizationSheet.show(
                                  context,
                                  item.product,
                                  existingItem: item,
                                  itemIndex: index,
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      item.product.name,
                                      style: const TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    if (item
                                        .customizationSummary
                                        .isNotEmpty) ...[
                                      const SizedBox(height: 2),
                                      Text(
                                        item.customizationSummary,
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: AppColors.accent(context),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: Icon(
                                Icons.edit_note_rounded,
                                color: AppColors.accent(context),
                                size: 22,
                              ),
                              tooltip: 'Edit Varian & Catatan',
                              onPressed: () => ProductCustomizationSheet.show(
                                context,
                                item.product,
                                existingItem: item,
                                itemIndex: index,
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              icon: const Icon(
                                Icons.delete_outline_rounded,
                                color: AppColors.danger,
                                size: 20,
                              ),
                              tooltip: 'Hapus Item',
                              onPressed: () {
                                HapticFeedback.mediumImpact();
                                cartController.removeItem(index);
                                if (cartController.isCartEmpty &&
                                    context.mounted &&
                                    Navigator.canPop(context)) {
                                  Navigator.of(context).pop();
                                }
                              },
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),

                        // Baris Bawah: Harga, Counter, Subtotal
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              CurrencyFormatter.format(item.price),
                              style: TextStyle(
                                fontSize: 13,
                                color: AppColors.textSub(context),
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Row(
                              children: [
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  icon: Icon(
                                    Icons.remove_circle_outline,
                                    color: AppColors.textSub(context),
                                    size: 22,
                                  ),
                                  onPressed: () {
                                    if (item.quantity == 1) {
                                      HapticFeedback.mediumImpact();
                                    } else {
                                      HapticFeedback.lightImpact();
                                    }
                                    cartController.decreaseQuantity(index);
                                    if (cartController.isCartEmpty &&
                                        context.mounted &&
                                        Navigator.canPop(context)) {
                                      Navigator.of(context).pop();
                                    }
                                  },
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8.0,
                                  ),
                                  child: Text(
                                    '${item.quantity}',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(),
                                  icon: Icon(
                                    Icons.add_circle,
                                    color: AppColors.accent(context),
                                    size: 22,
                                  ),
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    cartController.increaseQuantity(index);
                                  },
                                ),
                              ],
                            ),
                            Text(
                              CurrencyFormatter.format(item.subtotal),
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.accentDark(context),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  );
                },
              );
            }),
          ),

          // Bottom Pricing Summary & Buttons
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.card(context),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(13),
                  blurRadius: 10,
                  offset: const Offset(0, -3),
                ),
              ],
            ),
            child: Obx(() {
              return Column(
                children: [
                  // Diskon, Pajak & Tukar Poin controls
                  Row(
                    children: [
                      Expanded(child: _buildDiscountButton(context)),
                      const SizedBox(width: 8),
                      Expanded(child: _buildVoucherButton(context)),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Pricing rows
                  _buildSummaryRow(
                    'Subtotal',
                    CurrencyFormatter.format(cartController.subtotal),
                  ),
                  if (cartController.discountAmount > 0)
                    _buildSummaryRow(
                      'Diskon (${cartController.discountPercent.value.toInt()}%)',
                      '-${CurrencyFormatter.format(cartController.discountAmount)}',
                      color: AppColors.danger,
                    ),
                  if (cartController.voucherDiscountAmount > 0)
                    _buildSummaryRow(
                      cartController.appliedVoucherSummaryLabel,
                      '-${CurrencyFormatter.format(cartController.voucherDiscountAmount)}',
                      color: AppColors.accentDark(context),
                    ),
                  if (cartController.taxAmount > 0 && cartController.taxMode.value != 'include')
                    _buildSummaryRow(
                      '${cartController.taxName.value} (${cartController.taxPercent.value.toInt()}%)',
                      '+${CurrencyFormatter.format(cartController.taxAmount)}',
                      color: AppColors.info,
                    ),
                  if (cartController.takeawayFee > 0)
                    _buildSummaryRow(
                      'Biaya Take Away',
                      '+${CurrencyFormatter.format(cartController.takeawayFee)}',
                      color: AppColors.warning,
                    ),
                  const Divider(height: 12),
                  _buildSummaryRow(
                    'Total Tagihan',
                    CurrencyFormatter.format(cartController.grandTotal),
                    isBold: true,
                    fontSize: 17,
                    color: AppColors.accent(context),
                  ),
                  const SizedBox(height: 12),

                  // Action Buttons
                  Row(
                    children: [
                      // Simpan / Hold Order
                      Expanded(
                        flex: 1,
                        child: OutlinedButton(
                          onPressed: cartController.isCartEmpty
                              ? null
                              : () async {
                                  HapticFeedback.lightImpact();
                                  final ok = await TableSelectorSheet.ensureTableSelected(
                                    context,
                                    actionLabel: 'Lanjut Simpan Bill',
                                  );
                                  if (!ok || !context.mounted) return;
                                  Navigator.of(context).pop();
                                  await cartController.saveOpenBill(
                                    context: context,
                                  );
                                },
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: const Text(
                            'Simpan Bill',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Bayar Sekarang
                      Expanded(
                        flex: 2,
                        child: ElevatedButton(
                          onPressed: cartController.isCartEmpty
                              ? null
                              : () async {
                                  HapticFeedback.lightImpact();
                                  final ok = await TableSelectorSheet.ensureTableSelected(
                                    context,
                                    actionLabel: 'Lanjut Bayar',
                                  );
                                  if (!ok || !context.mounted) return;
                                  Navigator.of(context).pop();
                                  WidgetsBinding.instance.addPostFrameCallback((
                                    _,
                                  ) {
                                    if (Get.context != null) {
                                      PaymentModalView.show(Get.context!);
                                    }
                                  });
                                },
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.payment_rounded, size: 18),
                              const SizedBox(width: 6),
                              Text(
                                'Bayar ${CurrencyFormatter.format(cartController.grandTotal)}',
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(
    String label,
    String value, {
    bool isBold = false,
    double fontSize = 13,
    Color? color,
  }) {
    return Builder(
      builder: (context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
                color: isBold ? AppColors.textMain(context) : AppColors.textSub(context),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: fontSize,
                fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
                color:
                    color ??
                    (isBold ? AppColors.textMain(context) : AppColors.textSub(context)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDiscountButton(BuildContext context) {
    final cartController = Get.find<CartController>();
    return Obx(() {
      final currentDisc = cartController.discountPercent.value.toInt();
      final hasDisc = currentDisc > 0;

      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _showDiscountDialog(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: hasDisc ? AppColors.accentSoft(context) : AppColors.surface(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: hasDisc ? AppColors.accent(context) : AppColors.border(context),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.discount_outlined,
                size: 15,
                color: hasDisc ? AppColors.accent(context) : AppColors.textSub(context),
              ),
              const SizedBox(width: 6),
              Text(
                hasDisc ? 'Diskon $currentDisc%' : 'Diskon',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: hasDisc
                      ? AppColors.accentDark(context)
                      : AppColors.textMain(context),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  // ignore: unused_element
  Widget _buildTaxButton(BuildContext context) {
    final cartController = Get.find<CartController>();
    return Obx(() {
      final currentTax = cartController.taxPercent.value.toInt();
      final hasTax = currentTax > 0;

      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _showTaxDialog(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: hasTax ? AppColors.infoBg(context) : AppColors.surface(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: hasTax ? AppColors.info : AppColors.border(context),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.receipt_long_outlined,
                size: 15,
                color: hasTax ? AppColors.info : AppColors.textSub(context),
              ),
              const SizedBox(width: 6),
              Text(
                hasTax ? 'PB1 $currentTax%' : 'Pajak PB1',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: hasTax ? AppColors.info : AppColors.textMain(context),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  Widget _buildVoucherButton(BuildContext context) {
    final cartController = Get.find<CartController>();
    return Obx(() {
      final hasVoucher = cartController.hasVoucher;
      final code = cartController.appliedVoucherCode.value;

      return InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => VoucherValidationDialog.show(
          context,
          customer: cartController.selectedCustomer.value,
        ),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: hasVoucher ? AppColors.accentSoft(context) : AppColors.surface(context),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: hasVoucher ? AppColors.accent(context) : AppColors.border(context),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.confirmation_number_rounded,
                size: 15,
                color: hasVoucher ? AppColors.accent(context) : AppColors.textSub(context),
              ),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  hasVoucher ? code : 'Voucher',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: hasVoucher ? AppColors.accentDark(context) : AppColors.textMain(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    });
  }

  void _showDiscountDialog(BuildContext context) {
    final cartController = Get.find<CartController>();
    Get.dialog(
      SimpleDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Pilih Diskon Pesanan',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        children: [0, 5, 10, 15, 20, 25, 50, 100].map((d) {
          final isSelected = cartController.discountPercent.value.toInt() == d;
          return SimpleDialogOption(
            onPressed: () {
              cartController.discountPercent.value = d.toDouble();
              Get.back();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.accentSoft(context) : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    d == 0 ? 'Tanpa Diskon (0%)' : 'Diskon $d%',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: isSelected
                          ? AppColors.accentDark(context)
                          : AppColors.textMain(context),
                    ),
                  ),
                  if (isSelected)
                    Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.accent(context),
                      size: 18,
                    ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  void _showTaxDialog(BuildContext context) {
    final cartController = Get.find<CartController>();
    Get.dialog(
      SimpleDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Pilih Pajak Resto (PB1)',
          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
        ),
        children: [0, 10, 11, 12].map((t) {
          final isSelected = cartController.taxPercent.value.toInt() == t;
          return SimpleDialogOption(
            onPressed: () {
              cartController.taxPercent.value = t.toDouble();
              Get.back();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
              decoration: BoxDecoration(
                color: isSelected ? AppColors.infoBg(context) : Colors.transparent,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    t == 0 ? 'Tanpa Pajak (0%)' : 'Pajak Resto PB1 ($t%)',
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: isSelected
                          ? AppColors.info
                          : AppColors.textMain(context),
                    ),
                  ),
                  if (isSelected)
                    const Icon(
                      Icons.check_circle_rounded,
                      color: AppColors.info,
                      size: 18,
                    ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  void _confirmClearCart(BuildContext context) {
    final cartController = Get.find<CartController>();
    Get.dialog(
      AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Kosongkan Keranjang?',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          'Seluruh item yang telah dipilih akan dihapus dari keranjang pesanan.',
        ),
        actions: [
          TextButton(onPressed: () => Get.back(), child: const Text('Batal')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            onPressed: () {
              cartController.clearCart();
              Get.back(); // Tutup dialog konfirmasi
              if (context.mounted && Navigator.canPop(context)) {
                Navigator.of(
                  context,
                ).pop(); // Tutup bottom sheet keranjang agar meluncur turun ke bawah
              }
            },
            child: const Text('Kosongkan'),
          ),
        ],
      ),
    );
  }
}
