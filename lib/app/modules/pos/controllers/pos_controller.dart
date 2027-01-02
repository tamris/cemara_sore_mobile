import 'dart:async';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'cart_controller.dart';
import '../../../data/models/addon_model.dart';
import '../../../data/models/category_model.dart';
import '../../../data/models/product_model.dart';
import '../../../data/models/cafe_settings_model.dart';
import '../../../data/models/shift_model.dart';
import '../../../data/providers/api_provider.dart';
import '../../../data/services/offline_sync_service.dart';
import '../../../data/services/storage_service.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/utils/app_snackbar.dart';
import '../../../core/widgets/release_notes_dialog.dart';
import '../../../routes/app_routes.dart';
import '../../shift/controllers/shift_controller.dart';

class PosController extends GetxController with WidgetsBindingObserver {
  final ApiProvider _apiProvider = Get.find<ApiProvider>();
  final StorageService _storageService = Get.find<StorageService>();

  final RxList<CategoryModel> categories = <CategoryModel>[].obs;
  final RxList<ProductModel> products = <ProductModel>[].obs;
  final RxList<AddonModel> allAddons = <AddonModel>[].obs;
  final RxList<String> occupiedTables = <String>[].obs;
  final RxInt activeOpenBillsCount = 0.obs;
  final Rx<CafeSettingsModel> cafeSettings = CafeSettingsModel().obs;
  final RxList<int> quickCashPresets = <int>[
    10000,
    20000,
    50000,
    100000,
    200000,
  ].obs;

  final RxInt selectedCategoryId = 0.obs; // 0 = Semua Kategori
  final RxString searchQuery = ''.obs;
  final RxBool hasSearchQuery = false.obs;
  final RxBool isLoading = false.obs;
  final RxBool showCupCapacity = true.obs;
  final TextEditingController searchController = TextEditingController();
  Timer? _searchDebounce;
  Timer? _autoSyncTimer;
  Timer? _connectivityTimer;
  bool _isHandlingAutoLogout = false;
  bool _isFetchingOpenBillsCount = false;

