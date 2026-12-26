import 'dart:convert';
import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/user_model.dart';
import '../models/printer_profile_model.dart';
import '../models/shift_model.dart';
import '../../core/constants/api_constants.dart';

class StorageService extends GetxService {
  late SharedPreferences _prefs;

  static const String _keyToken = 'auth_token';
  static const String _keyUser = 'auth_user';
  static const String _keyBaseUrl = 'base_url';
  static const String _keyActiveShift = 'active_shift';
  static const String _keyOfflineClosedShifts = 'offline_closed_shifts';
  static const String _keyOfflineQueue = 'offline_transactions_queue';
  static const String _keyPrinterMac = 'selected_printer_mac';
  static const String _keyPrinterName = 'selected_printer_name';
  static const String _keyKitchenPrinterMode = 'kitchen_printer_mode'; // 'same' | 'bluetooth' | 'lan'
  static const String _keyKitchenPrinterMac = 'kitchen_printer_mac';
  static const String _keyKitchenPrinterName = 'kitchen_printer_name';
  static const String _keyKitchenPrinterIp = 'kitchen_printer_ip';
  static const String _keyKitchenPrinterPort = 'kitchen_printer_port';
  static const String _keyPrinterProfiles = 'printer_profiles_v1';
  static const String _keyCustomSoundPath = 'custom_order_sound_path';
  static const String _keyCustomSoundName = 'custom_order_sound_name';
  static const String _keySelectedSoundPreset = 'selected_sound_preset';
  static const String _keyLastSyncTime = 'last_sync_timestamp';

  // Offline-First Caches
  static const String _keyBootstrapCache = 'pos_bootstrap_cache';
  static const String _keyBootstrapTimestamp = 'pos_bootstrap_timestamp';
  static const String _keyCachedCashiers = 'cached_cashiers_list';
  static const String _keyCashierPinHashes = 'cashier_pin_hashes';
  static const String _keyOfflineOpenBills = 'offline_open_bills_queue';
  static const String _keyCachedServerOpenBills = 'cached_server_open_bills';
  static const String _keyOfflineCompletedServerBillIds = 'offline_completed_server_bill_ids';
  static const String _keyCachedTodayTransactions = 'cached_today_transactions';
  static const String _keyCachedTodayStats = 'cached_today_stats';
  static const String _keyCachedTodayDate = 'cached_today_date';
  static const String _keyShowCupCapacity = 'pos_show_cup_capacity';
  static const String _keyLastSeenAppVersion = 'last_seen_app_version';
  static const String _keyOfflineSeqDate = 'offline_seq_date';
  static const String _keyOfflineSeqCounter = 'offline_seq_counter';

  Future<StorageService> init() async {
    _prefs = await SharedPreferences.getInstance();
    return this;
  }

  // --- App Version / Release Notes ---
  String? get lastSeenAppVersion => _prefs.getString(_keyLastSeenAppVersion);

  Future<void> saveLastSeenAppVersion(String version) async {
    await _prefs.setString(_keyLastSeenAppVersion, version);
  }

  /// Nomor urut transaksi offline harian yang persisten (901, 902, 903, ...)
  /// Tidak pernah reset ke 901 setelah antrean offline selesai disinkronkan.
  Future<int> nextOfflineSequence(String dayKey) async {
    final savedDate = _prefs.getString(_keyOfflineSeqDate);
    int next = 901;
    if (savedDate == dayKey) {
      next = (_prefs.getInt(_keyOfflineSeqCounter) ?? 900) + 1;
    }
    await _prefs.setString(_keyOfflineSeqDate, dayKey);
    await _prefs.setInt(_keyOfflineSeqCounter, next);
    return next;
  }

  /// Hapus hanya transaksi offline tertentu yang sudah dikonfirmasi tersinkronisasi oleh server
  /// (mencegah transaksi baru yang masuk saat sync sedang berjalan ikut terhapus).
  Future<void> removeOfflineTransactionsByIds(Set<String> syncedOfflineIds) async {
    if (syncedOfflineIds.isEmpty) return;
    final current = getOfflineQueue();
    final remaining = current.where((tx) {
      final id = tx['offline_id']?.toString() ?? '';
      return !syncedOfflineIds.contains(id);
    }).toList();
    if (remaining.isEmpty) {
      await _prefs.remove(_keyOfflineQueue);
    } else {
      await _prefs.setString(_keyOfflineQueue, jsonEncode(remaining));
    }
  }

