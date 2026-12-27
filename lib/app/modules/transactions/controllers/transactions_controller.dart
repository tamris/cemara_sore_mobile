import 'dart:async';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../data/models/addon_model.dart';
import '../../../data/models/transaction_model.dart';
import '../../../data/providers/api_provider.dart';
import '../../../data/services/esc_pos_printer_service.dart';
import '../../../data/services/storage_service.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/utils/app_snackbar.dart';
import '../../pos/controllers/pos_controller.dart';
import '../../shift/controllers/shift_controller.dart';
import '../../../data/models/shift_model.dart';
import '../views/widgets/receipt_view_dialog.dart';

class TransactionsController extends GetxController {
  final ApiProvider _apiProvider = Get.find<ApiProvider>();
  final EscPosPrinterService _printerService = Get.find<EscPosPrinterService>();
  final StorageService _storageService = Get.find<StorageService>();

  final RxList<TransactionModel> transactions = <TransactionModel>[].obs;
  final Rx<TransactionStatsModel> stats = TransactionStatsModel.empty().obs;
  final RxString selectedTab = 'completed'.obs; // 'completed', 'pending', 'cancelled', 'all'
  RxString get selectedStatus => selectedTab;
  final RxString selectedPaymentMethod = 'all'.obs; // 'all', 'cash', 'qris', 'transfer'
  final RxString searchQuery = ''.obs;
  final RxBool isLoading = false.obs;
  final RxBool isUpdatingPayment = false.obs;
  final TextEditingController searchController = TextEditingController();

  // --- INFINITE SCROLL / PAGINATION STATE ---
  int currentPage = 1;
  final RxBool hasMore = true.obs;
  final RxBool isLoadingMore = false.obs;
  final ScrollController scrollController = ScrollController();
  Timer? _searchDebounce;

  @override
  void onInit() {
    super.onInit();
    scrollController.addListener(_onScroll);
    fetchTodayTransactions();
  }

  @override
  void onClose() {
    scrollController.removeListener(_onScroll);
    scrollController.dispose();
    _searchDebounce?.cancel();
    searchController.dispose();
    super.onClose();
  }

  void _onScroll() {
    if (!scrollController.hasClients) return;
    final maxScroll = scrollController.position.maxScrollExtent;
    final currentScroll = scrollController.position.pixels;
    // Trigger lazy loading ~300px sebelum mentok dasar
    if (currentScroll >= (maxScroll - 300)) {
      if (!isLoading.value && !isLoadingMore.value && hasMore.value && !_storageService.isOfflineToken) {
        loadMoreTransactions();
      }
    }
  }

  /// Susun daftar transaksi offline dari antrean lokal StorageService (hanya transaksi hari ini)
  List<TransactionModel> _buildOfflineTransactionsList() {
    final offlineQueue = _storageService.getOfflineQueue();
    final List<TransactionModel> result = [];
    final now = DateTime.now();

    for (int i = 0; i < offlineQueue.length; i++) {
      final item = offlineQueue[i];
      final createdAtStr = item['created_at']?.toString() ?? DateTime.now().toIso8601String();
      final dt = DateTime.tryParse(createdAtStr) ?? DateTime.now();

      // Guard: Hanya transaksi yang dibuat pada hari ini yang masuk ke daftar "Transaksi Hari Ini".
      // Transaksi offline kemarin tetap aman tersimpan di antrean untuk disinkronkan ke server.
      if (dt.year != now.year || dt.month != now.month || dt.day != now.day) {
        continue;
      }

      final offlineId = item['offline_id']?.toString() ?? 'OFF-$i';
      final orderType = item['order_type']?.toString() ?? 'dine_in';
      final tableNumber = item['table_number']?.toString() ??
          item['tableNumber']?.toString() ??
          item['no_meja']?.toString();
      final customerName = item['customer_name']?.toString() ??
          item['customerName']?.toString() ??
          item['nama_pelanggan']?.toString() ??
          item['customer']?.toString();
      final paymentMethod = item['payment_method']?.toString() ?? 'cash';
      final paid = (item['paid'] as num?)?.toDouble() ?? 0.0;

      final rawItems = (item['items'] as List?) ?? [];
      final List<TransactionDetailModel> details = [];
      double subtotalCalc = 0.0;

      for (var it in rawItems) {
        if (it is Map) {
          String name = it['name']?.toString() ??
                        it['product_name']?.toString() ??
                        (it['product'] is Map ? it['product']['name']?.toString() : null) ??
                        it['title']?.toString() ??
                        '';
          final pId = int.tryParse((it['product_id'] ?? it['id'] ?? '0').toString()) ?? 0;
          if ((name.isEmpty || name == 'Menu' || name == 'Item') && pId > 0 && Get.isRegistered<PosController>()) {
            final found = Get.find<PosController>().products.firstWhereOrNull((p) => p.id == pId);
            if (found != null && found.name.isNotEmpty) {
              name = found.name;
            }
          }
          if (name.isEmpty) name = 'Menu';

          final qty = int.tryParse((it['quantity'] ?? it['qty'] ?? '1').toString()) ?? 1;
          final prc = double.tryParse((it['unit_price'] ?? it['price'] ?? '0').toString()) ?? 0.0;
          final sub = double.tryParse((it['total_price'] ?? it['subtotal'] ?? (qty * prc)).toString()) ?? (qty * prc);
          subtotalCalc += sub;

          var addonsList = <AddonModel>[];
          if (it['addons'] != null && it['addons'] is List) {
            addonsList = (it['addons'] as List)
                .map((a) => AddonModel.fromJson(Map<String, dynamic>.from(a)))
                .toList();
          }

          details.add(TransactionDetailModel(
            name: name,
            quantity: qty,
            price: prc,
            subtotal: sub,
            notes: it['notes']?.toString(),
            addons: addonsList,
          ));
        }
      }

      final discountPercent = (item['discount_percent'] as num?)?.toDouble() ?? 0.0;
      final taxPercent = (item['tax_percent'] as num?)?.toDouble() ?? 0.0;
      final takeawayFee = (item['takeaway_fee'] as num?)?.toDouble() ?? 0.0;
      final discountAmount = subtotalCalc * (discountPercent / 100);
      final taxAmount = (subtotalCalc - discountAmount) * (taxPercent / 100);
      final storedTotal = (item['total'] as num?)?.toDouble();
      final total = (storedTotal != null && storedTotal > 0)
          ? storedTotal
          : (subtotalCalc - discountAmount + taxAmount + takeawayFee);
      final change = (paymentMethod.toLowerCase() == 'cash') ? max(0.0, paid - total) : 0.0;

      // Synthetic negative ID based on index: -1, -2, -3...
      final syntheticId = -(i + 1);

      final dateStr = '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
      final timeStr = '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';

      result.add(TransactionModel(
        id: syntheticId,
        invoiceNumber: offlineId,
        status: 'completed',
        orderType: orderType,
        tableNumber: tableNumber,
        customerName: customerName,
        paymentMethod: paymentMethod.toUpperCase() == 'CASH' ? 'TUNAI' : paymentMethod.toUpperCase(),
        subtotal: subtotalCalc,
        discount: discountAmount,
        tax: taxAmount,
        takeawayFee: takeawayFee,
        total: total,
        paid: paid,
        change: change,
        itemsCount: details.fold<int>(0, (sum, d) => sum + d.quantity),
        time: timeStr,
        date: dateStr,
        details: details,
      ));
    }

    // Urutkan dari yang terbaru ke terlama (DESC) agar konsisten dengan server
    return result.reversed.toList();
  }

