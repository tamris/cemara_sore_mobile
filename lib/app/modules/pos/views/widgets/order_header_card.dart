import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../controllers/cart_controller.dart';
import 'member_selector_modal.dart';
import 'spin_session_dialog.dart';
import 'table_selector_sheet.dart';

class OrderHeaderCard extends StatelessWidget {
  final bool isMobile;

  const OrderHeaderCard({
    super.key,
    this.isMobile = false,
  });

  @override
  Widget build(BuildContext context) {
    final cartController = Get.find<CartController>();

    return Obx(() {
      final customer = cartController.selectedCustomer.value;
      final hasMember = customer != null;
      final guestName = cartController.customerName.value;
      final hasRedeemed = cartController.redeemPoints.value > 0;
      final table = cartController.tableNumber.value;

      final orderTypeFull = cartController.orderType.value == 'dine_in'
          ? (isMobile ? 'Dine In' : 'Dine In (Makan di Tempat)')
          : cartController.orderType.value == 'take_away'
              ? (isMobile ? 'Take Away' : 'Take Away (Bungkus)')
              : 'Delivery';

      final tableLabel = table.isNotEmpty ? 'Meja $table • $orderTypeFull' : orderTypeFull;

      final isDineInMissingTable =
          cartController.orderType.value == 'dine_in' && table.trim().isEmpty;
      final isTakeAwayMissingName =
          (cartController.orderType.value == 'take_away' ||
              cartController.orderType.value == 'delivery') &&
          guestName.trim().isEmpty &&
          !hasMember;
      final isMissingOrderInfo = isDineInMissingTable || isTakeAwayMissingName;

      final typeIcon = cartController.orderType.value == 'dine_in'
          ? Icons.table_restaurant_rounded
          : cartController.orderType.value == 'take_away'
              ? Icons.takeout_dining_rounded
              : Icons.delivery_dining_rounded;

      return Padding(
        padding: EdgeInsets.fromLTRB(16, isMobile ? 8 : 10, 16, 6),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.card(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasMember
                  ? AppColors.primaryLight.withAlpha(160)
                  : AppColors.border(context),
              width: hasMember ? 1.2 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: hasMember
                    ? AppColors.accent(context).withAlpha(10)
                    : Colors.black.withAlpha(4),
                blurRadius: 6,
                offset: const Offset(0, 1.5),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Row 1: Tipe Pesanan & Meja + Tombol Ubah
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () {
                  HapticFeedback.selectionClick();
                  TableSelectorSheet.show(context);
                },
                child: Row(
                  children: [
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: isMissingOrderInfo
                            ? AppColors.warningBg(context)
                            : AppColors.accentSoft(context),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Icon(
                        typeIcon,
                        size: 15,
                        color: isMissingOrderInfo
                            ? AppColors.warning
                            : AppColors.accent(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            tableLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textMain(context),
                            ),
                          ),
                          if (isMissingOrderInfo)
                            Text(
                              isDineInMissingTable
                                  ? 'Belum pilih meja'
                                  : 'Belum isi nama pelanggan',
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.warning,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                      decoration: BoxDecoration(
                        color: isMissingOrderInfo
                            ? AppColors.warningBg(context)
                            : AppColors.surface(context),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: isMissingOrderInfo
                              ? AppColors.warning.withAlpha(120)
                              : AppColors.border(context),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            isMissingOrderInfo
                                ? (isDineInMissingTable ? 'Pilih Meja' : 'Isi Nama')
                                : 'Ubah',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: isMissingOrderInfo
                                  ? AppColors.warning
                                  : AppColors.accent(context),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 9,
                            color: isMissingOrderInfo
                                ? AppColors.warning
                                : AppColors.accent(context),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Separator Halus Rata Tengah
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Divider(
                  height: 1,
                  thickness: 0.8,
                  color: hasMember
                      ? AppColors.primaryLight.withAlpha(110)
                      : AppColors.border(context).withAlpha(160),
                ),
              ),

              // Row 2: Customer / Member Metadata (Rata Kiri Sempurna dengan Row 1)
              Row(
                children: [
                  if (hasMember) ...[
                    // Avatar Inisial Member (Ukuran presisi 26x26 sama dengan icon Row 1)
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: AppColors.accentFill(context),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Center(
                        child: Text(
                          customer.initials,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),

                    // Info Nama & Saldo
                    Expanded(
                      child: InkWell(
                        onTap: () {
                          HapticFeedback.selectionClick();
                          MemberSelectorModal.show(context);
                        },
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                customer.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textMain(context),
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 1.5,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.amber.shade600,
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: const Text(
                                'MEMBER',
                                style: TextStyle(
                                  fontSize: 8,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '• ${customer.pointsBalance} Poin',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: AppColors.textSub(context),
                              ),
                            ),
                            if (hasRedeemed) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.accentSoft(context),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                                child: Text(
                                  '-${CurrencyFormatter.format(cartController.pointsDiscountAmount)}',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.accentDark(context),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),

                    // Tombol Lepas Member (X)
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        HapticFeedback.lightImpact();
                        cartController.removeCustomer();
                      },
                      child: Container(
                        padding: const EdgeInsets.all(5),
                        decoration: BoxDecoration(
                          color: AppColors.surface(context),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.border(context)),
                        ),
                        child: Icon(
                          Icons.close_rounded,
                          size: 14,
                          color: AppColors.textSub(context),
                        ),
                      ),
                    ),
                  ] else if (guestName.isNotEmpty) ...[
                    // Non-Member dengan Nama Manual (Ukuran presisi 26x26)
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: AppColors.accentSoft(context),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Icon(
                        Icons.person_rounded,
                        size: 15,
                        color: AppColors.accent(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Pelanggan: $guestName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMain(context),
                        ),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        MemberSelectorModal.show(context);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft(context),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AppColors.primaryLight.withAlpha(120),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.card_membership_rounded,
                              size: 12,
                              color: AppColors.accent(context),
                            ),
                            SizedBox(width: 4),
                            Text(
                              '+ Member WA',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppColors.accentDark(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ] else ...[
                    // Non-Member umum / Guest (Ukuran presisi 26x26 sama dengan icon Row 1)
                    Container(
                      width: 26,
                      height: 26,
                      decoration: BoxDecoration(
                        color: AppColors.accentSoft(context),
                        borderRadius: BorderRadius.circular(7),
                      ),
                      child: Icon(
                        Icons.person_outline_rounded,
                        size: 15,
                        color: AppColors.accent(context),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Pelanggan Umum',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppColors.textSub(context),
                        ),
                      ),
                    ),
                    InkWell(
                      borderRadius: BorderRadius.circular(6),
                      onTap: () {
                        HapticFeedback.selectionClick();
                        MemberSelectorModal.show(context);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft(context),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: AppColors.primaryLight.withAlpha(120),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.add_rounded,
                              size: 13,
                              color: AppColors.accent(context),
                            ),
                            SizedBox(width: 2),
                            Text(
                              'Pilih Member',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppColors.accentDark(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (hasMember) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      SpinSessionDialog.show(context, customer: customer);
                    },
                    icon: const Icon(Icons.casino_rounded, size: 14),
                    label: const Text(
                      'Buka Sesi Spin Wheel',
                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.accent(context),
                      backgroundColor: AppColors.card(context),
                      side: BorderSide(color: AppColors.accent(context).withAlpha(110)),
                      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 10),
                      minimumSize: const Size(0, 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    });
  }
}