  Future<bool> _checkSessionCutoff() async {
    if (_isHandlingAutoLogout) return true;
    if (_storageService.isSessionExpiredByCutoff(cutoffHour: 5)) {
      _isHandlingAutoLogout = true;
      _autoSyncTimer?.cancel();
      await _storageService.clearAuth(keepActiveShift: false);
      AppSnackbar.info(
        'Sesi Berakhir (05:00)',
        'Hari operasional baru dimulai. Silakan login kembali dengan PIN kasir.',
      );
      Get.offAllNamed(AppRoutes.pinLogin);
      return true;
    }
    return false;
  }

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    showCupCapacity.value = _storageService.showCupCapacity;
    // 0. Cek auto-logout harian jam 05:00 pagi
    _checkSessionCutoff().then((expired) {
      if (expired) return;
      // 1. Muat cache lokal terlebih dahulu agar UI instan dan siap offline
      _loadCachedBootstrap();
      // 2. Ambil data terbaru dari backend (bootstrap sudah menyertakan open_bills_count & occupied_tables)
      fetchBootstrap();
      // 2B. Tampilkan popup Pembaruan Aplikasi 1x otomatis saat baru update ke versi terbaru
      _checkAndShowReleaseNotesIfUpdated();
      // 3. Silent background sync setiap 30 detik agar perubahan pajak/harga & cutoff 05:00 langsung sinkron
      _autoSyncTimer = Timer.periodic(const Duration(seconds: 30), (_) async {
        if (await _checkSessionCutoff()) return;
        fetchBootstrap(isSilent: true);
      });
      // 4. Heartbeat ringan setiap 12 detik agar transisi Online <-> Offline / Maintenance (artisan down/up) langsung terdeteksi tanpa perlu klik
      _connectivityTimer = Timer.periodic(const Duration(seconds: 12), (_) async {
        final wasOffline =
            !_apiProvider.isOnline.value || _storageService.isOfflineToken;
        final nowOnline = await _apiProvider.checkConnection();
        if (wasOffline && nowOnline) {
          fetchBootstrap(isSilent: true);
        }
      });
    });
  }

  void _checkAndShowReleaseNotesIfUpdated() {
    final lastSeen = _storageService.lastSeenAppVersion;
    if (lastSeen == AppConstants.appVersion) return;
    _storageService.saveLastSeenAppVersion(AppConstants.appVersion);
    Future.delayed(const Duration(milliseconds: 700), () {
      final ctx = Get.context;
      if (ctx != null && ctx.mounted && Get.isDialogOpen != true) {
        ReleaseNotesDialog.show(ctx, latestOnly: true);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkSessionCutoff().then((expired) {
        if (!expired) {
          fetchBootstrap(isSilent: true);
        }
      });
    }
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _autoSyncTimer?.cancel();
    _connectivityTimer?.cancel();
    _searchDebounce?.cancel();
    searchController.dispose();
    super.onClose();
  }

  /// Memuat data bootstrap dari penyimpanan lokal (Master Data Cache)
  void _loadCachedBootstrap() {
    final cachedData = _storageService.getBootstrapCache();
    if (cachedData != null) {
      _applyBootstrapData(cachedData);
    }
  }

  /// Terapkan payload data bootstrap ke state aplikasi
  void _applyBootstrapData(Map<String, dynamic> data) {
    // 1. Categories — Best Practice POS Kafe: Minuman dulu (Coffee -> Non-Coffee), lalu Snacks, lalu Main Course
    if (data['categories'] != null) {
      final List catList = data['categories'];
      final parsedCats = catList.map((e) => CategoryModel.fromJson(e)).toList();
      parsedCats.sort((a, b) {
        final prioDiff = _categorySortPriority(a.name).compareTo(_categorySortPriority(b.name));
        if (prioDiff != 0) return prioDiff;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
      categories.assignAll(parsedCats);
    }

    // 2. Products
    if (data['products'] != null) {
      final List prodList = data['products'];
      products.assignAll(
        prodList.map((e) => ProductModel.fromJson(e)).toList(),
      );
    }

    // 3. Addons
    if (data['addons'] != null) {
      final List addonList = data['addons'];
      allAddons.assignAll(
        addonList.map((e) => AddonModel.fromJson(e)).toList(),
      );
    }

    // 4. Occupied Tables & Open Bills Count
    if (data['occupied_tables'] != null) {
      final List tables = data['occupied_tables'];
      occupiedTables.assignAll(tables.map((e) => e.toString()).toList());
    }
    if (data['open_bills_count'] != null) {
      final count = (data['open_bills_count'] as num).toInt();
      updateOpenBillsCount(count);
    }

    // 5. Cafe Settings
    if (data['settings'] != null) {
      cafeSettings.value = CafeSettingsModel.fromJson(data['settings']);
      if (Get.isRegistered<CartController>()) {
        final s = cafeSettings.value;
        Get.find<CartController>().applyTaxSettings(
          enabled: s.taxEnabled,
          name: s.taxName,
          rate: s.taxRate,
          mode: s.taxMode,
          takeawayFee: s.takeawayFee,
        );
      }
    }

    // 6. Presets
    if (data['quick_cash_presets'] != null) {
      final List presets = data['quick_cash_presets'];
      quickCashPresets.assignAll(
        presets.map((e) => int.tryParse(e.toString()) ?? 0).toList(),
      );
    }
  }

  /// Ambil daftar add-ons yang tersedia untuk suatu produk menu.
  /// Memprioritaskan product.availableAddons dari server.
  /// Fallback cerdas: mencocokkan category_id produk ke allAddons jika cache offline
  /// berasal dari versi sebelumnya.
  List<AddonModel> getAddonsForProduct(ProductModel product) {
    if (product.availableAddons.isNotEmpty) {
      return product.availableAddons.where((a) => a.isActive).toList();
    }
    if (product.categoryId > 0 && allAddons.isNotEmpty) {
      return allAddons
          .where((a) => a.isActive && a.categoryIds.contains(product.categoryId))
          .toList();
    }
    return const [];
  }

  /// Ambil ulang data add-ons langsung dari endpoint dedicated
  Future<void> fetchAddons() async {
    try {
      final response = await _apiProvider.get(ApiConstants.addons);
      if (response.data != null && response.data['success'] == true) {
        final List list = response.data['data'];
        allAddons.assignAll(list.map((e) => AddonModel.fromJson(e)).toList());
      }
    } catch (_) {}
  }

  /// Ambil data lengkap POS (Kategori, Produk, Meja Terisi, Info Kafe, Shift)
  Future<void> fetchBootstrap({bool isSilent = false}) async {
    final bool hasExistingData = products.isNotEmpty;
    if (!hasExistingData && !isSilent) {
      isLoading.value = true;
    }

    try {
      // Jika kasir masuk dalam mode offline token, coba lakukan auto re-auth jika internet sudah aktif
      if (_storageService.isOfflineToken) {
        await _apiProvider.ensureAuthenticated();
      }

      // Jika masih offline token (internet belum ada), tetap gunakan data cache lokal
      if (_storageService.isOfflineToken) {
        return;
      }

      final response = await _apiProvider.get(ApiConstants.bootstrap);
      if (response.data != null && response.data['success'] == true) {
        final data = response.data['data'];

        // Terapkan data ke model
        _applyBootstrapData(data);

        // Simpan ke storage untuk master cache offline berikutnya
        await _storageService.saveBootstrapCache(data);

        // 6. Active Shift check
        if (Get.isRegistered<ShiftController>()) {
          final shiftCtrl = Get.find<ShiftController>();
          final closedShifts = _storageService.getOfflineClosedShifts();

          // GUARD KUNCI: Jika di perangkat kasir terdapat antrean shift yang sudah ditutup secara offline!
          if (closedShifts.isNotEmpty) {
            // Shift lokal sudah ditutup oleh kasir! Jangan pernah menghidupkan kembali shift server
            shiftCtrl.currentShift.value = null;
            shiftCtrl.hasActiveShift.value = false;
            await _storageService.saveActiveShift(null);

            // Karena sekarang kita sedang online (terbukti fetchBootstrap berhasil),
            // LANGSUNG sinkronkan penutupan shift dan transaksi offline ke server di background!
            if (Get.isRegistered<OfflineSyncService>()) {
              final syncService = Get.find<OfflineSyncService>();
              if (!syncService.isSyncing.value) {
                syncService.syncPendingTransactions(isSilent: true);
              }
            }
          } else if (data['active_shift'] != null) {
            var shift = ShiftModel.fromJson(data['active_shift']);
            final queue = _storageService.getOfflineQueue();
            if (queue.isNotEmpty) {
              // Jika server online dan ada antrean transaksi offline, picu sinkronisasi di background
              if (Get.isRegistered<OfflineSyncService>()) {
                final syncService = Get.find<OfflineSyncService>();
                if (!syncService.isSyncing.value) {
                  syncService.syncPendingTransactions(isSilent: true);
                }
              }

              double offCash = 0;
              double offQris = 0;
              double offTransfer = 0;
              double offTotal = 0;
              for (final q in queue) {
                final paid = (q['paid'] as num?)?.toDouble() ?? 0.0;
                final method = q['payment_method']?.toString().toLowerCase() ?? '';
                offTotal += paid;
                if (method.contains('cash') || method.contains('tunai')) {
                  offCash += paid;
                } else if (method.contains('qris')) {
                  offQris += paid;
                } else {
                  offTransfer += paid;
                }
              }
              shift = shift.copyWith(
                cashSales: shift.cashSales + offCash,
                qrisSales: shift.qrisSales + offQris,
                transferSales: shift.transferSales + offTransfer,
                totalSales: shift.totalSales + offTotal,
                totalTransactions: shift.totalTransactions + queue.length,
                expectedCash: shift.expectedCash + offCash,
                offlineTransactionsCount: queue.length,
                isOffline: false, // Server online terhubung
              );
            }
            shiftCtrl.currentShift.value = shift;
            shiftCtrl.hasActiveShift.value = true;
            await _storageService.saveActiveShift(shift);
          } else {
            // Cek jika kasir memiliki shift offline lokal yang belum disinkronkan
            final cached = _storageService.activeShift;
            if (cached != null && cached.id <= 0) {
              shiftCtrl.currentShift.value = cached;
              shiftCtrl.hasActiveShift.value = cached.isOpen;
            } else {
              shiftCtrl.currentShift.value = null;
              shiftCtrl.hasActiveShift.value = false;
              await _storageService.saveActiveShift(null);
            }
          }
        }
      }
    } catch (e) {
      if (ApiProvider.isNetworkError(e)) {
        _apiProvider.isOnline.value = false;
      }
      if (products.isEmpty) {
        AppSnackbar.danger('Koneksi POS', ApiProvider.getErrorMessage(e));
      }
    } finally {
      isLoading.value = false;
    }
  }

  /// Filter produk berdasarkan kategori dan kata kunci pencarian,
  /// dengan urutan: Produk Aktif (Ready) di atas, Produk Non-Aktif (Habis) di paling bawah
  List<ProductModel> get filteredProducts {
    final list = products.where((product) {
      // Filter kategori
      final matchCategory =
          (selectedCategoryId.value == 0) ||
          (product.categoryId == selectedCategoryId.value);
      if (!matchCategory) return false;

      // Filter query pencarian
      final query = searchQuery.value.trim().toLowerCase();
      if (query.isEmpty) return true;

      final nameMatch = product.name.toLowerCase().contains(query);
      final skuMatch = product.sku?.toLowerCase().contains(query) ?? false;
      final barcodeMatch =
          product.barcode?.toLowerCase().contains(query) ?? false;
      return nameMatch || skuMatch || barcodeMatch;
    }).toList();

    // Sort: Produk aktif (true) di atas, non-aktif (false) di bawah;
    // di dalam masing-masing grup diurutkan tetap A-Z agar posisi tombol tidak berubah-ubah (muscle memory kasir).
    list.sort((a, b) {
      if (a.isActive && !b.isActive) return -1;
      if (!a.isActive && b.isActive) return 1;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    return list;
  }

  /// Daftar kategori terurut otomatis (Coffee -> Non-Coffee/Tea -> Snacks -> Main Course/Food)
  List<CategoryModel> get sortedCategories {
    final list = List<CategoryModel>.from(categories);
    list.sort((a, b) {
      final prioDiff = _categorySortPriority(a.name).compareTo(_categorySortPriority(b.name));
      if (prioDiff != 0) return prioDiff;
      return a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });
    return list;
  }

  /// Prioritas urutan tab kategori kasir kafe: Coffee -> Non-Coffee/Tea -> Snacks -> Main Course/Food
  int _categorySortPriority(String name) {
    final lower = name.toLowerCase();
    if (lower.contains('non-coffee') || lower.contains('non coffee') || lower.contains('tea') || lower.contains('teh') || lower.contains('minuman') || lower.contains('drink')) {
      return 2;
    }
    if (lower.contains('espresso') || lower.contains('coffee') || lower.contains('kopi')) {
      return 1;
    }
    if (lower.contains('snack') || lower.contains('side') || lower.contains('pastry') || lower.contains('dessert') || lower.contains('cemilan') || lower.contains('bakery')) {
      return 3;
    }
    if (lower.contains('main') || lower.contains('food') || lower.contains('makanan') || lower.contains('rice') || lower.contains('nasi') || lower.contains('mie') || lower.contains('pasta')) {
      return 4;
    }
    return 5;
  }

  void selectCategory(int categoryId) {
    selectedCategoryId.value = categoryId;
  }

  void onSearchChanged(String query) {
    hasSearchQuery.value = query.isNotEmpty;
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 250), () {
      searchQuery.value = query;
    });
  }

  void clearSearch() {
    _searchDebounce?.cancel();
    searchController.clear();
    hasSearchQuery.value = false;
    searchQuery.value = '';
  }

  /// Toggle ketersediaan menu produk (Ready / Habis)
  Future<bool> toggleProductAvailability(ProductModel product) async {
    final newStatus = !product.isActive;

    // Optimistic update di UI
    final index = products.indexWhere((p) => p.id == product.id);
    if (index != -1) {
      products[index] = product.copyWith(isActive: newStatus);
    }

    try {
      final response = await _apiProvider.post(
        ApiConstants.toggleProductAvailability(product.id),
      );

      if (response.data != null && response.data['success'] == true) {
        final statusLabel = newStatus ? 'Tersedia di Kasir' : 'Habis / Non-Aktif';
        AppSnackbar.success(
          'Ketersediaan Menu',
          "Menu '${product.name}' kini diubah menjadi $statusLabel.",
        );
        return true;
      } else {
        // Rollback jika server error
        if (index != -1) {
          products[index] = product.copyWith(isActive: !newStatus);
        }
        AppSnackbar.danger(
          'Gagal Mengubah Status',
          response.data?['message'] ?? 'Terjadi kesalahan di server.',
        );
        return false;
      }
    } catch (e) {
      // Rollback jika jaringan error
      if (index != -1) {
        products[index] = product.copyWith(isActive: !newStatus);
      }
      AppSnackbar.danger('Gagal Mengubah Status', ApiProvider.getErrorMessage(e));
      return false;
    }
  }

  /// Tandai meja terisi secara instan di UI
  void markTableOccupied(String table, {bool refreshFromServer = true}) {
    if (table.isNotEmpty && !occupiedTables.contains(table)) {
      occupiedTables.add(table);
    }
    if (refreshFromServer) {
      fetchOpenBillsCount();
    }
  }

  /// Hapus meja dari daftar terisi secara instan di UI
  void freeTable(String table, {bool refreshFromServer = true}) {
    if (table.isNotEmpty) {
      occupiedTables.remove(table);
    }
    if (refreshFromServer) {
      fetchOpenBillsCount();
    }
  }


  /// Update nilai badge open bill secara hening (silent update)
  void updateOpenBillsCount(int newCount) {
    activeOpenBillsCount.value = newCount;
  }

  /// Ambil jumlah open bill aktif (Server + Offline Lokal) dengan guard anti-request ganda
  Future<void> fetchOpenBillsCount() async {
    if (_isFetchingOpenBillsCount) return;
    _isFetchingOpenBillsCount = true;
    try {
      await _fetchOpenBillsCountInternal();
    } finally {
      _isFetchingOpenBillsCount = false;
    }
  }

  Future<void> _fetchOpenBillsCountInternal() async {
    final completedIds = _storageService.getOfflineCompletedServerBillIds();
    final offlineBills = _storageService.getOfflineOpenBills()
        .where((e) {
          final id = int.tryParse(e['id']?.toString() ?? '0') ?? 0;
          return !completedIds.contains(id);
        })
        .toList();

    final offlineIds = offlineBills
        .map((e) => int.tryParse(e['id']?.toString() ?? '0') ?? 0)
        .toSet();

    final cachedServerBills = _storageService.getCachedServerOpenBills()
        .where((e) {
          final id = int.tryParse(e['id']?.toString() ?? '0') ?? 0;
          return !completedIds.contains(id) && !offlineIds.contains(id);
        })
        .toList();

    // Gabungan lokal (offline + snapshot server yang tersimpan tanpa duplikat)
    final allLocalBills = [...offlineBills, ...cachedServerBills];
    final localTables = allLocalBills
        .map((e) => e['table_number']?.toString())
        .where((t) => t != null && t.isNotEmpty)
        .cast<String>()
        .toSet();

    try {
      if (_storageService.isOfflineToken) {
        updateOpenBillsCount(allLocalBills.length);
        occupiedTables.assignAll(localTables.toList());
        return;
      }

      final response = await _apiProvider.get(
        ApiConstants.openBills,
        options: _apiProvider.fastPosOptions(),
      );
      if (response.data != null && response.data['success'] == true) {
        final List list = response.data['data'] ?? [];

        // Simpan snapshot server bills ke cache lokal
        final serverMaps = list.map((e) => Map<String, dynamic>.from(e)).toList();
        await _storageService.saveCachedServerOpenBills(serverMaps);

        // Ambil ID bill yang benar-benar sedang menunggu sync checkout di antrean offline
        final offlineQueue = _storageService.getOfflineQueue();
        final pendingOfflineBillIds = offlineQueue
            .map((q) => int.tryParse(q['open_bill_id']?.toString() ?? '0') ?? 0)
            .where((id) => id > 0)
            .toSet();

        // Filter out ID yang sudah diselesaikan offline atau sedang aktif di offline bills
        final activeServerList = serverMaps.where((e) {
          final id = int.tryParse(e['id']?.toString() ?? '0') ?? 0;
          final isPendingOfflineSync = pendingOfflineBillIds.contains(id);
          final isOfflineActive = offlineIds.contains(id);
          return !isPendingOfflineSync && !isOfflineActive;
        }).toList();

        final totalCount = activeServerList.length + offlineBills.length;
        updateOpenBillsCount(totalCount);

        // Update occupiedTables gabungan server + offline (tanpa duplikat)
        final serverTables = activeServerList
            .map((e) => e['table_number']?.toString())
            .where((t) => t != null && t.isNotEmpty)
            .cast<String>()
            .toSet();

        final offlineTables = offlineBills
            .map((e) => e['table_number']?.toString())
            .where((t) => t != null && t.isNotEmpty)
            .cast<String>()
            .toSet();

        occupiedTables.assignAll({...serverTables, ...offlineTables}.toList());
      } else {
        updateOpenBillsCount(allLocalBills.length);
        occupiedTables.assignAll(localTables.toList());
      }
    } catch (_) {
      // Fallback offline: gunakan data lokal gabungan (offline + cached server)
      updateOpenBillsCount(allLocalBills.length);
      occupiedTables.assignAll(localTables.toList());
    }
  }
}