  /// Ambil dan filter transaksi server yang tersimpan di cache lokal saat offline
  List<TransactionModel> _loadCachedServerTransactions() {
    final cachedRaw = _storageService.getCachedTodayTransactions();
    if (cachedRaw.isEmpty) return [];

    final list = cachedRaw.map((e) => TransactionModel.fromJson(e)).toList();

    return list.where((t) {
      // 1. Filter Status / Tab
      if (selectedTab.value == 'completed' && !t.isCompleted) return false;
      if (selectedTab.value == 'pending' && !t.isPending) return false;
      if (selectedTab.value == 'cancelled' && !t.isCancelled) return false;

      // 2. Filter Search Query
      if (searchQuery.value.trim().isNotEmpty) {
        final q = searchQuery.value.trim().toLowerCase();
        final inv = t.invoiceNumber.toLowerCase();
        final table = (t.tableNumber ?? '').toLowerCase();
        final cust = (t.customerName ?? '').toLowerCase();
        return inv.contains(q) || table.contains(q) || cust.contains(q);
      }

      return true;
    }).toList();
  }

  /// Helper untuk memeriksa apakah metode pembayaran transaksi sesuai dengan filter aktif
  bool _matchesPaymentMethod(String txPaymentMethod, String selectedMethod, {bool isPending = false}) {
    if (selectedMethod == 'all') return true;
    // Transaksi pending (Open Bill) belum dibayar ke metode mana pun, sehingga selalu diikutsertakan di semua filter metode pembayaran
    if (isPending) return true;
    final tpm = txPaymentMethod.toLowerCase().trim();
    final pm = selectedMethod.toLowerCase().trim();
    if (tpm.isEmpty || tpm == 'unpaid' || tpm == 'belum bayar') {
      return false;
    }
    if (pm == 'cash' || pm == 'tunai') {
      return tpm.contains('cash') || tpm.contains('tunai');
    }
    if (pm == 'transfer') {
      return tpm.contains('transfer') || tpm.contains('bank') || tpm.contains('debit');
    }
    return tpm.contains(pm);
  }