  // --- Notification Sound Settings (Presets & Custom) ---
  String get selectedSoundPreset => _prefs.getString(_keySelectedSoundPreset) ?? 'bell_classic';

  Future<void> saveSelectedSoundPreset(String preset) async {
    await _prefs.setString(_keySelectedSoundPreset, preset);
  }

  String? get customSoundPath => _prefs.getString(_keyCustomSoundPath);
  String? get customSoundName => _prefs.getString(_keyCustomSoundName);

  Future<void> saveCustomSound(String path, String name) async {
    await _prefs.setString(_keyCustomSoundPath, path);
    await _prefs.setString(_keyCustomSoundName, name);
    await saveSelectedSoundPreset('custom');
  }

  Future<void> clearCustomSound() async {
    await _prefs.remove(_keyCustomSoundPath);
    await _prefs.remove(_keyCustomSoundName);
    await saveSelectedSoundPreset('bell_classic');
  }

  // --- POS Cup Capacity Display Preference ---
  bool get showCupCapacity => _prefs.getBool(_keyShowCupCapacity) ?? true;

  Future<void> saveShowCupCapacity(bool show) async {
    await _prefs.setBool(_keyShowCupCapacity, show);
  }

  // --- Base URL ---
  String get baseUrl => _prefs.getString(_keyBaseUrl) ?? ApiConstants.defaultBaseUrl;
  Future<void> setBaseUrl(String url) async {
    await _prefs.setString(_keyBaseUrl, url.trim());
  }

  // --- App Theme Mode (Light / Dark / System) ---
  static const String _keyThemeMode = 'app_theme_mode';

  ThemeMode get themeMode {
    final val = _prefs.getString(_keyThemeMode) ?? 'system';
    switch (val) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }

  Future<void> saveThemeMode(ThemeMode mode) async {
    final val = mode == ThemeMode.light
        ? 'light'
        : mode == ThemeMode.dark
            ? 'dark'
            : 'system';
    await _prefs.setString(_keyThemeMode, val);
  }

  // --- Auth Token & Business-Day Cutoff (05:00 WIB) ---
  static const String _keyLoginTimestamp = 'login_timestamp_iso';

  String? get token => _prefs.getString(_keyToken);
  bool get hasToken => token != null && token!.isNotEmpty;
  bool get isOfflineToken => token != null && token!.startsWith('offline_token_');

  Future<void> saveToken(String token) async {
    await _prefs.setString(_keyToken, token);
    await _prefs.setString(_keyLoginTimestamp, DateTime.now().toIso8601String());
  }

  /// Cek apakah sesi login sudah melewati batas hari operasional (default jam 05:00 pagi).
  /// Contoh: Login 22:00 → jam 01:30 masih hari yang sama (AMAN); jam 05:01 → hari baru (AUTO-LOGOUT).
  bool isSessionExpiredByCutoff({int cutoffHour = 5, DateTime? now}) {
    if (!hasToken) return false;
    final raw = _prefs.getString(_keyLoginTimestamp);
    if (raw == null || raw.isEmpty) {
      _prefs.setString(_keyLoginTimestamp, (now ?? DateTime.now()).toIso8601String());
      return false;
    }
    final loginAt = DateTime.tryParse(raw);
    if (loginAt == null) return false;
    final current = now ?? DateTime.now();
    final loginBiz = loginAt.subtract(Duration(hours: cutoffHour));
    final nowBiz = current.subtract(Duration(hours: cutoffHour));
    return loginBiz.year != nowBiz.year ||
        loginBiz.month != nowBiz.month ||
        loginBiz.day != nowBiz.day;
  }

  // --- Active Cashier PIN for Auto Re-Auth ---
  static const String _keyActivePin = 'active_cashier_pin';
  String? get activePin => _prefs.getString(_keyActivePin);

  Future<void> saveActivePin(String pin) async {
    await _prefs.setString(_keyActivePin, pin);
  }

  Future<void> clearAuth({bool keepActiveShift = true}) async {
    await _prefs.remove(_keyToken);
    await _prefs.remove(_keyUser);
    await _prefs.remove(_keyLoginTimestamp);
    if (!keepActiveShift) {
      await _prefs.remove(_keyActiveShift);
    }
    await _prefs.remove(_keyActivePin);
  }

