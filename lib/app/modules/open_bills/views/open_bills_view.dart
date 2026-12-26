import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/open_bills_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/skeletons/list_item_skeleton.dart';
import '../../../data/models/open_bill_model.dart';

class OpenBillsView extends GetView<OpenBillsController> {
  const OpenBillsView({super.key});

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!controller.isLoading.value) {
        controller.fetchOpenBills();
      }
    });

    return Scaffold(
      
      appBar: AppBar(
        titleSpacing: 0,
        title: Obx(
          () => Text(
            'Bill Aktif (${controller.openBills.length})',
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan Data',
            onPressed: () => controller.fetchOpenBills(),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // 1. Search Bar
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Cari meja, nama pelanggan, atau invoice...',
                hintStyle: const TextStyle(
                  fontSize: 13.5,
                  color: AppColors.textMuted,
                ),
                prefixIcon: Icon(
                  Icons.search_rounded,
                  color: AppColors.textSub(context),
                  size: 20,
                ),
                suffixIcon: Obx(() {
                  if (controller.searchQuery.value.isEmpty) {
                    return const SizedBox.shrink();
                  }
                  return IconButton(
                    icon: const Icon(Icons.clear_rounded, size: 18),
                    onPressed: () => controller.onSearchChanged(''),
                  );
                }),
                filled: true,
                fillColor: AppColors.surface(context),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppColors.border(context)),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: AppColors.border(context)),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(
                    color: AppColors.accent(context),
                    width: 1.5,
                  ),
                ),
              ),
              onChanged: (val) => controller.onSearchChanged(val),
            ),
          ),

          // 2. Summary Info Bar (Jika ada data bill tersimpan)
          Obx(() {
            if (controller.openBills.isEmpty) {
              return const SizedBox.shrink();
            }

            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: AppColors.accentSoft(context).withAlpha(120),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: AppColors.primaryLight.withAlpha(80),
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(
                            Icons.receipt_long_rounded,
                            size: 16,
                            color: AppColors.accentDark(context),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '${controller.openBills.length} Bill Tersimpan',
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.accentDark(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Total: ${CurrencyFormatter.format(controller.totalPendingAmount)}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppColors.accentDark(context),
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),

          // 3. Bill Cards List / Grid (Responsive)
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value) {
                return const ListItemSkeleton();
              }

              // State jika tidak ada data
              if (controller.openBills.isEmpty) {
                final isSearching = controller.searchQuery.value
                    .trim()
                    .isNotEmpty;
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(22),
                          decoration: BoxDecoration(
                            color: isSearching
                                ? AppColors.warningBg(context)
                                : AppColors.accentSoft(context),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            isSearching
                                ? Icons.search_off_rounded
                                : Icons.receipt_long_rounded,
                            size: 48,
                            color: isSearching
                                ? AppColors.warning
                                : AppColors.accent(context),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          isSearching
                              ? 'Tidak Ditemukan Bill'
                              : 'Tidak Ada Bill Aktif',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textMain(context),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          isSearching
                              ? 'Tidak ditemukan bill dengan kata kunci "${controller.searchQuery.value}".'
                              : 'Semua pesanan meja telah selesai dibayar atau belum ada bill tersimpan.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSub(context),
                            height: 1.4,
                          ),
                        ),
                        if (isSearching) ...[
                          const SizedBox(height: 14),
                          TextButton.icon(
                            onPressed: () => controller.onSearchChanged(''),
                            icon: const Icon(Icons.clear_rounded, size: 16),
                            label: const Text('Hapus Pencarian'),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }

              final displayedList = controller.openBills;

              return RefreshIndicator(
                color: AppColors.accent(context),
                onRefresh: () => controller.fetchOpenBills(),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;

                    if (width >= 600) {
                      final int crossAxisCount = width >= 1050 ? 3 : 2;
                      // Tinggi seragam pas di bawah item lainnya (rapi tanpa ruang kosong berlebih, konsisten dengan card transaksi)
                      const double cardExtent = 178;

                      return GridView.builder(
                        padding: const EdgeInsets.all(16),
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: crossAxisCount,
                          crossAxisSpacing: 14,
                          mainAxisSpacing: 14,
                          mainAxisExtent: cardExtent,
                        ),
                        itemCount: displayedList.length,
                        itemBuilder: (context, index) {
                          final bill = displayedList[index];
                          return _buildBillCard(context, bill, isGrid: true);
                        },
                      );
                    }

                    return ListView.separated(
                      padding: const EdgeInsets.all(16),
                      itemCount: displayedList.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final bill = displayedList[index];
                        return _buildBillCard(context, bill, isGrid: false);
                      },
                    );
                  },
                ),
              );
            }),
          ),
        ],
      ),
    );
  }

  @visibleForTesting
  Widget buildBillCardForTest(
    BuildContext context,
    OpenBillModel bill, {
    bool isGrid = false,
  }) => _buildBillCard(context, bill, isGrid: isGrid);

  Widget _buildBillCard(
    BuildContext context,
    OpenBillModel bill, {
    bool isGrid = false,
  }) {
    final itemsCount = bill.details.fold<int>(
      0,
      (sum, item) => sum + item.quantity,
    );

    final int totalDetails = bill.details.length;
    final int maxItemsToShow = (totalDetails <= 3) ? totalDetails : 3;
    final displayedItems = bill.details.take(maxItemsToShow).toList();
    final int remainingItems = totalDetails - maxItemsToShow;

    final Widget detailsSummaryWidget = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (bill.details.isNotEmpty) ...[
          ...displayedItems.map((item) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 1.0),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      '${item.quantity}x ${item.name}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppColors.textMain(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    CurrencyFormatter.format(item.subtotal),
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSub(context),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            );
          }),
          if (remainingItems > 0)
            Padding(
              padding: const EdgeInsets.only(top: 1.5),
              child: Text(
                '+$remainingItems menu lainnya...',
                style: TextStyle(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: AppColors.textSub(context),
                ),
              ),
            ),
        ] else ...[
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 2.0),
            child: Text(
              'Belum ada rincian menu tersimpan',
              style: TextStyle(
                fontSize: 11.5,
                fontStyle: FontStyle.italic,
                color: AppColors.textMuted,
              ),
            ),
          ),
        ],
      ],
    );

    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.border(context), width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => controller.resumeBill(bill),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 8.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: isGrid
                ? MainAxisAlignment.spaceBetween
                : MainAxisAlignment.start,
            mainAxisSize: isGrid ? MainAxisSize.max : MainAxisSize.min,
            children: [
              // 1. Header (Meja / Pelanggan + Invoice + Jam) & Items
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Bagian Kiri: Badge Meja/Take Away & Subtitle
                      Expanded(
                        child: Row(
                          children: [
                            // Badge Meja atau Take Away
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 9,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: bill.isTakeAway
                                    ? AppColors.warningBg(context)
                                    : AppColors.accentSoft(context),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: bill.isTakeAway
                                      ? AppColors.warning.withAlpha(120)
                                      : AppColors.primaryLight.withAlpha(120),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    bill.isTakeAway
                                        ? Icons.takeout_dining_rounded
                                        : (bill.tableNumber != null &&
                                                  bill.tableNumber!.isNotEmpty
                                              ? Icons.table_restaurant_rounded
                                              : Icons.person_rounded),
                                    size: 13,
                                    color: bill.isTakeAway
                                        ? AppColors.warning
                                        : AppColors.accentDark(context),
                                  ),
                                  const SizedBox(width: 4),
                                  Flexible(
                                    child: Text(
                                      bill.billTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: bill.isTakeAway
                                            ? AppColors.warning
                                            : AppColors.accentDark(context),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (bill.customerSubtitle != null) ...[
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  '• ${bill.customerSubtitle}',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textMain(context),
                                  ),
                                ),
                              ),
                            ],
                            const SizedBox(width: 6),
                            Flexible(
                              child: Text(
                                bill.invoiceNumber,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppColors.textSub(context),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            if (bill.isOffline || bill.id < 0) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1.5,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.warningBg(context),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: AppColors.warning.withAlpha(120),
                                  ),
                                ),
                                child: const Text(
                                  'OFFLINE',
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.warning,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      const SizedBox(width: 8),

                      // Bagian Kanan: Format Jam saja
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3.5,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.surface(context),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppColors.border(context)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.access_time_rounded,
                              size: 12,
                              color: AppColors.accent(context),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              bill.formattedTime,
                              style: TextStyle(
                                fontSize: 12,
                                color: AppColors.textMain(context),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),

                  // Details summary
                  detailsSummaryWidget,
                ],
              ),

              // 2. Footer (Total Tagihan & Tombol Cetak Struk)
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Divider(height: 10, thickness: 0.8),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Total Tagihan ($itemsCount item)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                color: AppColors.textSub(context),
                              ),
                            ),
                            Text(
                              CurrencyFormatter.format(bill.total),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.accentDark(context),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accentFill(context),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        icon: const Icon(Icons.print_rounded, size: 14),
                        label: const Text(
                          'Cetak Struk',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        onPressed: () => controller.printBill(bill),
                      ),
                      const SizedBox(width: 6),
                      Tooltip(
                        message: 'Cetak Tiket Barista / Dapur',
                        child: InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: () => controller.printKitchenTicket(bill),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.surface(context),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: AppColors.border(context)),
                            ),
                            child: Icon(
                              Icons.restaurant_menu_rounded,
                              size: 15,
                              color: AppColors.accent(context),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