  /// Hitung statistik (Selesai, Open Bill, Dibatalkan, Semua) sesuai filter metode pembayaran aktif
  TransactionStatsModel _computeFilteredStats(
    String paymentMethod,
    List<TransactionModel> offlineTxs, {
    List<TransactionModel>? currentTxs,
    TransactionStatsModel? serverStats,
    int? currentPaginatorTotal,
  }) {
    final matchingOffline = offlineTxs
        .where((t) => _matchesPaymentMethod(t.paymentMethod, paymentMethod, isPending: t.isPending))
        .toList();
    final int offlineComp = matchingOffline.where((t) => t.isCompleted).length;
    final int offlinePend = matchingOffline.where((t) => t.isPending).length;
    final int offlineCanc = matchingOffline.where((t) => t.isCancelled).length;

    // 1. Jika filter semua metode pembayaran ('all')
    if (paymentMethod == 'all') {
      if (serverStats != null) {
        return TransactionStatsModel(
          all: serverStats.all + offlineTxs.length,
          completed: serverStats.completed + offlineTxs.where((t) => t.isCompleted).length,
          pending: serverStats.pending + offlineTxs.where((t) => t.isPending).length,
          cancelled: serverStats.cancelled + offlineTxs.where((t) => t.isCancelled).length,
        );
      }
      final cachedServerTxs = _loadCachedServerTransactions();
      final comp = cachedServerTxs.where((t) => t.isCompleted).length;
      final pend = cachedServerTxs.where((t) => t.isPending).length;
      final canc = cachedServerTxs.where((t) => t.isCancelled).length;

      return TransactionStatsModel(
        all: cachedServerTxs.length + offlineTxs.length,
        completed: comp + offlineTxs.where((t) => t.isCompleted).length,
        pending: pend + offlineTxs.where((t) => t.isPending).length,
        cancelled: canc + offlineTxs.where((t) => t.isCancelled).length,
      );
    }

    // 2. Jika filter metode pembayaran spesifik (cash, qris, transfer)
    // Saat ONLINE: Gunakan hasil hitung dari paginator / transaksi aktif yang difetch dari server
    if (currentTxs != null || currentPaginatorTotal != null) {
      final int serverCompCount;
      if (selectedTab.value == 'completed' || selectedTab.value == 'all') {
        final int matchedCount = currentTxs
                ?.where((t) => t.isCompleted && _matchesPaymentMethod(t.paymentMethod, paymentMethod))
                .length ??
            0;

        // Validasi apakah paginator total dari server benar-benar memfilter paymentMethod:
        // Jika server mengembalikan transaksi yang metode pembayarannya tidak cocok (unfiltered),
        // atau jika matchedCount == 0 sedangkan paginatorTotal > 0,
        // maka JANGAN percaya paginatorTotal dari server, gunakan matchedCount yang sebenarnya.
        final bool isServerStrictlyFiltered = currentTxs != null &&
            (currentPaginatorTotal == null || currentPaginatorTotal == 0
                ? currentTxs.isEmpty
                : (matchedCount > 0 &&
                    currentTxs.every((t) => _matchesPaymentMethod(t.paymentMethod, paymentMethod))));

        if (isServerStrictlyFiltered && currentPaginatorTotal != null) {
          serverCompCount = currentPaginatorTotal;
        } else {
          serverCompCount = matchedCount;
        }
      } else {
        final cachedRaw = _storageService.getCachedTodayTransactions();
        final allCached = cachedRaw.map((e) => TransactionModel.fromJson(e)).toList();
        serverCompCount = allCached
            .where((t) => t.isCompleted && _matchesPaymentMethod(t.paymentMethod, paymentMethod))
            .length;
      }

      // Open Bill (pending) belum dibayar, sehingga SELALU muncul dan dihitung di semua filter metode pembayaran
      final int pend = (serverStats?.pending ?? stats.value.pending) + offlinePend;
      final int comp = serverCompCount + offlineComp;
      final int canc = offlineCanc;
      final int all = comp + pend + canc;

      return TransactionStatsModel(
        all: all,
        completed: comp,
        pending: pend,
        cancelled: canc,
      );
    }

    // 3. Saat OFFLINE: Hitung dari cache server yang difilter + antrean offline
    final cachedServerTxs = _loadCachedServerTransactions();
    final matchingCached = cachedServerTxs
        .where((t) => _matchesPaymentMethod(t.paymentMethod, paymentMethod, isPending: t.isPending))
        .toList();
    final int comp = matchingCached.where((t) => t.isCompleted).length + offlineComp;
    final int pend = matchingCached.where((t) => t.isPending).length + offlinePend;
    final int canc = matchingCached.where((t) => t.isCancelled).length + offlineCanc;
    final int all = comp + pend + canc;

    return TransactionStatsModel(
      all: all,
      completed: comp,
      pending: pend,
      cancelled: canc,
    );
  }

  /// Hitung statistik transaksi saat offline (menggunakan snapshot server + offline queue)
  void _computeOfflineStats(List<TransactionModel> offlineTxs) {
    final cachedStats = _storageService.getCachedTodayStats();
    TransactionStatsModel? serverStats;
    if (cachedStats != null) {
      serverStats = TransactionStatsModel.fromJson(cachedStats);
    }
    stats.value = _computeFilteredStats(
      selectedPaymentMethod.value,
      offlineTxs,
      serverStats: serverStats,
    );
  }

