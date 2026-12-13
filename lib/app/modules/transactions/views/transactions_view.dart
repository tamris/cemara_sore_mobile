import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../controllers/transactions_controller.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/skeletons/list_item_skeleton.dart';
import '../../../data/models/transaction_model.dart';
import 'widgets/transaction_detail_dialog.dart';

class TransactionsView extends GetView<TransactionsController> {
  const TransactionsView({super.key});

  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      controller.fetchTodayTransactions(silent: true);
    });

    return Scaffold(
      
      appBar: AppBar(
        title: const Text(
          'Riwayat Transaksi Hari Ini',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded),
            tooltip: 'Segarkan',
            onPressed: () => controller.fetchTodayTransactions(),
          ),
        ],
      ),
      body: Column(
        children: [
          // 1. Search Bar & Status Filter Tabs
          Container(
            color: AppColors.card(context),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: controller.searchController,
                  onChanged: controller.onSearch,
                  decoration: InputDecoration(
                    hintText: 'Cari no invoice, meja, nama pelanggan...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: Obx(() {
                      if (controller.searchQuery.value.isEmpty) {
                        return const SizedBox.shrink();
                      }
                      return IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: controller.clearSearch,
                      );
                    }),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    fillColor: AppColors.surface(context),
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: AppColors.border(context),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: AppColors.border(context),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _buildStatusTabs(),
              ],
            ),
          ),

          // Transactions List
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value) {
                return const ListItemSkeleton();
              }

              if (controller.transactions.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(20),
                          decoration: BoxDecoration(
                            color: AppColors.accentSoft(context),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.receipt_outlined,
                            size: 48,
                            color: AppColors.accent(context),
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'Belum Ada Transaksi',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textMain(context),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          controller.selectedPaymentMethod.value != 'all'
                              ? 'Tidak ada transaksi dengan metode ini.'
                              : 'Riwayat transaksi hari ini akan muncul di sini.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            color: AppColors.textSub(context),
                            height: 1.4,
                          ),
                        ),
                        if (controller.selectedPaymentMethod.value !=
                            'all') ...[
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () =>
                                controller.changePaymentMethod('all'),
                            icon: const Icon(Icons.refresh_rounded, size: 16),
                            label: const Text(
                              'Reset Filter Metode',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.accent(context),
                              side: BorderSide(color: AppColors.accent(context)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(20),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 8,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              }

              return RefreshIndicator(
                color: AppColors.accent(context),
                onRefresh: () => controller.fetchTodayTransactions(),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.maxWidth;
                    final isTabletOrDesktop = width >= 600;
                    final int crossAxisCount = width >= 1050 ? 3 : 2;
                    // Tinggi seragam pas di bawah item lainnya (tanpa ruang kosong berlebih & aman overflow)
                    const double cardExtent = 210;

                    return CustomScrollView(
                      controller: controller.scrollController,
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      cacheExtent: 600,
                      slivers: [
                        if (isTabletOrDesktop)
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                            sliver: SliverGrid(
                              gridDelegate:
                                  SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: crossAxisCount,
                                crossAxisSpacing: 14,
                                mainAxisSpacing: 14,
                                mainAxisExtent: cardExtent,
                              ),
                              delegate: SliverChildBuilderDelegate((
                                context,
                                index,
                              ) {
                                final tx = controller.transactions[index];
                                return _buildTransactionCard(
                                  context,
                                  tx,
                                  isGrid: true,
                                );
                              }, childCount: controller.transactions.length),
                            ),
                          )
                        else
                          SliverPadding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                            sliver: SliverList(
                              delegate: SliverChildBuilderDelegate((
                                context,
                                index,
                              ) {
                                final tx = controller.transactions[index];
                                return Padding(
                                  padding: EdgeInsets.only(
                                    bottom:
                                        index ==
                                            controller.transactions.length - 1
                                        ? 0
                                        : 10,
                                  ),
                                  child: _buildTransactionCard(
                                    context,
                                    tx,
                                    isGrid: false,
                                  ),
                                );
                              }, childCount: controller.transactions.length),
                            ),
                          ),

                        // Bottom Loading Spinner or End-of-List Indicator
                        SliverToBoxAdapter(
                          child: Obx(() {
                            if (controller.isLoadingMore.value) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 20,
                                ),
                                child: Center(
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: AppColors.accent(context),
                                        ),
                                      ),
                                      const SizedBox(width: 12),
                                      Text(
                                        'Memuat transaksi berikutnya...',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textSub(context),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }

                            if (!controller.hasMore.value &&
                                controller.transactions.length >= 21) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 20,
                                ),
                                child: Center(
                                  child: Text(
                                    'Semua transaksi hari ini telah ditampilkan',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: AppColors.textSub(context),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              );
                            }

                            return const SizedBox(height: 16);
                          }),
                        ),
                      ],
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

  Widget _buildStatusTabs() {
    return Builder(
      builder: (context) => Obx(() {
      final selected = controller.selectedTab.value;
      final stats = controller.stats.value;

      final tabs = [
        {
          'id': 'completed',
          'label': 'Selesai',
          'count': stats.completed,
          'color': AppColors.accentFill(context),
          'badgeColor': AppColors.accent(context),
        },
        {
          'id': 'pending',
          'label': 'Open Bill',
          'count': stats.pending,
          'color': AppColors.warning,
          'badgeColor': AppColors.warning,
        },
        {
          'id': 'cancelled',
          'label': 'Dibatalkan',
          'count': stats.cancelled,
          'color': AppColors.danger,
          'badgeColor': AppColors.danger,
        },
        {
          'id': 'all',
          'label': 'Semua',
          'count': stats.all,
          'color': AppColors.secondary,
          'badgeColor': AppColors.secondary,
        },
      ];

      return Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: tabs.map((tab) {
                  final isCurrent = selected == tab['id'];
                  final color = tab['color'] as Color;
                  final badgeColor = tab['badgeColor'] as Color;
                  final count = tab['count'] as int;

                  return Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: Material(
                      color: isCurrent ? color : AppColors.surface(context),
                      borderRadius: BorderRadius.circular(20),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(20),
                        onTap: () => controller.changeTab(tab['id'] as String),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: isCurrent ? badgeColor : AppColors.border(context),
                              width: 1.2,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                tab['label'] as String,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: isCurrent
                                      ? FontWeight.bold
                                      : FontWeight.w600,
                                  color: isCurrent
                                      ? Colors.white
                                      : AppColors.textMain(context),
                                ),
                              ),
                              if (count > 0) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isCurrent
                                        ? Colors.white.withAlpha(50)
                                        : badgeColor.withAlpha(30),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '$count',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: isCurrent ? Colors.white : badgeColor,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
          ),
          const SizedBox(width: 8),
          _buildPaymentDropdown(context),
        ],
      );
    }),
    );
  }

  Widget _buildPaymentDropdown(BuildContext context) {
    final currentMethod = controller.selectedPaymentMethod.value;
    final bool isFiltered = currentMethod != 'all';

    String currentLabel = 'Metode';
    IconData currentIcon = Icons.filter_list_rounded;
    Color currentColor = AppColors.textSub(context);

    switch (currentMethod) {
      case 'cash':
        currentLabel = 'Tunai';
        currentIcon = Icons.payments_outlined;
        currentColor = AppColors.success;
        break;
      case 'qris':
        currentLabel = 'QRIS';
        currentIcon = Icons.qr_code_2_rounded;
        currentColor = AppColors.secondary;
        break;
      case 'transfer':
        currentLabel = 'Transfer';
        currentIcon = Icons.account_balance_outlined;
        currentColor = AppColors.info;
        break;
      default:
        currentLabel = 'Metode';
        currentIcon = Icons.filter_list_rounded;
        currentColor = AppColors.textSub(context);
    }

    return PopupMenuButton<String>(
      tooltip: 'Filter Metode Pembayaran',
      position: PopupMenuPosition.under,
      offset: const Offset(0, 8),
      elevation: 6,
      shadowColor: Colors.black.withAlpha(40),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: AppColors.border(context), width: 1.2),
      ),
      color: AppColors.card(context),
      initialValue: currentMethod,
      onSelected: (val) => controller.changePaymentMethod(val),
      itemBuilder: (context) => [
        _buildPaymentMenuItem(
          context: context,
          value: 'all',
          label: 'Semua Metode',
          icon: Icons.tune_rounded,
          color: AppColors.textSub(context),
          isSelected: currentMethod == 'all',
        ),
        _buildPaymentMenuItem(
          context: context,
          value: 'cash',
          label: 'Tunai (Cash)',
          icon: Icons.payments_outlined,
          color: AppColors.success,
          isSelected: currentMethod == 'cash',
        ),
        _buildPaymentMenuItem(
          context: context,
          value: 'qris',
          label: 'QRIS Digital',
          icon: Icons.qr_code_2_rounded,
          color: AppColors.secondary,
          isSelected: currentMethod == 'qris',
        ),
        _buildPaymentMenuItem(
          context: context,
          value: 'transfer',
          label: 'Transfer Bank',
          icon: Icons.account_balance_outlined,
          color: AppColors.info,
          isSelected: currentMethod == 'transfer',
        ),
      ],
      child: Material(
        color: isFiltered
            ? currentColor.withAlpha(22)
            : AppColors.surface(context),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isFiltered ? currentColor : AppColors.border(context),
              width: 1.2,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                currentIcon,
                size: 15,
                color: isFiltered ? currentColor : AppColors.textSub(context),
              ),
              const SizedBox(width: 6),
              Text(
                currentLabel,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isFiltered ? FontWeight.bold : FontWeight.w600,
                  color: isFiltered ? currentColor : AppColors.textMain(context),
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 16,
                color: isFiltered ? currentColor : AppColors.textSub(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _buildPaymentMenuItem({
    required BuildContext context,
    required String value,
    required String label,
    required IconData icon,
    required Color color,
    required bool isSelected,
  }) {
    return PopupMenuItem<String>(
      value: value,
      height: 42,
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: color.withAlpha(25),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? AppColors.textMain(context)
                    : AppColors.textSub(context),
              ),
            ),
          ),
          if (isSelected)
            Icon(
              Icons.check_circle_rounded,
              size: 18,
              color: color == AppColors.textSub(context)
                  ? AppColors.accent(context)
                  : color,
            ),
        ],
      ),
    );
  }

  @visibleForTesting
  Widget buildTransactionCardForTest(
    BuildContext context,
    TransactionModel tx, {
    bool isGrid = false,
  }) => _buildTransactionCard(context, tx, isGrid: isGrid);

  Widget _buildTransactionCard(
    BuildContext context,
    TransactionModel tx, {
    bool isGrid = false,
  }) {
    final int totalDetails = tx.details.length;
    final int maxItemsToShow = (totalDetails <= 3) ? totalDetails : 3;
    final displayedItems = tx.details.take(maxItemsToShow).toList();
    final int remainingItems = totalDetails - maxItemsToShow;

    final Widget detailsSummaryWidget = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (displayedItems.isNotEmpty) ...[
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
                        color: AppColors.textMain(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    CurrencyFormatter.format(item.subtotal),
                    style: const TextStyle(
                      fontSize: 12,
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
                '+$remainingItems item lainnya... (Ketuk untuk rincian)',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 11,
                  fontStyle: FontStyle.italic,
                  color: AppColors.accent(context),
                ),
              ),
            ),
        ],
      ],
    );

    final Widget topContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // Top Meta
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      tx.invoiceNumber,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textMain(context),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: tx.isCompleted
                          ? AppColors.accentSoft(context)
                          : (tx.isPending
                                ? AppColors.warningBg(context)
                                : AppColors.dangerBg(context)),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      tx.isPending
                          ? 'OPEN BILL'
                          : tx.status.toUpperCase(),
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: tx.isCompleted
                            ? AppColors.accentDark(context)
                            : (tx.isPending
                                  ? AppColors.warning
                                  : AppColors.danger),
                      ),
                    ),
                  ),
                  if (tx.id < 0) ...[
                    const SizedBox(width: 5),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 2,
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
            const SizedBox(width: 6),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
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
                        size: 11,
                        color: AppColors.accent(context),
                      ),
                      const SizedBox(width: 3.5),
                      Text(
                        tx.formattedTime,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textMain(context),
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 3),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 17,
                  color: AppColors.textMuted,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 5),

        // Order Type, Table, Customer & Payment Method Badges (Wrap to prevent overflow)
        Wrap(
          spacing: 5,
          runSpacing: 3,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            // Tipe Pesanan: Dine In vs Take Away
            _buildSmallBadge(
              tx.isDineIn
                  ? Icons.restaurant_rounded
                  : Icons.shopping_bag_outlined,
              tx.isDineIn ? 'Dine In' : 'Take Away',
              tx.isDineIn ? AppColors.accent(context) : const Color(0xFFD97706),
            ),

            // Nomor Meja (jika diisi)
            if (tx.hasTable)
              _buildSmallBadge(
                Icons.table_restaurant_rounded,
                'Meja ${tx.cleanTableNumber}',
                const Color(0xFF4F46E5),
              ),

            // Nama Pelanggan (hanya jika diisi kasir)
            if (tx.hasCustomer)
              _buildSmallBadge(
                Icons.person_rounded,
                tx.customerName!.trim(),
                const Color(0xFF0284C7),
              ),

            // Metode Pembayaran
            _buildSmallBadge(
              Icons.payment_rounded,
              tx.isPending
                  ? 'BELUM BAYAR'
                  : tx.paymentMethod.toUpperCase(),
              tx.isPending
                  ? AppColors.warning
                  : (tx.paymentMethod.toLowerCase().contains(
                              'cash',
                            ) ||
                            tx.paymentMethod.toLowerCase().contains(
                              'tunai',
                            )
                        ? AppColors.success
                        : (tx.paymentMethod.toLowerCase().contains(
                                'qris',
                              )
                            ? AppColors.secondary
                            : AppColors.info)),
            ),
          ],
        ),
        const SizedBox(height: 4),

        // Items details summary (langsung pas di bawah badges)
        detailsSummaryWidget,
      ],
    );

    final Widget bottomContent = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(height: 8, thickness: 0.8),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Total Pembayaran',
                    style: TextStyle(
                      fontSize: 10,
                      color: AppColors.textSub(context),
                    ),
                  ),
                  Text(
                    CurrencyFormatter.format(tx.total),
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
                
                foregroundColor: AppColors.textMain(context),
                side: BorderSide(color: AppColors.border(context)),
                elevation: 0,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
              ),
              icon: const Icon(Icons.print_outlined, size: 15),
              label: const Text(
                'Cetak Struk',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                ),
              ),
              onPressed: () =>
                  controller.printOrPreviewReceipt(tx.id),
            ),
          ],
        ),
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
        onTap: () => TransactionDetailDialog.show(context, tx, controller),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14.0, vertical: 7.5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: isGrid
                ? MainAxisAlignment.spaceBetween
                : MainAxisAlignment.start,
            mainAxisSize: isGrid ? MainAxisSize.max : MainAxisSize.min,
            children: [
              if (isGrid)
                Expanded(
                  child: SingleChildScrollView(
                    physics: const NeverScrollableScrollPhysics(),
                    child: topContent,
                  ),
                )
              else
                topContent,
              bottomContent,
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSmallBadge(IconData icon, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: color.withAlpha(25),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11.5, color: color),
          const SizedBox(width: 3.5),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 130),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
