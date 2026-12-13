import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/skeletons/online_order_skeleton.dart';
import '../controllers/online_orders_controller.dart';
import 'widgets/online_order_card.dart';

class OnlineOrdersView extends GetView<OnlineOrdersController> {
  const OnlineOrdersView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      
      appBar: AppBar(
        titleSpacing: 0,
        title: Obx(() {
          final isActive = controller.isStoreOnlineActive.value;
          return Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isActive ? Icons.delivery_dining_rounded : Icons.pause_circle_outline_rounded,
                color: isActive ? AppColors.accent(context) : AppColors.danger,
                size: 22,
              ),
              const SizedBox(width: 6),
              const Flexible(
                child: Text(
                  'Pesanan Online',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                  overflow: TextOverflow.ellipsis,
                  maxLines: 1,
                ),
              ),
            ],
          );
        }),
        actions: [
          // Modern Interactive Toggle: Toko Online Buka / Dijeda
          Obx(() {
            final isActive = controller.isStoreOnlineActive.value;
            final isToggling = controller.isTogglingStore.value;

            return Tooltip(
              message: isActive
                  ? 'Penerimaan Pesanan Aktif (Geser/Ketuk untuk Jeda)'
                  : 'Penerimaan Pesanan Dijeda (Geser/Ketuk untuk Buka)',
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0, horizontal: 4),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(24),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(24),
                    onTap: isToggling ? null : () => controller.toggleOnlineOrderStoreActive(),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      curve: Curves.easeInOut,
                      padding: const EdgeInsets.only(left: 10, right: 4, top: 2, bottom: 2),
                      decoration: BoxDecoration(
                        color: isActive ? AppColors.accentSoft(context) : AppColors.surface(context),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(
                          color: isActive ? AppColors.accent(context).withAlpha(120) : AppColors.border(context),
                          width: 1.2,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 250),
                            width: 8,
                            height: 8,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: isActive ? AppColors.accent(context) : const Color(0xFF94A3B8),
                              boxShadow: isActive
                                  ? [
                                      BoxShadow(
                                        color: AppColors.accent(context).withAlpha(120),
                                        blurRadius: 4,
                                        spreadRadius: 1,
                                      ),
                                    ]
                                  : null,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isActive ? 'Buka' : 'Jeda',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: isActive ? AppColors.accentDark(context) : AppColors.textSub(context),
                            ),
                          ),
                          const SizedBox(width: 4),
                          if (isToggling)
                            const Padding(
                              padding: EdgeInsets.symmetric(horizontal: 8),
                              child: SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              ),
                            )
                          else
                            IgnorePointer(
                              child: SizedBox(
                                height: 26,
                                child: FittedBox(
                                  fit: BoxFit.contain,
                                  child: Switch.adaptive(
                                    value: isActive,
                                    activeThumbColor: AppColors.accent(context),
                                    activeTrackColor: AppColors.accent(context).withAlpha(80),
                                    inactiveThumbColor: const Color(0xFF94A3B8),
                                    inactiveTrackColor: AppColors.border(context),
                                    onChanged: (_) {},
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            );
          }),

          // Refresh Button
          IconButton(
            tooltip: 'Segarkan Data',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => controller.fetchOrders(),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // Banner Status Toko Dijeda
          _buildPausedBanner(),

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
                    hintText: 'Cari nomor meja, nama pelanggan, atau invoice...',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: Obx(() {
                      if (controller.searchQuery.value.isEmpty) return const SizedBox.shrink();
                      return IconButton(
                        icon: const Icon(Icons.clear_rounded, size: 18),
                        onPressed: controller.clearSearch,
                      );
                    }),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    fillColor: AppColors.surface(context),
                    filled: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.border(context)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: AppColors.border(context)),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                _buildStatusTabs(),
              ],
            ),
          ),

          // 2. Orders Grid / List (Responsive Layout)
          Expanded(
            child: Obx(() {
              if (controller.isLoading.value) {
                return const OnlineOrderSkeleton();
              }

              if (controller.orders.isEmpty) {
                return _buildEmptyState();
              }

              return LayoutBuilder(
                builder: (context, constraints) {
                  final crossAxisCount = constraints.maxWidth >= 1100
                      ? 3
                      : (constraints.maxWidth >= 650 ? 2 : 1);

                  // Mobile Layout (Single Column)
                  if (crossAxisCount == 1) {
                    return RefreshIndicator(
                      onRefresh: () => controller.fetchOrders(),
                      child: ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                        itemCount: controller.orders.length,
                        itemBuilder: (context, index) {
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 14.0),
                            child: SizedBox(
                              height: 330,
                              child: OnlineOrderCard(
                                order: controller.orders[index],
                                controller: controller,
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  }

                  // Tablet / Desktop Grid Layout (Multi Column KDS Style)
                  return RefreshIndicator(
                    onRefresh: () => controller.fetchOrders(),
                    child: GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: crossAxisCount,
                        crossAxisSpacing: 14,
                        mainAxisSpacing: 14,
                        mainAxisExtent: 330,
                      ),
                      itemCount: controller.orders.length,
                      itemBuilder: (context, index) {
                        return OnlineOrderCard(
                          order: controller.orders[index],
                          controller: controller,
                        );
                      },
                    ),
                  );
                },
              );
            }),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusTabs() {
    return Obx(() {
      final selected = controller.selectedTab.value;
      final stats = controller.stats.value;

      final tabs = [
        {'id': 'active', 'label': 'Semua Aktif', 'count': stats.active, 'color': AppColors.accent(Get.context!)},
        {'id': 'pending', 'label': 'Menunggu', 'count': stats.pending, 'color': AppColors.warning},
        {'id': 'processing', 'label': 'Dimasak', 'count': stats.processing, 'color': AppColors.info},
        {'id': 'ready', 'label': 'Siap Diambil', 'count': stats.ready, 'color': AppColors.accent(Get.context!)},
        {'id': 'completed', 'label': 'Selesai', 'count': stats.completedToday, 'color': AppColors.success},
        {'id': 'cancelled', 'label': 'Dibatalkan', 'count': stats.cancelledToday, 'color': AppColors.danger},
      ];

      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: tabs.map((tab) {
            final isCurrent = selected == tab['id'];
            final color = tab['color'] as Color;
            final count = tab['count'] as int;

            return Padding(
              padding: const EdgeInsets.only(right: 8.0),
              child: Material(
                color: isCurrent ? color : AppColors.surface(Get.context!),
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => controller.changeTab(tab['id'] as String),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: isCurrent ? color : AppColors.border(Get.context!),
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
                            fontWeight: isCurrent ? FontWeight.bold : FontWeight.w600,
                            color: isCurrent ? Colors.white : AppColors.textMain(Get.context!),
                          ),
                        ),
                        if (count > 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: isCurrent ? Colors.white.withAlpha(50) : color.withAlpha(30),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '$count',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: isCurrent ? Colors.white : color,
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
      );
    });
  }

  Widget _buildEmptyState() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: AppColors.accentSoft(Get.context!),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.delivery_dining_outlined,
                size: 54,
                color: AppColors.accent(Get.context!),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Belum Ada Pesanan',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 6),
            Text(
              'Pesanan online baru dari pelanggan akan otomatis muncul di halaman ini.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: AppColors.textSub(Get.context!)),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentFill(Get.context!),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Segarkan'),
              onPressed: () => controller.fetchOrders(),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPausedBanner() {
    return Obx(() {
      if (controller.isStoreOnlineActive.value) return const SizedBox.shrink();
      final isToggling = controller.isTogglingStore.value;

      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: AppColors.dangerBg(Get.context!),
          border: Border(
            bottom: BorderSide(
              color: AppColors.isDark(Get.context!)
                  ? AppColors.danger.withAlpha(80)
                  : const Color(0xFFFECDD3),
            ),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: AppColors.dangerBg(Get.context!),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(Icons.pause_circle_filled_rounded, color: AppColors.danger, size: 20),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Penerimaan Pesanan Online Sedang Dijeda',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.isDark(Get.context!)
                          ? Colors.red.shade200
                          : const Color(0xFF991B1B),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Pelanggan saat ini tidak dapat membuat pesanan baru dari menu online.',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppColors.isDark(Get.context!)
                          ? Colors.red.shade300
                          : const Color(0xFFB91C1C),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            ElevatedButton.icon(
              onPressed: isToggling ? null : () => controller.toggleOnlineOrderStoreActive(),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.accentFill(Get.context!),
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                elevation: 0,
              ),
              icon: isToggling
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Icon(Icons.play_arrow_rounded, size: 18),
              label: Text(
                isToggling ? 'Mengaktifkan...' : 'Buka Pesanan',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      );
    });
  }
}