  /// Susun payload struk untuk transaksi offline
  Map<String, dynamic> _buildOfflineReceiptPayload(TransactionModel tx) {
    final posCtrl = Get.isRegistered<PosController>() ? Get.find<PosController>() : null;
    final cafeSettings = posCtrl?.cafeSettings.value;
    final shopName = (cafeSettings?.shopName.isNotEmpty == true) ? cafeSettings!.shopName : 'CEMARA SORE';
    final address = (cafeSettings?.address.isNotEmpty == true) ? cafeSettings!.address : '';
    final phone = cafeSettings?.phone ?? '';

    final cashierName = _storageService.user?.name ?? 'Kasir';
    final subtotal = tx.subtotal > 0
        ? tx.subtotal
        : tx.details.fold<double>(0.0, (sum, d) => sum + d.subtotal);
    final tax = tx.tax;
    final takeawayFee = tx.takeawayFee;
    final discount = tx.discount > 0
        ? tx.discount
        : max(0.0, subtotal + tax + takeawayFee - tx.total - tx.pointsDiscountAmount);

    String cleanPayMethod = tx.paymentMethod.replaceAll('(OFFLINE)', '').replaceAll('OFFLINE', '').trim();
    if (cleanPayMethod.isEmpty || cleanPayMethod == 'CASH' || cleanPayMethod == 'TUNAI') {
      cleanPayMethod = 'TUNAI';
    }

    return {
      'header': {
        'shop_name': shopName,
        'address': address,
        'phone': phone,
        'show_logo': false,
      },
      'invoice_number': tx.invoiceNumber,
      'date': '${tx.date} ${tx.time}',
      'cashier_name': cashierName,
      'order_type': tx.orderType.toUpperCase(),
      'table_number': tx.tableNumber,
      'customer_name': tx.customerName,
      'items': tx.details.map((d) => {
        'name': d.name,
        'quantity': d.quantity,
        'price': d.price,
        'subtotal': d.subtotal,
        'notes': d.notes,
        'addons': d.addons.map((a) => {'name': a.name, 'price': a.price}).toList(),
      }).toList(),
      'summary': {
        'subtotal': subtotal,
        'discount': discount,
        if (tx.pointsDiscountAmount > 0) 'points_discount': tx.pointsDiscountAmount,
        if (tx.pointsRedeemed > 0) 'points_redeemed': tx.pointsRedeemed,
        'tax': tax,
        if (takeawayFee > 0) 'takeaway_fee': takeawayFee,
        'total': tx.total,
        'payment_method': cleanPayMethod,
        'paid': tx.paid,
        'change': tx.change,
      },
      'footer': {
        'message': cafeSettings?.receiptFooter ?? 'Terima Kasih Atas Kunjungannya!',
        'wifi_name': cafeSettings?.wifiName,
        'wifi_password': cafeSettings?.wifiPassword,
      },
    };
  }

