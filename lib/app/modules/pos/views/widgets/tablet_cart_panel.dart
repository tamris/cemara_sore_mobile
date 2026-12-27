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

class TabletCartPanel extends StatelessWidget {
  const TabletCartPanel({super.key});

  @override
  Widget build(BuildContext context) {
    final cartController = Get.find<CartController>();

    return Container(
      width: 410,
      decoration: BoxDecoration(
        color: AppColors.card(context),
        border: Border(
          left: BorderSide(color: AppColors.border(context), width: 1.5),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(6),
            blurRadius: 16,
            offset: const Offset(-4, 0),
          ),
        ],
      ),
      child: Column(
        children: [
          // 1. Header Bar (Pesanan Aktif & Clear Button)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.card(context),
              border: Border(
                bottom: BorderSide(color: AppColors.border(context), width: 1),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft(context),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Icon(
                          Icons.shopping_bag_outlined,
                          size: 20,
                          color: AppColors.accent(context),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Pesanan Aktif',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textMain(context),
                              ),
                            ),
                            Obx(
                              () => Text(
                                '${cartController.totalItemsCount} item dalam keranjang',
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: AppColors.textSub(context),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Obx(() {
                  if (cartController.isCartEmpty) {
                    return const SizedBox.shrink();
                  }
                  return InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () {
                      HapticFeedback.mediumImpact();
                      _confirmClearCart(context);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.danger.withAlpha(20),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        children: [
                          Icon(
                            Icons.delete_outline_rounded,
                            size: 16,
                            color: AppColors.danger,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'Reset',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.danger,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ],
            ),
          ),

          // Active Open Bill Alert Banner (jika sedang mengedit bill terbuka)
          Obx(() {
            if (cartController.activeOpenBillId.value == null) {
              return const SizedBox.shrink();
            }
            return Container(
              margin: const EdgeInsets.fromLTRB(16, 10, 16, 0),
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

          // 2. Info Pesanan & Member (Unified Single Card)
          const OrderHeaderCard(),

          // 3. List Item Pesanan
          Expanded(
            child: Obx(() {
              if (cartController.items.isEmpty) {
                return Center(
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.surface(context),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(
                            Icons.remove_shopping_cart_outlined,
                            size: 34,
                            color: AppColors.textMuted,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Keranjang Masih Kosong',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textMain(context),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Ketuk menu di sebelah kiri untuk memesan',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSub(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return ListView.separated(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 6,
                ),
                itemCount: cartController.items.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  final item = cartController.items[index];
                  final hasCustom = item.customizationSummary.isNotEmpty;

                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.card(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: AppColors.border(context),
                        width: 1.2,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withAlpha(4),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Baris Atas: Nama Produk & Subtotal
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Text(
                                item.product.name,
                                style: TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textMain(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              CurrencyFormatter.format(item.subtotal),
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.accentDark(context),
                              ),
                            ),
                          ],
                        ),

                        // Baris Kustomisasi (Varian & Catatan) jika ada
                        if (hasCustom) ...[
                          const SizedBox(height: 6),
                          InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => ProductCustomizationSheet.show(
                              context,
                              item.product,
                              existingItem: item,
                              itemIndex: index,
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: AppColors.accentSoft(context),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.tune_rounded,
                                    size: 12,
                                    color: AppColors.accent(context),
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      item.customizationSummary,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.accentDark(context),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.edit_outlined,
                                    size: 12,
                                    color: AppColors.accent(context),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 10),

                        // Baris Bawah: Harga Satuan & Quantity Stepper Control
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Harga Satuan + Tombol Tambah Catatan jika belum ada kustomisasi
                            Row(
                              children: [
                                Text(
                                  CurrencyFormatter.format(item.price),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSub(context),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                if (!hasCustom) ...[
                                  const SizedBox(width: 8),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(4),
                                    onTap: () => ProductCustomizationSheet.show(
                                      context,
                                      item.product,
                                      existingItem: item,
                                      itemIndex: index,
                                    ),
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: 4,
                                        vertical: 2,
                                      ),
                                      child: Row(
                                        children: [
                                          Icon(
                                            Icons.edit_note_rounded,
                                            size: 15,
                                            color: AppColors.accent(context),
                                          ),
                                          SizedBox(width: 2),
                                          Text(
                                            'Catatan',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: AppColors.accent(context),
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),

                            // Quantity Stepper (Pill Container)
                            Container(
                              decoration: BoxDecoration(
                                color: AppColors.surface(context),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: AppColors.border(context),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  // Minus / Delete button
                                  InkWell(
                                    borderRadius: const BorderRadius.horizontal(
                                      left: Radius.circular(8),
                                    ),
                                    onTap: () {
                                      if (item.quantity == 1) {
                                        HapticFeedback.mediumImpact();
                                      } else {
                                        HapticFeedback.lightImpact();
                                      }
                                      cartController.decreaseQuantity(index);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      child: Icon(
                                        item.quantity == 1
                                            ? Icons.delete_outline_rounded
                                            : Icons.remove_rounded,
                                        size: 16,
                                        color: item.quantity == 1
                                            ? AppColors.danger
                                            : AppColors.textMain(context),
                                      ),
                                    ),
                                  ),
                                  // Quantity display
                                  Container(
                                    constraints: const BoxConstraints(
                                      minWidth: 26,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '${item.quantity}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.textMain(context),
                                      ),
                                    ),
                                  ),
                                  // Plus button
                                  InkWell(
                                    borderRadius: const BorderRadius.horizontal(
                                      right: Radius.circular(8),
                                    ),
                                    onTap: () {
                                      HapticFeedback.lightImpact();
                                      cartController.increaseQuantity(index);
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 5,
                                      ),
                                      child: Icon(
                                        Icons.add_rounded,
                                        size: 16,
                                        color: AppColors.accent(context),
                                      ),
                                    ),
                                  ),
                                ],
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

          // 4. Pricing Summary & Action Buttons
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.card(context),
              border: Border(
                top: BorderSide(color: AppColors.border(context), width: 1.2),
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withAlpha(6),
                  blurRadius: 10,
                  offset: const Offset(0, -3),
                ),
              ],
            ),
            child: Obx(() {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Quick Action Chips: Diskon & Voucher (Pajak mengikuti pengaturan Admin Web)
                  Row(
                    children: [
                      Expanded(child: _buildDiscountButton(context)),
                      const SizedBox(width: 8),
                      Expanded(child: _buildVoucherButton(context)),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Ringkasan Subtotal, Diskon, Pajak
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

                  Padding(
                    padding: EdgeInsets.symmetric(vertical: 8.0),
                    child: Divider(height: 1, color: AppColors.border(context)),
                  ),

                  // Total Tagihan Row
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Total Tagihan',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textMain(context),
                        ),
                      ),
                      Text(
                        CurrencyFormatter.format(cartController.grandTotal),
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AppColors.accent(context),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  // Tombol Simpan Bill & Bayar
                  Row(
                    children: [
                      // Simpan Bill
                      Expanded(
                        flex: 2,
                        child: OutlinedButton.icon(
                          onPressed: cartController.isCartEmpty
                              ? null
                              : () async {
                                  HapticFeedback.lightImpact();
                                  final ok = await TableSelectorSheet.ensureTableSelected(
                                    context,
                                    actionLabel: 'Lanjut Simpan Bill',
                                  );
                                  if (!ok || !context.mounted) return;
                                  cartController.saveOpenBill(context: context);
                                },
                          icon: const Icon(
                            Icons.bookmark_border_rounded,
                            size: 16,
                          ),
                          label: const Text(
                            'Simpan Bill',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Tombol Bayar
                      Expanded(
                        flex: 3,
                        child: ElevatedButton.icon(
                          onPressed: cartController.isCartEmpty
                              ? null
                              : () async {
                                  HapticFeedback.lightImpact();
                                  final ok = await TableSelectorSheet.ensureTableSelected(
                                    context,
                                    actionLabel: 'Lanjut Bayar',
                                  );
                                  if (!ok || !context.mounted) return;
                                  PaymentModalView.show(context);
                                },
                          icon: const Icon(Icons.payments_outlined, size: 18),
                          label: Text(
                            'Bayar ${CurrencyFormatter.format(cartController.grandTotal)}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.accentFill(context),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            elevation: 0,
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

  Widget _buildSummaryRow(String label, String value, {Color? color}) {
    return Builder(
      builder: (context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2.5),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                color: AppColors.textSub(context),
              ),
            ),
            Text(
              value,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: color ?? AppColors.textMain(context),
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
        content: Text(
          'Seluruh item akan dihapus dari keranjang pesanan aktif.',
          style: TextStyle(fontSize: 13, color: AppColors.textSub(context)),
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
              Get.back();
            },
            child: const Text('Kosongkan'),
          ),
        ],
      ),
    );
  }
}