  // --- User Profile ---
  UserModel? get user {
    final raw = _prefs.getString(_keyUser);
    if (raw == null) return null;
    try {
      return UserModel.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveUser(UserModel user) async {
    await _prefs.setString(_keyUser, jsonEncode(user.toJson()));
  }

  // --- Active Shift ---
  ShiftModel? get activeShift {
    final raw = _prefs.getString(_keyActiveShift);
    if (raw == null) return null;
    try {
      return ShiftModel.fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveActiveShift(ShiftModel? shift) async {
    if (shift == null) {
      await _prefs.remove(_keyActiveShift);
    } else {
      await _prefs.setString(_keyActiveShift, jsonEncode(shift.toJson()));
    }
  }

  // --- Offline Closed Shifts Queue ---
  List<Map<String, dynamic>> getOfflineClosedShifts() {
    final raw = _prefs.getString(_keyOfflineClosedShifts);
    if (raw == null) return [];
    try {
      final List decoded = jsonDecode(raw);
      return decoded.map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveOfflineClosedShifts(List<Map<String, dynamic>> shifts) async {
    await _prefs.setString(_keyOfflineClosedShifts, jsonEncode(shifts));
  }

  Future<void> addOfflineClosedShift(Map<String, dynamic> shift) async {
    final current = getOfflineClosedShifts();
    current.add(shift);
    await saveOfflineClosedShifts(current);
  }

  Future<void> removeOfflineClosedShift(int index) async {
    final current = getOfflineClosedShifts();
    if (index >= 0 && index < current.length) {
      current.removeAt(index);
      await saveOfflineClosedShifts(current);
    }
  }

  Future<void> clearOfflineClosedShifts() async {
    await _prefs.remove(_keyOfflineClosedShifts);
  }

  // --- Printer Setting ---
  String? get printerMac => _prefs.getString(_keyPrinterMac);
  String? get printerName => _prefs.getString(_keyPrinterName);

  Future<void> savePrinter(String mac, String name) async {
    await _prefs.setString(_keyPrinterMac, mac);
    await _prefs.setString(_keyPrinterName, name);
  }

  Future<void> clearPrinter() async {
    await _prefs.remove(_keyPrinterMac);
    await _prefs.remove(_keyPrinterName);
  }

  // --- Kitchen Printer Setting (Same / Separate Bluetooth / LAN TCP 9100) ---
  String get kitchenPrinterMode => _prefs.getString(_keyKitchenPrinterMode) ?? 'same';
  String? get kitchenPrinterMac => _prefs.getString(_keyKitchenPrinterMac);
  String? get kitchenPrinterName => _prefs.getString(_keyKitchenPrinterName);
  String get kitchenPrinterIp => _prefs.getString(_keyKitchenPrinterIp) ?? '';
  int get kitchenPrinterPort => _prefs.getInt(_keyKitchenPrinterPort) ?? 9100;

  Future<void> saveKitchenPrinterMode(String mode) async {
    await _prefs.setString(_keyKitchenPrinterMode, mode);
  }

  Future<void> saveKitchenBluetoothPrinter(String mac, String name) async {
    await _prefs.setString(_keyKitchenPrinterMac, mac);
    await _prefs.setString(_keyKitchenPrinterName, name);
  }

  Future<void> clearKitchenBluetoothPrinter() async {
    await _prefs.remove(_keyKitchenPrinterMac);
    await _prefs.remove(_keyKitchenPrinterName);
  }

  Future<void> saveKitchenLanPrinter(String ip, int port) async {
    await _prefs.setString(_keyKitchenPrinterIp, ip.trim());
    await _prefs.setInt(_keyKitchenPrinterPort, port);
  }

  // --- Multi-Printer Profiles (Scalable 1..N Printers: BT & LAN/WiFi) ---
  List<PrinterProfileModel> get printerProfiles {
    final raw = _prefs.getString(_keyPrinterProfiles);
    if (raw != null && raw.isNotEmpty) {
      return PrinterProfileModel.decodeList(raw);
    }

    // Auto-migrate sekali dari konfigurasi printer lama jika ada
    final migrated = <PrinterProfileModel>[];
    final legacyMac = printerMac;
    final legacyName = printerName;
    final kMode = kitchenPrinterMode;

    if (legacyMac != null && legacyMac.isNotEmpty) {
      migrated.add(
        PrinterProfileModel(
          id: 'migrated_cashier',
          name: 'Printer Kasir',
          connectionType: PrinterConnectionType.bluetooth,
          macAddress: legacyMac,
          deviceName: legacyName ?? 'Printer Kasir',
          printCustomer: true,
          printBarista: kMode == 'same',
          printKitchen: kMode == 'same',
        ),
      );
    }

    if (kMode == 'bluetooth' && (kitchenPrinterMac?.isNotEmpty ?? false)) {
      migrated.add(
        PrinterProfileModel(
          id: 'migrated_kitchen_bt',
          name: 'Printer Dapur',
          connectionType: PrinterConnectionType.bluetooth,
          macAddress: kitchenPrinterMac,
          deviceName: kitchenPrinterName ?? 'Printer Dapur',
          printCustomer: false,
          printBarista: true,
          printKitchen: true,
        ),
      );
    } else if (kMode == 'lan' && kitchenPrinterIp.isNotEmpty) {
      migrated.add(
        PrinterProfileModel(
          id: 'migrated_kitchen_lan',
          name: 'Printer Dapur (LAN)',
          connectionType: PrinterConnectionType.lan,
          ipAddress: kitchenPrinterIp,
          port: kitchenPrinterPort,
          printCustomer: false,
          printBarista: true,
          printKitchen: true,
        ),
      );
    }

    return migrated;
  }

  Future<void> savePrinterProfiles(List<PrinterProfileModel> profiles) async {
    await _prefs.setString(_keyPrinterProfiles, PrinterProfileModel.encodeList(profiles));
  }

  // --- Offline Transaction Queue ---
  List<Map<String, dynamic>> getOfflineQueue() {
    final raw = _prefs.getString(_keyOfflineQueue);
    if (raw == null) return [];
    try {
      final List decoded = jsonDecode(raw);
      return decoded.map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveOfflineQueue(List<Map<String, dynamic>> queue) async {
    await _prefs.setString(_keyOfflineQueue, jsonEncode(queue));
  }

  Future<void> addOfflineTransaction(Map<String, dynamic> tx) async {
    final current = getOfflineQueue();
    current.add(tx);
    await saveOfflineQueue(current);
  }

  Future<void> clearOfflineQueue() async {
    await _prefs.remove(_keyOfflineQueue);
  }

  // --- Last Synchronization Timestamp ---
  DateTime? get lastSyncTime {
    final raw = _prefs.getString(_keyLastSyncTime);
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }

  Future<void> saveLastSyncTime(DateTime time) async {
    await _prefs.setString(_keyLastSyncTime, time.toIso8601String());
  }

  // --- Offline Open Bills Storage ---
  List<Map<String, dynamic>> getOfflineOpenBills() {
    final raw = _prefs.getString(_keyOfflineOpenBills);
    if (raw == null) return [];
    try {
      final List decoded = jsonDecode(raw);
      final completedIds = getOfflineCompletedServerBillIds();
      return decoded
          .map((e) => Map<String, dynamic>.from(e))
          .where((e) {
            final id = int.tryParse(e['id']?.toString() ?? '0') ?? 0;
            return !completedIds.contains(id);
          })
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveOfflineOpenBills(List<Map<String, dynamic>> bills) async {
    await _prefs.setString(_keyOfflineOpenBills, jsonEncode(bills));
  }

  Future<void> saveOfflineOpenBill(Map<String, dynamic> bill) async {
    final current = getOfflineOpenBills();
    final billId = int.tryParse(bill['id']?.toString() ?? '0') ?? 0;
    final existingIndex = current.indexWhere((b) {
      final bId = int.tryParse(b['id']?.toString() ?? '0') ?? 0;
      return bId == billId;
    });
    if (existingIndex >= 0) {
      current[existingIndex] = bill;
    } else {
      current.add(bill);
    }
    await saveOfflineOpenBills(current);
  }

  Future<void> removeOfflineOpenBill(int id) async {
    final current = getOfflineOpenBills();
    current.removeWhere((b) {
      final bId = int.tryParse(b['id']?.toString() ?? '0') ?? 0;
      return bId == id;
    });
    await saveOfflineOpenBills(current);
  }

  /// Hapus open bill secara menyeluruh saat checkout selesai (baik offline maupun server snapshot)
  Future<void> removeOpenBillOnCheckout({
    int? billId,
    String? tableNumber,
    bool isOfflineCheckout = false,
  }) async {
    final cleanTable = tableNumber?.trim().toLowerCase();

    // 1. Hapus dari Offline Open Bills (berdasarkan ID atau nomor meja)
    final offlineBills = getOfflineOpenBills();
    offlineBills.removeWhere((b) {
      final bId = int.tryParse(b['id']?.toString() ?? '0') ?? 0;
      if (billId != null && billId != 0 && bId == billId) return true;
      if (cleanTable != null && cleanTable.isNotEmpty) {
        final bTable = (b['table_number'] ?? b['table'])?.toString().trim().toLowerCase();
        if (bTable == cleanTable) return true;
      }
      return false;
    });
    await saveOfflineOpenBills(offlineBills);

    // 2. Hapus dari Cached Server Open Bills (berdasarkan ID atau nomor meja)
    final cachedBills = getCachedServerOpenBills();
    cachedBills.removeWhere((b) {
      final bId = int.tryParse(b['id']?.toString() ?? '0') ?? 0;
      if (billId != null && billId != 0 && bId == billId) return true;
      if (cleanTable != null && cleanTable.isNotEmpty) {
        final bTable = (b['table_number'] ?? b['table'])?.toString().trim().toLowerCase();
        if (bTable == cleanTable) return true;
      }
      return false;
    });
    await saveCachedServerOpenBills(cachedBills);

    // 3. Hanya jika checkout diselesaikan saat offline, tambahkan ID ke completed list
    // agar snapshot server cache lokal tidak memunculkannya sebelum sync ke cloud
    if (isOfflineCheckout && billId != null && billId > 0) {
      await addOfflineCompletedServerBillId(billId);
    } else if (!isOfflineCheckout && billId != null && billId > 0) {
      // Jika checkout online berhasil, hapus ID dari completed list agar tidak memblokir query server
      await removeOfflineCompletedServerBillId(billId);
    }
  }

  Future<void> clearOfflineOpenBills() async {
    await _prefs.remove(_keyOfflineOpenBills);
  }

  // --- Cached Server Open Bills (Snapshot saat online) ---
  List<Map<String, dynamic>> getCachedServerOpenBills() {
    final raw = _prefs.getString(_keyCachedServerOpenBills);
    if (raw == null) return [];
    try {
      final List decoded = jsonDecode(raw);
      final completedIds = getOfflineCompletedServerBillIds();
      return decoded
          .map((e) => Map<String, dynamic>.from(e))
          .where((e) {
            final id = int.tryParse(e['id']?.toString() ?? '0') ?? 0;
            return !completedIds.contains(id);
          })
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveCachedServerOpenBills(List<Map<String, dynamic>> bills) async {
    await _prefs.setString(_keyCachedServerOpenBills, jsonEncode(bills));
  }

  Future<void> removeCachedServerOpenBill(int id) async {
    final current = getCachedServerOpenBills();
    current.removeWhere((b) {
      final bId = int.tryParse(b['id']?.toString() ?? '0') ?? 0;
      return bId == id;
    });
    await saveCachedServerOpenBills(current);
  }

  // --- Offline Completed / Cancelled Server Bill IDs Tracker ---
  List<int> getOfflineCompletedServerBillIds() {
    final raw = _prefs.getStringList(_keyOfflineCompletedServerBillIds);
    if (raw == null) return [];
    return raw.map((e) => int.tryParse(e) ?? 0).where((id) => id > 0).toList();
  }

  Future<void> addOfflineCompletedServerBillId(int id) async {
    if (id <= 0) return;
    final list = getOfflineCompletedServerBillIds();
    if (!list.contains(id)) {
      list.add(id);
      await _prefs.setStringList(
        _keyOfflineCompletedServerBillIds,
        list.map((e) => e.toString()).toList(),
      );
    }
  }

  Future<void> removeOfflineCompletedServerBillId(int id) async {
    final list = getOfflineCompletedServerBillIds();
    if (list.remove(id)) {
      await _prefs.setStringList(
        _keyOfflineCompletedServerBillIds,
        list.map((e) => e.toString()).toList(),
      );
    }
  }

  Future<void> clearOfflineCompletedServerBillIds() async {
    await _prefs.remove(_keyOfflineCompletedServerBillIds);
  }

  // --- Cached Today's Transactions (Snapshot saat online) ---
  List<Map<String, dynamic>> getCachedTodayTransactions() {
    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    final savedDate = _prefs.getString(_keyCachedTodayDate);

    // Jika tanggal yang tersimpan berbeda dengan hari ini (pergantian hari), bersihkan cache lama
    if (savedDate != null && savedDate != todayStr) {
      _prefs.remove(_keyCachedTodayTransactions);
      _prefs.remove(_keyCachedTodayStats);
      _prefs.remove(_keyCachedTodayDate);
      return [];
    }

    final raw = _prefs.getString(_keyCachedTodayTransactions);
    if (raw == null) return [];
    try {
      final List decoded = jsonDecode(raw);
      return decoded.map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveCachedTodayTransactions(List<Map<String, dynamic>> txs) async {
    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    await _prefs.setString(_keyCachedTodayDate, todayStr);
    await _prefs.setString(_keyCachedTodayTransactions, jsonEncode(txs));
  }

  Map<String, dynamic>? getCachedTodayStats() {
    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    final savedDate = _prefs.getString(_keyCachedTodayDate);
    if (savedDate != null && savedDate != todayStr) {
      _prefs.remove(_keyCachedTodayTransactions);
      _prefs.remove(_keyCachedTodayStats);
      _prefs.remove(_keyCachedTodayDate);
      return null;
    }

    final raw = _prefs.getString(_keyCachedTodayStats);
    if (raw == null) return null;
    try {
      return Map<String, dynamic>.from(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCachedTodayStats(Map<String, dynamic> stats) async {
    final todayStr = DateTime.now().toIso8601String().substring(0, 10);
    await _prefs.setString(_keyCachedTodayDate, todayStr);
    await _prefs.setString(_keyCachedTodayStats, jsonEncode(stats));
  }

  Future<void> clearCachedTodayTransactions() async {
    await _prefs.remove(_keyCachedTodayTransactions);
    await _prefs.remove(_keyCachedTodayStats);
    await _prefs.remove(_keyCachedTodayDate);
  }

  // --- SHA-256 Helper ---
  String hashPin(String pin) {
    final bytes = utf8.encode('cemara_sore_pos_salt_$pin');
    return sha256.convert(bytes).toString();
  }

  // --- Master Data (Bootstrap) Cache ---
  bool get hasBootstrapCache => _prefs.containsKey(_keyBootstrapCache);

  Map<String, dynamic>? getBootstrapCache() {
    final raw = _prefs.getString(_keyBootstrapCache);
    if (raw == null) return null;
    try {
      return jsonDecode(raw) as Map<String, dynamic>;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveBootstrapCache(Map<String, dynamic> data) async {
    await _prefs.setString(_keyBootstrapCache, jsonEncode(data));
    await _prefs.setString(_keyBootstrapTimestamp, DateTime.now().toIso8601String());
  }

  DateTime? get bootstrapCacheTime {
    final raw = _prefs.getString(_keyBootstrapTimestamp);
    if (raw == null) return null;
    return DateTime.tryParse(raw);
  }

  // --- Cashier List & Offline PIN Hashes ---
  Future<void> saveCachedCashiers(List<UserModel> cashiers) async {
    final list = cashiers.map((c) => c.toJson()).toList();
    await _prefs.setString(_keyCachedCashiers, jsonEncode(list));
  }

  List<UserModel> getCachedCashiers() {
    final raw = _prefs.getString(_keyCachedCashiers);
    if (raw == null) return [];
    try {
      final List decoded = jsonDecode(raw);
      return decoded.map((e) => UserModel.fromJson(e)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveCashierPinHash(int userId, String pin) async {
    final hash = hashPin(pin);
    final raw = _prefs.getString(_keyCashierPinHashes);
    Map<String, dynamic> map = {};
    if (raw != null) {
      try {
        map = jsonDecode(raw);
      } catch (_) {}
    }
    map[userId.toString()] = hash;
    await _prefs.setString(_keyCashierPinHashes, jsonEncode(map));
  }

  UserModel? verifyOfflinePin(String pin, int? selectedUserId) {
    final inputHash = hashPin(pin);
    final raw = _prefs.getString(_keyCashierPinHashes);
    if (raw == null) return null;

    try {
      final Map<String, dynamic> map = jsonDecode(raw);
      final cachedCashiers = getCachedCashiers();

      // 1. Jika kasir memilih avatar spesifik
      if (selectedUserId != null && selectedUserId > 0) {
        final expectedHash = map[selectedUserId.toString()];
        if (expectedHash == inputHash) {
          return cachedCashiers.firstWhereOrNull((c) => c.id == selectedUserId) ?? user;
        }
        return null;
      }

      // 2. Jika kasir langsung mengetik PIN tanpa pilih avatar
      for (final entry in map.entries) {
        if (entry.value == inputHash) {
          final userId = int.tryParse(entry.key) ?? 0;
          final matchedCashier = cachedCashiers.firstWhereOrNull((c) => c.id == userId);
          if (matchedCashier != null) return matchedCashier;
        }
      }

      // 3. Cek user yang sedang tersimpan di session
      if (user != null) {
        final expectedHash = map[user!.id.toString()];
        if (expectedHash == inputHash) {
          return user;
        }
      }
    } catch (_) {}

    return null;
  }
}