  /// Ambil riwayat transaksi hari ini kasir beserta live stats (Server + Offline)
  Future<void> fetchTodayTransactions({bool silent = false, bool resetPage = true}) async {
    if (resetPage) {
      currentPage = 1;
      hasMore.value = true;
    }
    if (!silent) isLoading.value = true;
    try {
      final offlineTxs = _buildOfflineTransactionsList();

      // Filter offline berdasarkan tab, metode pembayaran, dan search
      List<TransactionModel> filteredOffline = offlineTxs;
      if (selectedTab.value == 'cancelled') {
        filteredOffline = filteredOffline.where((t) => t.isCancelled).toList();
      } else if (selectedTab.value == 'pending') {
        filteredOffline = filteredOffline.where((t) => t.isPending).toList();
      } else if (selectedTab.value == 'completed') {
        filteredOffline = filteredOffline.where((t) => t.isCompleted).toList();
      }
      if (selectedPaymentMethod.value != 'all') {
        filteredOffline = filteredOffline.where((t) {
          return _matchesPaymentMethod(
            t.paymentMethod,
            selectedPaymentMethod.value,
            isPending: t.isPending,
          );
        }).toList();
      }
      if (searchQuery.value.trim().isNotEmpty) {
        final q = searchQuery.value.trim().toLowerCase();
        filteredOffline = filteredOffline.where((t) {
          final inv = t.invoiceNumber.toLowerCase();
          final table = (t.tableNumber ?? '').toLowerCase();
          final cust = (t.customerName ?? '').toLowerCase();
          return inv.contains(q) || table.contains(q) || cust.contains(q);
        }).toList();
      }

      if (_storageService.isOfflineToken) {
        var cachedServerTxs = _loadCachedServerTransactions();
        if (selectedPaymentMethod.value != 'all') {
          cachedServerTxs = cachedServerTxs.where((t) {
            return _matchesPaymentMethod(
              t.paymentMethod,
              selectedPaymentMethod.value,
              isPending: t.isPending,
            );
          }).toList();
        }
        final offlineInvoices = filteredOffline.map((t) => t.invoiceNumber.trim().toLowerCase()).toSet();
        final deduplicatedCached = cachedServerTxs.where((t) => !offlineInvoices.contains(t.invoiceNumber.trim().toLowerCase())).toList();
        transactions.assignAll([...filteredOffline, ...deduplicatedCached]);
        _computeOfflineStats(offlineTxs);
        hasMore.value = false;
        return;
      }

      final response = await _apiProvider.get(
        ApiConstants.todayTransactions,
        queryParameters: {
          if (searchQuery.value.trim().isNotEmpty) 'search': searchQuery.value.trim(),
          'status': selectedTab.value,
          if (selectedPaymentMethod.value != 'all' && selectedTab.value != 'pending')
            'payment_method': selectedPaymentMethod.value,
          'page': 1,
        },
      );

      if (response.data != null && response.data['success'] == true) {
        final data = response.data['data'];
        final List list = (data is Map && data['data'] != null) ? data['data'] : (data is List ? data : []);
        final serverTxs = list.map((e) => TransactionModel.fromJson(Map<String, dynamic>.from(e))).toList();

        // Cek status pagination apakah masih ada halaman selanjutnya
        if (data is Map) {
          final nextUrl = data['next_page_url'];
          final curPage = int.tryParse(data['current_page']?.toString() ?? '1') ?? 1;
          final lastPage = int.tryParse(data['last_page']?.toString() ?? '1') ?? 1;
          currentPage = curPage;
          hasMore.value = (nextUrl != null) || (curPage < lastPage);
        } else {
          hasMore.value = serverTxs.length >= 21;
        }

        // Filter client-side untuk menjamin filter metode pembayaran selalu akurat
        var processedServerTxs = serverTxs;
        if (selectedPaymentMethod.value != 'all') {
          processedServerTxs = processedServerTxs.where((t) {
            return _matchesPaymentMethod(
              t.paymentMethod,
              selectedPaymentMethod.value,
              isPending: t.isPending,
            );
          }).toList();
        }

        // Gabungkan: Transaksi offline di paling atas, deduplikasi jika ada nomor invoice yang sama
        final offlineInvoices = filteredOffline.map((t) => t.invoiceNumber.trim().toLowerCase()).toSet();
        final deduplicatedServer = processedServerTxs.where((t) => !offlineInvoices.contains(t.invoiceNumber.trim().toLowerCase())).toList();
        transactions.assignAll([...filteredOffline, ...deduplicatedServer]);

        // Simpan snapshot server agar saat offline transaksi hari ini tetap muncul
        // Hanya simpan saat tidak ada pencarian, semua metode dipilih, dan di tab 'completed' atau 'all'
        if (searchQuery.value.trim().isEmpty && selectedPaymentMethod.value == 'all' && (selectedTab.value == 'completed' || selectedTab.value == 'all')) {
          final List<Map<String, dynamic>> freshList = [];
          for (final item in list) {
            if (item is Map) {
              freshList.add(Map<String, dynamic>.from(item));
            }
          }
          freshList.sort((a, b) {
            final idA = int.tryParse(a['id']?.toString() ?? '0') ?? 0;
            final idB = int.tryParse(b['id']?.toString() ?? '0') ?? 0;
            return idB.compareTo(idA);
          });
          await _storageService.saveCachedTodayTransactions(freshList);
        }

        TransactionStatsModel? serverStats;
        if (response.data['stats'] != null) {
          final serverStatsRaw = Map<String, dynamic>.from(response.data['stats']);
          await _storageService.saveCachedTodayStats(serverStatsRaw);
          serverStats = TransactionStatsModel.fromJson(serverStatsRaw);
        }

        final paginatorTotal = (data is Map && data['total'] != null)
            ? int.tryParse(data['total'].toString())
            : null;

        stats.value = _computeFilteredStats(
          selectedPaymentMethod.value,
          offlineTxs,
          currentTxs: serverTxs,
          serverStats: serverStats,
          currentPaginatorTotal: paginatorTotal,
        );
      } else {
        final cachedServerTxs = _loadCachedServerTransactions();
        final offlineInvoices = filteredOffline.map((t) => t.invoiceNumber.trim().toLowerCase()).toSet();
        final deduplicatedCached = cachedServerTxs.where((t) => !offlineInvoices.contains(t.invoiceNumber.trim().toLowerCase())).toList();
        transactions.assignAll([...filteredOffline, ...deduplicatedCached]);
        _computeOfflineStats(offlineTxs);
        hasMore.value = false;
      }
    } catch (e) {
      final offlineTxs = _buildOfflineTransactionsList();
      List<TransactionModel> filteredOffline = offlineTxs;
      if (selectedTab.value == 'cancelled') {
        filteredOffline = filteredOffline.where((t) => t.isCancelled).toList();
      } else if (selectedTab.value == 'pending') {
        filteredOffline = filteredOffline.where((t) => t.isPending).toList();
      } else if (selectedTab.value == 'completed') {
        filteredOffline = filteredOffline.where((t) => t.isCompleted).toList();
      }
      if (searchQuery.value.trim().isNotEmpty) {
        final q = searchQuery.value.trim().toLowerCase();
        filteredOffline = filteredOffline.where((t) {
          final inv = t.invoiceNumber.toLowerCase();
          final table = (t.tableNumber ?? '').toLowerCase();
          final cust = (t.customerName ?? '').toLowerCase();
          return inv.contains(q) || table.contains(q) || cust.contains(q);
        }).toList();
      }

      final cachedServerTxs = _loadCachedServerTransactions();
      final offlineInvoices = filteredOffline.map((t) => t.invoiceNumber.trim().toLowerCase()).toSet();
      final deduplicatedCached = cachedServerTxs.where((t) => !offlineInvoices.contains(t.invoiceNumber.trim().toLowerCase())).toList();
      transactions.assignAll([...filteredOffline, ...deduplicatedCached]);
      _computeOfflineStats(offlineTxs);
      hasMore.value = false;
    } finally {
      if (!silent) isLoading.value = false;
    }
  }

