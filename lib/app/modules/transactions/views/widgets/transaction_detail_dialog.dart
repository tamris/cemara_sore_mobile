import 'package:flutter/material.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../data/models/transaction_model.dart';
import '../../controllers/transactions_controller.dart';
import 'change_payment_method_dialog.dart';

class TransactionDetailDialog {
  static void show(
    BuildContext context,
    TransactionModel tx,
    TransactionsController controller,
  ) {
    showDialog(
      context: context,
      builder: (dialogContext) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Container(
          width: 480,
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.88,
          ),
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Header Dialog
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: tx.isCompleted
                          ? AppColors.accentSoft(context)
                          : (tx.isPending ? AppColors.warningBg(context) : AppColors.dangerBg(context)),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      tx.isCompleted
                          ? Icons.receipt_long_rounded
                          : (tx.isPending ? Icons.pending_actions_rounded : Icons.cancel_outlined),
                      color: tx.isCompleted
                          ? AppColors.accent(context)
                          : (tx.isPending ? AppColors.warning : AppColors.danger),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                tx.invoiceNumber,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: tx.isCompleted
                                    ? AppColors.accentSoft(context)
                                    : (tx.isPending ? AppColors.warningBg(context) : AppColors.dangerBg(context)),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                tx.isPending ? 'OPEN BILL' : tx.status.toUpperCase(),
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  color: tx.isCompleted
                                      ? AppColors.accentDark(context)
                                      : (tx.isPending ? AppColors.warning : AppColors.danger),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${tx.time} • ${tx.date}',
                          style: TextStyle(fontSize: 12, color: AppColors.textSub(context)),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () => Navigator.of(dialogContext).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // 2. Info Badges
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _buildBadge(
                    tx.isDineIn ? Icons.restaurant_rounded : Icons.shopping_bag_outlined,
                    tx.isDineIn ? 'Dine In' : 'Take Away',
                    tx.isDineIn ? AppColors.accent(context) : const Color(0xFFD97706),
                  ),
                  if (tx.hasTable)
                    _buildBadge(
                      Icons.table_restaurant_rounded,
                      'Meja ${tx.cleanTableNumber}',
                      const Color(0xFF4F46E5),
                    ),
                  if (tx.hasCustomer)
                    _buildBadge(
                      Icons.person_rounded,
                      tx.customerName!.trim(),
                      const Color(0xFF0284C7),
                    ),
                  _buildBadge(
                    Icons.payment_rounded,
                    tx.isPending
                        ? 'BELUM BAYAR'
                        : tx.paymentMethod.toUpperCase(),
                    tx.isPending ? AppColors.warning : AppColors.secondary,
                  ),
                  if (!tx.isPending && !tx.isCancelled)
                    InkWell(
                      onTap: () {
                        Navigator.of(dialogContext).pop();
                        ChangePaymentMethodDialog.show(
                          context,
                          transaction: tx,
                        );
                      },
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft(context),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.primaryLight.withAlpha(120)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.swap_horiz_rounded, size: 13, color: AppColors.accentDark(context)),
                            SizedBox(width: 4),
                            Text(
                              'Ubah Metode',
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.accentDark(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              const Divider(height: 24),

              // 3. Daftar Item Pesanan
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Rincian Menu',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textMain(context)),
                  ),
                  Text(
                    '${tx.itemsCount > 0 ? tx.itemsCount : tx.details.length} Item',
                    style: TextStyle(fontSize: 12, color: AppColors.textSub(context)),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              Flexible(
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.border(context)),
                  ),
                  child: tx.details.isEmpty
                      ? const Center(
                          child: Padding(
                            padding: EdgeInsets.all(16.0),
                            child: Text(
                              'Tidak ada rincian item.',
                              style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                            ),
                          ),
                        )
                      : ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.all(12),
                          itemCount: tx.details.length,
                          separatorBuilder: (_, __) => const Divider(height: 14),
                          itemBuilder: (context, i) {
                            final item = tx.details[i];

                            // Bersihkan catatan dari nama add-ons agar tidak dobel/tumpuk dengan badge item.addons
                            String cleanNotes = (item.notes ?? '').trim();
                            if (item.addons.isNotEmpty && cleanNotes.isNotEmpty) {
                              for (final a in item.addons) {
                                final pattern = RegExp(r'(\+\s*)?' + RegExp.escape(a.name), caseSensitive: false);
                                cleanNotes = cleanNotes.replaceAll(pattern, '');
                              }
                              final parts = cleanNotes
                                  .split(RegExp(r'[•,]'))
                                  .map((p) => p.trim())
                                  .where((p) => p.isNotEmpty && p != '+')
                                  .toList();
                              cleanNotes = parts.join(' • ');
                            }

                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: AppColors.accentSoft(context),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${item.quantity}x',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.accentDark(context),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textMain(context),
                                        ),
                                      ),
                                       if (item.addons.isNotEmpty)
                                         Padding(
                                           padding: const EdgeInsets.only(top: 3),
                                           child: Wrap(
                                             spacing: 4,
                                             runSpacing: 2,
                                             children: item.addons.map((a) {
                                               return Container(
                                                 padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                                 decoration: BoxDecoration(
                                                   color: AppColors.accentSoft(context),
                                                   borderRadius: BorderRadius.circular(4),
                                                 ),
                                                 child: Text(
                                                   '+ ${a.name}',
                                                   style: TextStyle(
                                                     fontSize: 10.5,
                                                     fontWeight: FontWeight.w600,
                                                     color: AppColors.accentDark(context),
                                                   ),
                                                 ),
                                               );
                                             }).toList(),
                                           ),
                                         ),
                                       if (cleanNotes.isNotEmpty)
                                         Padding(
                                           padding: const EdgeInsets.only(top: 2),
                                           child: Text(
                                             cleanNotes.startsWith('+') ? cleanNotes : 'Catatan: $cleanNotes',
                                             style: TextStyle(
                                               fontSize: 11,
                                               fontStyle: FontStyle.italic,
                                               color: AppColors.textSub(context),
                                             ),
                                           ),
                                         ),
                                       if (item.quantity > 1 && item.price > 0)
                                         Padding(
                                           padding: const EdgeInsets.only(top: 2),
                                           child: Text(
                                             '${item.quantity} x ${CurrencyFormatter.format(item.price)}',
                                             style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                                           ),
                                         ),
                                    ],
                                  ),
                                ),
                                Text(
                                  CurrencyFormatter.format(item.subtotal),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.textMain(context),
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
                ),
              ),
              const SizedBox(height: 12),

              // 4. Ringkasan Pembayaran
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.card(context),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border(context)),
                ),
                child: Column(
                  children: [
                    if (tx.discount > 0 || tx.pointsDiscountAmount > 0 || tx.tax > 0 || tx.takeawayFee > 0) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Subtotal', style: TextStyle(fontSize: 12, color: AppColors.textSub(context))),
                          Text(
                            CurrencyFormatter.format(
                              tx.subtotal > 0
                                  ? tx.subtotal
                                  : tx.details.fold<double>(0.0, (s, d) => s + d.subtotal),
                            ),
                            style: const TextStyle(fontSize: 12),
                          ),
                        ],
                      ),
                      if (tx.discount > 0) ...[
                        const SizedBox(height: 3),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Diskon', style: TextStyle(fontSize: 12, color: AppColors.textSub(context))),
                            Text(
                              '-${CurrencyFormatter.format(tx.discount)}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.danger),
                            ),
                          ],
                        ),
                      ],
                      if (tx.pointsDiscountAmount > 0) ...[
                        const SizedBox(height: 3),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              tx.pointsRedeemed > 0 ? 'Tukar Poin (${tx.pointsRedeemed} pt)' : 'Tukar Poin',
                              style: TextStyle(fontSize: 12, color: AppColors.textSub(context)),
                            ),
                            Text(
                              '-${CurrencyFormatter.format(tx.pointsDiscountAmount)}',
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.accentDark(context)),
                            ),
                          ],
                        ),
                      ],
                      if (tx.tax > 0) ...[
                        const SizedBox(height: 3),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Pajak', style: TextStyle(fontSize: 12, color: AppColors.textSub(context))),
                            Text(
                              '+${CurrencyFormatter.format(tx.tax)}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.info),
                            ),
                          ],
                        ),
                      ],
                      if (tx.takeawayFee > 0) ...[
                        const SizedBox(height: 3),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Biaya Take Away', style: TextStyle(fontSize: 12, color: AppColors.textSub(context))),
                            Text(
                              '+${CurrencyFormatter.format(tx.takeawayFee)}',
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.warning),
                            ),
                          ],
                        ),
                      ],
                      const Divider(height: 12),
                    ],
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Total Transaksi', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        Text(
                          CurrencyFormatter.format(tx.total),
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.accentDark(context),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Metode Bayar', style: TextStyle(fontSize: 12, color: AppColors.textSub(context))),
                        Text(
                          tx.paymentMethod.toUpperCase(),
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textMain(context)),
                        ),
                      ],
                    ),
                    if (tx.paid > 0) ...[
                      const SizedBox(height: 4),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Nominal Dibayar', style: TextStyle(fontSize: 12, color: AppColors.textSub(context))),
                          Text(CurrencyFormatter.format(tx.paid), style: const TextStyle(fontSize: 12)),
                        ],
                      ),
                    ],
                    if (tx.change > 0) ...[
                      const SizedBox(height: 2),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('Kembalian', style: TextStyle(fontSize: 12, color: AppColors.textSub(context))),
                          Text(
                            CurrencyFormatter.format(tx.change),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.success),
                          ),
                        ],
                      ),
                    ],
                    if (tx.isPending) ...[
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AppColors.warningBg(context),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.warning.withAlpha(60)),
                        ),
                        child: const Row(
                          children: [
                            Icon(Icons.info_outline_rounded, size: 14, color: AppColors.warning),
                            SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                'Open Bill aktif (Belum diselesaikan kasir)',
                                style: TextStyle(fontSize: 11.5, color: AppColors.warning, fontWeight: FontWeight.w600),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 5. Tombol Aksi Bawah
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        side: BorderSide(color: AppColors.border(context)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      icon: const Icon(Icons.receipt_outlined, size: 18),
                      label: Text(
                        tx.isPending ? 'Lihat Tagihan Bill' : 'Lihat Kertas Struk',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                      ),
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                        controller.previewReceipt(tx.id);
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: tx.isPending ? AppColors.warning : AppColors.accentFill(context),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        elevation: 0,
                      ),
                      icon: const Icon(Icons.print_rounded, size: 18),
                      label: Text(
                        tx.isPending ? 'Cetak Tagihan Bill' : 'Cetak Struk',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                      ),
                      onPressed: () {
                        Navigator.of(dialogContext).pop();
                        controller.printOrPreviewReceipt(tx.id);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.accent(context),
                    backgroundColor: AppColors.sandBg(context),
                    side: BorderSide(color: AppColors.accent(context).withAlpha(90)),
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.soup_kitchen_rounded, size: 18),
                  label: const Text(
                    'Cetak Struk Dapur',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                  onPressed: () {
                    Navigator.of(dialogContext).pop();
                    controller.printKitchenReceipt(tx.id);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _buildBadge(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4.5),
      decoration: BoxDecoration(
        color: color.withAlpha(25),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color),
            ),
          ),
        ],
      ),
    );
  }
}