  /// Muat transaksi halaman berikutnya secara lazy load (Infinite Scroll)
  Future<void> loadMoreTransactions() async {
    if (isLoading.value || isLoadingMore.value || !hasMore.value || _storageService.isOfflineToken) {
      return;
    }

    isLoadingMore.value = true;
    try {
      final nextPage = currentPage + 1;
      final response = await _apiProvider.get(
        ApiConstants.todayTransactions,
        queryParameters: {
          if (searchQuery.value.trim().isNotEmpty) 'search': searchQuery.value.trim(),
          'status': selectedTab.value,
          if (selectedPaymentMethod.value != 'all') 'payment_method': selectedPaymentMethod.value,
          'page': nextPage,
        },
      );

      if (response.data != null && response.data['success'] == true) {
        final data = response.data['data'];
        final List list = (data is Map && data['data'] != null) ? data['data'] : (data is List ? data : []);
        final newServerTxs = list.map((e) => TransactionModel.fromJson(Map<String, dynamic>.from(e))).toList();

        // Filter client-side untuk payment method
        var processedNewTxs = newServerTxs;
        if (selectedPaymentMethod.value != 'all') {
          processedNewTxs = processedNewTxs.where((t) {
            return _matchesPaymentMethod(
              t.paymentMethod,
              selectedPaymentMethod.value,
              isPending: t.isPending,
            );
          }).toList();
        }

        if (processedNewTxs.isEmpty) {
          hasMore.value = false;
        } else {
          // Deduplikasi agar transaksi tidak duplikat dengan yang sudah tampil
          final existingInvoices = transactions.map((t) => t.invoiceNumber.trim().toLowerCase()).toSet();
          final existingIds = transactions.where((t) => t.id > 0).map((t) => t.id).toSet();

          final uniqueNewTxs = processedNewTxs.where((t) {
            final invMatch = existingInvoices.contains(t.invoiceNumber.trim().toLowerCase());
            final idMatch = t.id > 0 && existingIds.contains(t.id);
            return !invMatch && !idMatch;
          }).toList();

          transactions.addAll(uniqueNewTxs);
          currentPage = nextPage;

          if (data is Map) {
            final nextUrl = data['next_page_url'];
            final curPage = int.tryParse(data['current_page']?.toString() ?? '$nextPage') ?? nextPage;
            final lastPage = int.tryParse(data['last_page']?.toString() ?? '$curPage') ?? curPage;
            hasMore.value = (nextUrl != null) || (curPage < lastPage);
          } else {
            hasMore.value = newServerTxs.length >= 21;
          }

          // Simpan kumulatif ke cache offline
          if (searchQuery.value.trim().isEmpty && selectedPaymentMethod.value == 'all' && uniqueNewTxs.isNotEmpty) {
            final existingCached = _storageService.getCachedTodayTransactions();
            final mapByInvoice = <String, Map<String, dynamic>>{};
            for (final item in existingCached) {
              final inv = (item['invoice_number'] ?? item['invoiceNumber'] ?? item['id'])?.toString();
              if (inv != null && inv.isNotEmpty) {
                mapByInvoice[inv.toLowerCase()] = item;
              }
            }
            for (final item in list) {
              if (item is Map) {
                final mapItem = Map<String, dynamic>.from(item);
                final inv = (mapItem['invoice_number'] ?? mapItem['invoiceNumber'] ?? mapItem['id'])?.toString();
                if (inv != null && inv.isNotEmpty) {
                  mapByInvoice[inv.toLowerCase()] = mapItem;
                }
              }
            }
            final mergedList = mapByInvoice.values.toList();
            mergedList.sort((a, b) {
              final idA = int.tryParse(a['id']?.toString() ?? '0') ?? 0;
              final idB = int.tryParse(b['id']?.toString() ?? '0') ?? 0;
              return idB.compareTo(idA);
            });
            await _storageService.saveCachedTodayTransactions(mergedList);
          }
        }
      } else {
        hasMore.value = false;
      }
    } catch (_) {
      // Pertahankan status agar user dapat mencoba scroll ulang jika sinyal kembali
    } finally {
      isLoadingMore.value = false;
    }
  }

  /// Ambil data struk dan cetak ulang / tampilkan preview (Offline & Online)
  /// Cetak ulang tiket terpisah Barista & Dapur (mendukung BT & LAN + auto-reconnect, Online & Offline)
  Future<void> printKitchenReceipt(int transactionId) async {
    if (!_printerService.hasKitchenOrBaristaPrinter) {
      AppSnackbar.warning(
        'Printer Belum Diatur',
        'Tambahkan & aktifkan printer Barista/Dapur di Pengaturan → Manajemen Printer.',
      );
      return;
    }

    final localTx = transactions.firstWhereOrNull((t) => t.id == transactionId);
    if (localTx == null) {
      AppSnackbar.warning('Gagal', 'Data transaksi tidak ditemukan.');
      return;
    }

    final posCtrl = Get.isRegistered<PosController>() ? Get.find<PosController>() : null;
    final shopName = (posCtrl?.cafeSettings.value.shopName.isNotEmpty == true)
        ? posCtrl!.cafeSettings.value.shopName
        : 'CEMARA SORE';

    final kitchenPayload = <String, dynamic>{
      'header': {'shop_name': shopName},
      'invoice_number': localTx.invoiceNumber,
      'date': '${localTx.date} ${localTx.time}'.trim(),
      'cashier_name': _storageService.user?.name ?? 'Kasir',
      'order_type': localTx.orderType.replaceAll('_', ' ').toUpperCase(),
      'table_number': localTx.tableNumber != null && localTx.tableNumber!.isNotEmpty
          ? 'Meja ${localTx.tableNumber}'
          : null,
      'customer_name': localTx.customerName,
      'items': localTx.details.map((item) {
        final matchedProduct = posCtrl?.products.firstWhereOrNull(
          (p) => p.name.toLowerCase() == item.name.toLowerCase(),
        );
        final matchedCat = matchedProduct != null
            ? posCtrl?.categories.firstWhereOrNull((c) => c.id == matchedProduct.categoryId)
            : null;
        final resolvedStation = (matchedProduct != null && matchedProduct.station.isNotEmpty)
            ? matchedProduct.station
            : (matchedCat?.station ?? '');
        return {
          'name': item.name,
          'category_name': matchedProduct?.categoryName ?? '',
          if (resolvedStation.isNotEmpty) 'station': resolvedStation,
          'quantity': item.quantity,
          'notes': item.notes ?? '',
          'addons': item.addons.map((a) => a.toJson()).toList(),
        };
      }).toList(),
    };

    final printed = await _printerService.printBaristaAndKitchenTickets(kitchenPayload);
    if (printed) {
      AppSnackbar.success('Tiket Dicetak', 'Tiket pesanan berhasil dikirim ke printer Barista/Dapur.');
    } else {
      await _printerService.printKitchenReceipt(kitchenPayload);
    }
  }

  Future<void> printOrPreviewReceipt(int transactionId) async {
    // 1. Jika transaksi offline (ID < 0) atau saat sedang mode offline
    if (transactionId < 0 || _storageService.isOfflineToken) {
      final localTx = transactions.firstWhereOrNull((t) => t.id == transactionId);
      if (localTx != null) {
        final payload = _buildOfflineReceiptPayload(localTx);
        if (_printerService.hasCustomerPrinter) {
          final ok = await _printerService.printReceipt(payload);
          if (ok) AppSnackbar.success('Cetak Struk', 'Struk transaksi dicetak.');
        } else {
          ReceiptViewDialog.show(payload);
        }
        return;
      }
    }

    // 2. Transaksi Online normal
    try {
      final response = await _apiProvider.get(ApiConstants.receiptData(transactionId));
      if (response.data != null && response.data['success'] == true) {
        final payload = response.data['data'];
        if (_printerService.hasCustomerPrinter) {
          await _printerService.printReceipt(payload);
        } else {
          ReceiptViewDialog.show(payload);
        }
      }
    } catch (e) {
      // Fallback ke data lokal jika API gagal
      final localTx = transactions.firstWhereOrNull((t) => t.id == transactionId);
      if (localTx != null) {
        final payload = _buildOfflineReceiptPayload(localTx);
        if (_printerService.hasCustomerPrinter) {
          final ok = await _printerService.printReceipt(payload);
          if (ok) AppSnackbar.success('Cetak Struk', 'Struk transaksi dicetak.');
        } else {
          ReceiptViewDialog.show(payload);
        }
      } else {
        AppSnackbar.danger('Gagal Cetak Ulang', ApiProvider.getErrorMessage(e));
      }
    }
  }

  /// Tampilkan Pratinjau Kertas Struk (Offline & Online)
  Future<void> previewReceipt(int transactionId) async {
    // 1. Jika transaksi offline (ID < 0) atau saat sedang mode offline
    if (transactionId < 0 || _storageService.isOfflineToken) {
      final localTx = transactions.firstWhereOrNull((t) => t.id == transactionId);
      if (localTx != null) {
        final payload = _buildOfflineReceiptPayload(localTx);
        ReceiptViewDialog.show(payload);
        return;
      }
    }

    // 2. Transaksi Online normal
    try {
      final response = await _apiProvider.get(ApiConstants.receiptData(transactionId));
      if (response.data != null && response.data['success'] == true) {
        final payload = response.data['data'];
        ReceiptViewDialog.show(payload);
      }
    } catch (e) {
      final localTx = transactions.firstWhereOrNull((t) => t.id == transactionId);
      if (localTx != null) {
        final payload = _buildOfflineReceiptPayload(localTx);
        ReceiptViewDialog.show(payload);
      } else {
        AppSnackbar.danger('Gagal Pratinjau Struk', ApiProvider.getErrorMessage(e));
      }
    }
  }

  /// Ganti Tab Status (Selesai, Open Bill, Dibatalkan, Semua)
  void changeTab(String tab) {
    if (selectedTab.value == tab) return;
    selectedTab.value = tab;
    fetchTodayTransactions();
  }

  /// Ganti Filter Metode Pembayaran (all, cash, qris, transfer)
  void changePaymentMethod(String method) {
    if (selectedPaymentMethod.value == method) return;
    selectedPaymentMethod.value = method;
    if (_storageService.isOfflineToken) {
      final offlineTxs = _buildOfflineTransactionsList();
      stats.value = _computeFilteredStats(method, offlineTxs);
    }
    fetchTodayTransactions();
  }

  /// Cari transaksi berdasarkan nama / meja / invoice dengan debounce 350ms
  void onSearch(String val) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 350), () {
      searchQuery.value = val;
      fetchTodayTransactions(silent: true);
    });
  }

  /// Bersihkan pencarian
  void clearSearch() {
    _searchDebounce?.cancel();
    searchController.clear();
    searchQuery.value = '';
    fetchTodayTransactions(silent: true);
  }

  void onSearchChanged(String query) => onSearch(query);
  void onStatusChanged(String status) => changeTab(status);

  /// Update metode pembayaran transaksi yang sudah selesai (completed)
  /// Mendukung transaksi Online normal maupun transaksi Offline lokal di antrean
  Future<bool> updatePaymentMethod({
    required int transactionId,
    required String newPaymentMethod,
    double? paid,
  }) async {
    final cleanMethod = newPaymentMethod.toLowerCase().trim();
    const validMethods = ['cash', 'qris', 'transfer', 'debit'];
    if (!validMethods.contains(cleanMethod)) {
      AppSnackbar.danger('Metode Tidak Valid', 'Pilihan metode pembayaran tidak dikenali sistem.');
      return false;
    }

    // 1. Cabang Transaksi Offline (ID < 0 atau tercatat di antrean offline lokal)
    final rawQueue = _storageService.getOfflineQueue();
    final offlineQueue = List<Map<String, dynamic>>.from(rawQueue);
    final localTx = transactions.firstWhereOrNull((t) => t.id == transactionId);

    int offlineIndex = -1;
    if (transactionId < 0) {
      final targetIndex = (-transactionId) - 1;
      if (targetIndex >= 0 && targetIndex < offlineQueue.length) {
        offlineIndex = targetIndex;
      }
    }
    if (offlineIndex == -1 && localTx != null) {
      offlineIndex = offlineQueue.indexWhere((q) => q['offline_id'] == localTx.invoiceNumber);
    }

    if (offlineIndex != -1) {
      try {
        isUpdatingPayment.value = true;
        final oldItem = Map<String, dynamic>.from(offlineQueue[offlineIndex]);
        final oldMethod = oldItem['payment_method']?.toString() ?? 'cash';
        final grandTotal = (oldItem['total'] as num?)?.toDouble() ?? localTx?.total ?? 0.0;
        final double finalPaid = (cleanMethod == 'cash') ? (paid ?? grandTotal) : grandTotal;

        // Update item di dalam antrean offline lokal
        oldItem['payment_method'] = cleanMethod;
        oldItem['paid'] = finalPaid;
        offlineQueue[offlineIndex] = oldItem;
        await _storageService.saveOfflineQueue(offlineQueue);

        // Sesuaikan omset & saldo laci kasir di ShiftController secara real-time
        if (Get.isRegistered<ShiftController>()) {
          try {
            final shiftCtrl = Get.find<ShiftController>();
            shiftCtrl.switchOfflineSalePaymentMethod(
              amount: grandTotal,
              oldPaymentMethod: oldMethod,
              newPaymentMethod: cleanMethod,
            );
          } catch (_) {}
        }

        AppSnackbar.success(
          'Metode Offline Diperbarui',
          'Metode pembayaran berhasil diubah menjadi ${cleanMethod.toUpperCase()} (Tersimpan Lokal).',
        );

        // Refresh daftar transaksi hari ini (agar tampilan riwayat lokal langsung berubah)
        await fetchTodayTransactions();
        return true;
      } catch (e) {
        AppSnackbar.danger('Gagal Ubah Metode Offline', e.toString());
        return false;
      } finally {
        isUpdatingPayment.value = false;
      }
    }

    // 2. Cabang Transaksi Online Normal (ID > 0)
    try {
      isUpdatingPayment.value = true;

      final Map<String, dynamic> body = {
        'payment_method': cleanMethod,
      };
      if (paid != null) {
        body['paid'] = paid;
      }

      final url = ApiConstants.updatePaymentMethod(transactionId);
      final response = await _apiProvider.post(url, data: body);

      if (response.data != null && response.data['success'] == true) {
        AppSnackbar.success(
          'Metode Diperbarui',
          response.data['message'] ?? 'Metode pembayaran berhasil diubah.',
        );

        // Jika response mengembalikan data shift terbaru, update ShiftController secara real-time
        if (response.data['shift'] != null && Get.isRegistered<ShiftController>()) {
          try {
            final shiftCtrl = Get.find<ShiftController>();
            shiftCtrl.currentShift.value = ShiftModel.fromJson(response.data['shift']);
          } catch (_) {}
        }

        // Refresh daftar transaksi hari ini
        await fetchTodayTransactions();
        return true;
      } else {
        AppSnackbar.danger(
          'Gagal Mengubah Metode',
          response.data?['message'] ?? 'Tidak dapat mengubah metode pembayaran.',
        );
        return false;
      }
    } catch (e) {
      AppSnackbar.danger(
        'Gagal Mengubah Metode',
        ApiProvider.getErrorMessage(e),
      );
      return false;
    } finally {
      isUpdatingPayment.value = false;
    }
  }
}
