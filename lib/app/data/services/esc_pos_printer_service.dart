import 'package:flutter/material.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:image/image.dart' as img;
import 'package:print_bluetooth_thermal/print_bluetooth_thermal.dart';
import 'storage_service.dart';
import '../models/printer_profile_model.dart';
import '../../core/utils/app_snackbar.dart';
import '../../modules/pos/controllers/pos_controller.dart';

class EscPosPrinterService extends GetxService {
  final StorageService _storageService = Get.find<StorageService>();

  final RxBool isConnected = false.obs;
  final RxString connectedDeviceName = ''.obs;
  final RxString connectedMacAddress = ''.obs;
  final RxList<BluetoothInfo> availableDevices = <BluetoothInfo>[].obs;
  final RxBool isScanning = false.obs;
  final RxList<PrinterProfileModel> profiles = <PrinterProfileModel>[].obs;

  Timer? _autoReconnectTimer;
  bool _isAutoReconnecting = false;
  int _activeBtJobs = 0;
  Future<void> _btOperationChain = Future<void>.value();
  DateTime? _lastBtPrintAt;
  DateTime? _btDrainUntil;
  String? _cachedLogoUrl;
  List<int>? _cachedLogoEscPosBytes;

  bool get isBtBusy => _activeBtJobs > 0;

  /// True jika minimal ada 1 profil printer aktif (BT/LAN) atau socket BT sedang aktif
  bool get hasAnyActivePrinter =>
      isConnected.value || profiles.any((p) => p.isEnabled);

  /// True jika ada printer aktif untuk Struk Customer (BT/LAN) atau socket BT aktif
  bool get hasCustomerPrinter =>
      hasPrinterForRole(PrinterRole.customer) || isConnected.value;

  /// True jika ada printer aktif untuk Barista/Dapur/Captain (BT/LAN) atau socket BT aktif
  bool get hasKitchenOrBaristaPrinter =>
      hasPrinterForRole(PrinterRole.barista) ||
      hasPrinterForRole(PrinterRole.kitchen) ||
      hasPrinterForRole(PrinterRole.captain) ||
      isConnected.value;

  /// Antrean eksklusif (FIFO Async Mutex) untuk seluruh operasi Bluetooth
  /// agar tidak pernah terjadi tabrakan connect/disconnect/writeBytes bersamaan.
  Future<T> _enqueueBtOperation<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _activeBtJobs++;
    _btOperationChain = _btOperationChain.then((_) async {
      try {
        final result = await action();
        if (!completer.isCompleted) completer.complete(result);
      } catch (e, st) {
        if (!completer.isCompleted) completer.completeError(e, st);
      } finally {
        _activeBtJobs = (_activeBtJobs - 1).clamp(0, 9999);
      }
    });
    return completer.future;
  }

  /// Tunggu hingga buffer RFCOMM cetakan sebelumnya benar-benar terkirim habis sebelum putus/ganti printer
  Future<void> _waitForBtDrainIfNeeded() async {
    final until = _btDrainUntil;
    if (until == null) return;
    final remaining = until.difference(DateTime.now());
    if (remaining.inMilliseconds > 0) {
      await Future.delayed(remaining);
    }
    _btDrainUntil = null;
  }

  /// Kirim byte ESC/POS secara utuh dalam 1 paket writeBytes agar command binary
  /// raster logo (ESC * 33) & QR Code tidak pernah terpotong di tengah paket,
  /// lalu catat estimasi waktu kuras buffer RFCOMM sebelum boleh switch printer.
  Future<bool> _writeBluetoothChunked(List<int> bytes) async {
    final ok = await PrintBluetoothThermal.writeBytes(List<int>.from(bytes));
    if (ok) {
      final drainMs = (bytes.length ~/ 6).clamp(350, 1200);
      _btDrainUntil = DateTime.now().add(Duration(milliseconds: drainMs));
    }
    return ok;
  }

  Future<List<int>?> _loadShopLogoEscPosBytes(dynamic header) async {
    String? logoUrl;
    if (header is Map) {
      logoUrl = header['shop_logo_url']?.toString() ?? header['logo_url']?.toString();
    }
    if ((logoUrl == null || logoUrl.isEmpty) && Get.isRegistered<PosController>()) {
      logoUrl = Get.find<PosController>().cafeSettings.value.shopLogoUrl;
    }

    if (!kIsWeb && logoUrl != null && logoUrl.startsWith('http')) {
      if (_cachedLogoUrl == logoUrl && _cachedLogoEscPosBytes != null) {
        return _cachedLogoEscPosBytes;
      }
      try {
        final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
        try {
          final request = await client.getUrl(Uri.parse(logoUrl)).timeout(const Duration(seconds: 3));
          final response = await request.close().timeout(const Duration(seconds: 3));
          if (response.statusCode == 200) {
            final bytes = await consolidateHttpClientResponseBytes(response).timeout(const Duration(seconds: 3));
            final escBytes = convertImageToEscPosBitImage(bytes, maxWidth: 200);
            if (escBytes.isNotEmpty) {
              _cachedLogoUrl = logoUrl;
              _cachedLogoEscPosBytes = escBytes;
              return escBytes;
            }
          }
        } finally {
          client.close();
        }
      } catch (_) {
        // Fallback ke logo lokal jika offline atau gagal unduh
      }
    }

    try {
      final ByteData byteData = await rootBundle.load('assets/icons/cafe_logo.png');
      final escBytes = convertImageToEscPosBitImage(
        byteData.buffer.asUint8List(),
        maxWidth: 200,
      );
      return escBytes.isNotEmpty ? escBytes : null;
    } catch (_) {
      return null;
    }
  }

  @override
  void onInit() {
    super.onInit();
    profiles.assignAll(_storageService.printerProfiles);
    _checkInitialConnection();
    _startAutoReconnectWatcher();
    // Auto-connect lembut saat startup setelah UI siap (tanpa memaksa popup permission)
    Future.delayed(const Duration(milliseconds: 1800), () {
      _tryAutoReconnectPrimaryBt(silent: true);
    });
  }

  @override
  void onClose() {
    _autoReconnectTimer?.cancel();
    super.onClose();
  }

  /// Pantau & sambungkan otomatis printer Bluetooth utama saat printer baru dinyalakan
  void _startAutoReconnectWatcher() {
    _autoReconnectTimer?.cancel();
    _autoReconnectTimer = Timer.periodic(const Duration(seconds: 12), (_) {
      _tryAutoReconnectPrimaryBt();
    });
  }

  Future<void> _tryAutoReconnectPrimaryBt({bool silent = false}) async {
    if (kIsWeb || _isAutoReconnecting || isBtBusy || isScanning.value) return;

    // Jangan ganggu koneksi Bluetooth jika baru saja mencetak dalam 6 detik terakhir
    if (_lastBtPrintAt != null &&
        DateTime.now().difference(_lastBtPrintAt!).inSeconds < 6) {
      return;
    }

    // Cari profil Bluetooth aktif (prioritaskan printer Struk Customer)
    final btProfiles = profiles
        .where((p) =>
            p.isEnabled &&
            p.connectionType == PrinterConnectionType.bluetooth &&
            (p.macAddress?.isNotEmpty ?? false))
        .toList();
    if (btProfiles.isEmpty) return;

    // Jangan memicu popup permission dari background watcher; cek diam-diam jika di Android 12+
    if (!kIsWeb && Platform.isAndroid) {
      final hasPerm = await ensureBluetoothPermission(showFeedback: false);
      if (!hasPerm) return;
    }

    // Urutkan: printer Struk Customer di depan, diikuti printer BT aktif lainnya
    btProfiles.sort((a, b) => (b.printCustomer ? 1 : 0).compareTo(a.printCustomer ? 1 : 0));
    final primaryProfile = btProfiles.first;

    _isAutoReconnecting = true;
    try {
      await _enqueueBtOperation(() async {
        final liveConnected = await PrintBluetoothThermal.connectionStatus;
        if (liveConnected) {
          isConnected.value = true;
          // Jika sedang idle dan koneksi parkir di printer Dapur/Barista padahal ada printer Kasir utama,
          // kembalikan parkir ke printer Kasir utama agar transaksi berikutnya 0 ms switch delay.
          final currentMac = connectedMacAddress.value.toUpperCase();
          final primaryMac = primaryProfile.macAddress!.toUpperCase();
          if (primaryProfile.printCustomer &&
              currentMac.isNotEmpty &&
              currentMac != primaryMac) {
            await _waitForBtDrainIfNeeded();
            try {
              await PrintBluetoothThermal.disconnect;
            } catch (_) {}
            await Future.delayed(const Duration(milliseconds: 400));
            final parked = await PrintBluetoothThermal.connect(
              macPrinterAddress: primaryProfile.macAddress!,
            );
            if (parked) {
              isConnected.value = true;
              connectedMacAddress.value = primaryProfile.macAddress!;
              connectedDeviceName.value =
                  primaryProfile.deviceName ?? primaryProfile.name;
            }
          }
          return;
        }

        isConnected.value = false;
        for (final profile in btProfiles) {
          final targetMac = profile.macAddress!;
          final ok = await PrintBluetoothThermal.connect(macPrinterAddress: targetMac);
          if (ok) {
            isConnected.value = true;
            connectedMacAddress.value = targetMac;
            connectedDeviceName.value = profile.deviceName ?? profile.name;
            if (!silent) {
              AppSnackbar.success(
                'Printer Terhubung',
                '${profile.name} (${connectedDeviceName.value}) berhasil terhubung otomatis.',
              );
            }
            return;
          }
        }
      });
    } catch (_) {
      // Diamkan saat printer masih mati agar tidak spam error
    } finally {
      _isAutoReconnecting = false;
    }
  }

  Future<void> saveProfilesList(List<PrinterProfileModel> list) async {
    profiles.assignAll(list);
    await _storageService.savePrinterProfiles(list);
  }

  Future<void> addOrUpdateProfile(PrinterProfileModel profile) async {
    final idx = profiles.indexWhere((p) => p.id == profile.id);
    if (idx >= 0) {
      profiles[idx] = profile;
    } else {
      profiles.add(profile);
    }
    await _storageService.savePrinterProfiles(profiles.toList());

    // Jika baru menambahkan/mengaktifkan printer Bluetooth, langsung coba sambungkan otomatis di background
    if (profile.isEnabled && profile.connectionType == PrinterConnectionType.bluetooth) {
      Future<void>(() => _tryAutoReconnectPrimaryBt());
    }
  }

  Future<void> deleteProfile(String id) async {
    final removed = profiles.firstWhereOrNull((p) => p.id == id);
    profiles.removeWhere((p) => p.id == id);
    await _storageService.savePrinterProfiles(profiles.toList());

    // Jika printer yang dihapus sedang aktif terhubung di Bluetooth, langsung putuskan koneksinya
    if (removed != null &&
        removed.connectionType == PrinterConnectionType.bluetooth &&
        removed.macAddress != null &&
        connectedMacAddress.value.toUpperCase() == removed.macAddress!.toUpperCase()) {
      await disconnect();
    }

    // Jika semua profil printer sudah dihapus, bersihkan juga sisa config legacy agar tidak muncul lagi
    if (profiles.isEmpty) {
      await _storageService.clearPrinter();
      await _storageService.clearKitchenBluetoothPrinter();
      await _storageService.saveKitchenPrinterMode('same');
      if (isConnected.value) {
        await disconnect();
      }
    }
  }

  Future<void> toggleProfileEnabled(String id, bool enabled) async {
    final idx = profiles.indexWhere((p) => p.id == id);
    if (idx >= 0) {
      final target = profiles[idx];
      profiles[idx] = target.copyWith(isEnabled: enabled);
      await _storageService.savePrinterProfiles(profiles.toList());

      if (!enabled &&
          target.connectionType == PrinterConnectionType.bluetooth &&
          target.macAddress != null &&
          connectedMacAddress.value.toUpperCase() == target.macAddress!.toUpperCase()) {
        await disconnect(silent: true);
        Future<void>(() => _tryAutoReconnectPrimaryBt(silent: true));
      } else if (enabled && target.connectionType == PrinterConnectionType.bluetooth) {
        Future<void>(() => _tryAutoReconnectPrimaryBt(silent: true));
      }
    }
  }

  bool hasPrinterForRole(PrinterRole role) {
    return profiles.any((p) => p.handlesRole(role));
  }

  /// Kirim raw ESC/POS bytes ke satu profil printer spesifik (BT atau LAN/WiFi)
  Future<bool> sendBytesToProfile(
    PrinterProfileModel profile,
    List<int> bytes, {
    String label = 'Struk',
  }) async {
    if (profile.connectionType == PrinterConnectionType.lan) {
      if (kIsWeb) {
        AppSnackbar.warning(
          'Tidak Didukung di Web',
          'Cetak printer LAN/WiFi hanya tersedia di aplikasi Android/Desktop.',
        );
        return false;
      }
      final ip = (profile.ipAddress ?? '').trim();
      final port = profile.port;
      if (ip.isEmpty) {
        AppSnackbar.warning('IP Printer Kosong', 'Isi IP untuk ${profile.name}.');
        return false;
      }
      for (int attempt = 0; attempt < 2; attempt++) {
        Socket? socket;
        try {
          socket = await Socket.connect(
            ip,
            port,
            timeout: const Duration(seconds: 4),
          );
          socket.setOption(SocketOption.tcpNoDelay, true);
          socket.add(bytes);
          await socket.flush();
          await socket.close();
          return true;
        } catch (_) {
          try {
            socket?.destroy();
          } catch (_) {}
          if (attempt == 0) {
            await Future.delayed(const Duration(milliseconds: 300));
          }
        }
      }
      AppSnackbar.danger(
        'Gagal Cetak ke ${profile.name}',
        'Tidak dapat terhubung ke $ip:$port. Pastikan printer menyala & 1 jaringan WiFi.',
      );
      return false;
    }

    // Bluetooth: cek izin Android 12+ & masuk ke antrean eksklusif (FIFO Mutex)
    final targetMac = (profile.macAddress ?? '').trim();
    if (targetMac.isEmpty) {
      AppSnackbar.warning('Printer Belum Dipilih', 'Pilih perangkat Bluetooth untuk ${profile.name}.');
      return false;
    }

    final granted = await ensureBluetoothPermission();
    if (!granted) return false;

    return _enqueueBtOperation<bool>(() async {
      _lastBtPrintAt = DateTime.now();
      try {
        final liveConnected = await PrintBluetoothThermal.connectionStatus;
        if (!liveConnected) {
          isConnected.value = false;
        }

        final prevMac = connectedMacAddress.value;
        final prevName = connectedDeviceName.value;
        final needSwitch = !liveConnected || prevMac.toUpperCase() != targetMac.toUpperCase();

        if (needSwitch) {
          if (liveConnected) {
            await _waitForBtDrainIfNeeded();
          }
          try {
            await PrintBluetoothThermal.disconnect;
          } catch (_) {}
          await Future.delayed(const Duration(milliseconds: 400));

          bool connected = await PrintBluetoothThermal.connect(
            macPrinterAddress: targetMac,
          );
          if (!connected) {
            // Retry otomatis 1x setelah jeda (penting untuk seri RPP02N saat baru switch socket)
            await Future.delayed(const Duration(milliseconds: 650));
            connected = await PrintBluetoothThermal.connect(
              macPrinterAddress: targetMac,
            );
          }

          if (!connected) {
            isConnected.value = false;
            AppSnackbar.warning(
              'Printer ${profile.name} Tidak Aktif',
              'Transaksi tetap tersimpan. Nyalakan printer lalu cetak ulang bila perlu.',
            );
            // Pulihkan koneksi ke printer sebelumnya jika tadi sedang aktif
            if (liveConnected && prevMac.isNotEmpty && prevMac.toUpperCase() != targetMac.toUpperCase()) {
              await Future.delayed(const Duration(milliseconds: 450));
              final restored = await PrintBluetoothThermal.connect(macPrinterAddress: prevMac);
              if (restored) {
                isConnected.value = true;
                connectedMacAddress.value = prevMac;
                connectedDeviceName.value = prevName;
              }
            }
            return false;
          }

          isConnected.value = true;
          connectedMacAddress.value = targetMac;
          connectedDeviceName.value = profile.deviceName ?? profile.name;
          // Beri jeda stabilisasi singkat setelah RFCOMM baru tersambung sebelum kirim byte pertama
          await Future.delayed(const Duration(milliseconds: 120));
        }

        bool ok = await _writeBluetoothChunked(bytes);
        if (!ok) {
          // Recovery otomatis dari zombie/sleep socket (printer sempat standby sementara OS masih anggap connected)
          isConnected.value = false;
          try {
            await PrintBluetoothThermal.disconnect;
          } catch (_) {}
          await Future.delayed(const Duration(milliseconds: 450));
          final reconnected = await PrintBluetoothThermal.connect(
            macPrinterAddress: targetMac,
          );
          if (reconnected) {
            isConnected.value = true;
            connectedMacAddress.value = targetMac;
            connectedDeviceName.value = profile.deviceName ?? profile.name;
            await Future.delayed(const Duration(milliseconds: 120));
            ok = await _writeBluetoothChunked(bytes);
          }
        }

        _lastBtPrintAt = DateTime.now();
        if (!ok) {
          isConnected.value = false;
          AppSnackbar.warning(
            'Gagal Cetak ke ${profile.name}',
            'Koneksi printer terputus. Cetak ulang dari Riwayat setelah printer menyala.',
          );
        }
        return ok;
      } catch (e) {
        isConnected.value = false;
        AppSnackbar.danger('Gagal Cetak $label', e.toString());
        return false;
      }
    });
  }

  /// Routing otomatis ke semua printer aktif yang menangani role tertentu
  Future<bool> printToRole(
    PrinterRole role,
    List<int> bytes, {
    String label = 'Struk',
  }) async {
    final targets = profiles.where((p) => p.handlesRole(role)).toList();

    if (targets.isNotEmpty) {
      bool anySuccess = false;
      // Jalankan semua printer LAN secara paralel terlebih dahulu (instan!)
      final lanTargets = targets
          .where((p) => p.connectionType == PrinterConnectionType.lan)
          .toList();
      final btTargets = targets
          .where((p) => p.connectionType == PrinterConnectionType.bluetooth)
          .toList();

      if (lanTargets.isNotEmpty) {
        final results = await Future.wait(
          lanTargets.map((p) => sendBytesToProfile(p, bytes, label: label)),
        );
        if (results.any((ok) => ok)) anySuccess = true;
      }

      // Jalankan printer Bluetooth secara berurutan (auto-switch)
      for (final p in btTargets) {
        final ok = await sendBytesToProfile(p, bytes, label: label);
        if (ok) anySuccess = true;
      }
      return anySuccess;
    }

    // Tidak ada profil printer aktif untuk role ini
    AppSnackbar.warning(
      'Printer Belum Diatur',
      'Tambahkan & aktifkan printer di Pengaturan → Manajemen Printer.',
    );
    return false;
  }

  /// Tes cetak langsung ke satu profil printer tertentu
  Future<bool> printTestProfile(PrinterProfileModel profile) async {
    final StringBuffer buffer = StringBuffer();
    buffer.write(init);
    buffer.write(alignCenter);
    buffer.write('\x1bE\x01');
    buffer.write(doubleHeight);
    buffer.write('TES PRINTER\n');
    buffer.write(fontNormal);
    buffer.write(resetBold);
    buffer.write('Cemara Sore POS\n');
    buffer.write('--------------------------------\n');
    buffer.write(alignLeft);
    buffer.write('Nama   : ${profile.name}\n');
    buffer.write('Koneksi: ${profile.connectionType == PrinterConnectionType.lan ? "LAN/WiFi" : "Bluetooth"}\n');
    buffer.write('Tugas  : ${profile.roleLabels.isEmpty ? "-" : profile.roleLabels.join(", ")}\n');
    buffer.write('Status : Koneksi Berhasil!\n');
    buffer.write('--------------------------------\n\n\n');
    buffer.write(cutPaper);

    final bytes = List<int>.from(safeEncodeEscPos(buffer.toString()));
    return sendBytesToProfile(profile, bytes, label: 'Tes ${profile.name}');
  }

  Future<void> _checkInitialConnection() async {
    try {
      final bool status = await PrintBluetoothThermal.connectionStatus;
      isConnected.value = status;
      if (status) {
        final savedMac = (_storageService.printerMac ?? '').trim();
        final matchedProfile = profiles.firstWhereOrNull(
          (p) =>
              p.connectionType == PrinterConnectionType.bluetooth &&
              (p.macAddress?.isNotEmpty ?? false) &&
              (savedMac.isEmpty || p.macAddress!.toUpperCase() == savedMac.toUpperCase()),
        );
        if (matchedProfile != null) {
          connectedMacAddress.value = matchedProfile.macAddress!;
          connectedDeviceName.value = matchedProfile.deviceName ?? matchedProfile.name;
        } else {
          connectedDeviceName.value = _storageService.printerName ?? 'Bluetooth Printer';
          connectedMacAddress.value = savedMac;
        }
      }
    } catch (_) {
      isConnected.value = false;
    }
  }

  static const MethodChannel _permissionChannel =
      MethodChannel('com.cemarasore.pos/permissions');

  /// Meminta izin Perangkat Terdekat (Bluetooth Android 12+) secara native
  Future<bool> ensureBluetoothPermission({bool showFeedback = true}) async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      final status = await _permissionChannel.invokeMethod<String>(
        'requestBluetoothPermissions',
      );
      if (status == 'granted') return true;

      if (showFeedback) {
        if (status == 'permanently_denied') {
          Get.snackbar(
            'Izin Perangkat Terdekat Ditolak',
            'Aktifkan izin Perangkat Terdekat (Bluetooth) agar printer bisa ditemukan.',
            snackPosition: SnackPosition.TOP,
            duration: const Duration(seconds: 5),
            mainButton: TextButton(
              onPressed: () {
                _permissionChannel.invokeMethod('openAppSettings');
              },
              child: const Text(
                'Buka Pengaturan',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          );
        } else {
          AppSnackbar.warning(
            'Izin Bluetooth Diperlukan',
            'Izinkan akses Perangkat Terdekat agar kasir dapat memindai & terhubung ke printer.',
          );
        }
      }
      return false;
    } catch (_) {
      return true;
    }
  }

  /// Scan daftar printer Bluetooth yang telah ter-pairing
  Future<List<BluetoothInfo>> scanDevices() async {
    final granted = await ensureBluetoothPermission();
    if (!granted) return [];

    isScanning.value = true;
    try {
      return await _enqueueBtOperation<List<BluetoothInfo>>(() async {
        final List<BluetoothInfo> devices =
            await PrintBluetoothThermal.pairedBluetooths;
        availableDevices.assignAll(devices);
        return devices;
      });
    } catch (e) {
      AppSnackbar.danger(
        'Bluetooth Error',
        'Gagal memindai printer. Pastikan Bluetooth dan lokasi perangkat aktif.',
      );
      return [];
    } finally {
      isScanning.value = false;
    }
  }

  /// Hubungkan ke Printer Bluetooth berdasarkan MAC Address
  Future<bool> connect(String macAddress, String deviceName) async {
    final granted = await ensureBluetoothPermission();
    if (!granted) return false;

    return _enqueueBtOperation<bool>(() async {
      try {
        await _waitForBtDrainIfNeeded();
        // Pastikan socket Bluetooth lama bersih sebelum koneksi baru (mencegah gagal saat putus-sambung cepat)
        try {
          await PrintBluetoothThermal.disconnect;
        } catch (_) {}
        await Future.delayed(const Duration(milliseconds: 350));

        bool result = await PrintBluetoothThermal.connect(
          macPrinterAddress: macAddress,
        );
        if (!result) {
          // Retry otomatis 1x setelah jeda singkat (umum di printer RPP02N saat reconnect)
          await Future.delayed(const Duration(milliseconds: 650));
          result = await PrintBluetoothThermal.connect(
            macPrinterAddress: macAddress,
          );
        }
        if (result) {
          isConnected.value = true;
          connectedDeviceName.value = deviceName;
          connectedMacAddress.value = macAddress;
          await _storageService.savePrinter(macAddress, deviceName);
          AppSnackbar.success(
            'Printer Terhubung',
            '$deviceName siap digunakan untuk cetak struk.',
          );
          return true;
        } else {
          isConnected.value = false;
          AppSnackbar.danger(
            'Koneksi Gagal',
            'Tidak dapat terhubung ke $deviceName.',
          );
          return false;
        }
      } catch (e) {
        isConnected.value = false;
        AppSnackbar.danger(
          'Koneksi Error',
          'Gagal menghubungkan ke printer. Pastikan printer menyala dan dalam jangkauan.',
        );
        return false;
      }
    });
  }

  /// Putuskan koneksi printer
  Future<void> disconnect({bool silent = false}) async {
    await _enqueueBtOperation<void>(() async {
      try {
        await _waitForBtDrainIfNeeded();
        await PrintBluetoothThermal.disconnect;
        isConnected.value = false;
        connectedDeviceName.value = '';
        connectedMacAddress.value = '';
        await _storageService.clearPrinter();
        if (!silent) {
          AppSnackbar.info('Printer Terputus', 'Koneksi printer telah diputus.');
        }
      } catch (_) {}
    });
  }

  /// Format baris 32 kolom presisi untuk thermal printer 58mm (Font A Standard)
  static String line32(String left, String right, {int width = 32}) {
    left = left.trim();
    right = right.trim();
    final int leftLen = left.length;
    final int rightLen = right.length;

    if (leftLen + rightLen >= width) {
      final int maxLeft = width - rightLen - 1;
      if (maxLeft > 0) {
        left = left.substring(0, maxLeft);
      }
      return '$left $right';
    } else {
      final int spaces = width - leftLen - rightLen;
      return '$left${' ' * spaces}$right';
    }
  }

  /// Format angka ribuan (e.g. 25000 -> 25.000)
  static String formatNumber(num value) {
    final parts = value.toStringAsFixed(0);
    final buffer = StringBuffer();
    for (int i = 0; i < parts.length; i++) {
      if (i > 0 && (parts.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(parts[i]);
    }
    return buffer.toString();
  }

  /// Encode string teks dan kode ESC/POS ke bytes secara aman tanpa crash karakter unicode/non-latin1.
  /// Karakter khusus seperti bullet point (•), tanda petik lengkung, dan strip unicode diubah ke ASCII.
  /// Karakter non-latin1 lainnya (> 255) diganti menjadi spasi (0x20) agar printer thermal tidak error.
  static List<int> safeEncodeEscPos(String text) {
    final cleanText = text
        .replaceAll('•', '-')
        .replaceAll('–', '-')
        .replaceAll('—', '-')
        .replaceAll('“', '"')
        .replaceAll('”', '"')
        .replaceAll('‘', "'")
        .replaceAll('’', "'")
        .replaceAll('…', '...');

    final List<int> bytes = [];
    for (int i = 0; i < cleanText.length; i++) {
      final codeUnit = cleanText.codeUnitAt(i);
      if (codeUnit <= 255) {
        bytes.add(codeUnit);
      } else {
        bytes.add(0x20); // Ganti karakter unicode tinggi dengan spasi
      }
    }
    return bytes;
  }

  /// Konversi gambar menjadi ESC/POS Column Bit-Image (ESC * 33 - 24 Dot Double Density)
  /// Standar universal yang didukung oleh 100% printer thermal ESC/POS 58mm & 80mm
  static List<int> convertImageToEscPosBitImage(
    Uint8List imageBytes, {
    int maxWidth = 150,
    int maxHeight = 96,
  }) {
    try {
      final img.Image? decodedRaw = img.decodeImage(imageBytes);
      if (decodedRaw == null) return [];

      // Auto-trim ruang kosong pakai threshold persis sama dengan cetak (a > 80 & lum < 180)
      int minX = decodedRaw.width, minY = decodedRaw.height, maxX = -1, maxY = -1;
      for (int y = 0; y < decodedRaw.height; y++) {
        for (int x = 0; x < decodedRaw.width; x++) {
          final p = decodedRaw.getPixel(x, y);
          if (p.a > 80) {
            final lum = (0.299 * p.r + 0.587 * p.g + 0.114 * p.b);
            if (lum < 180) {
              if (x < minX) minX = x;
              if (x > maxX) maxX = x;
              if (y < minY) minY = y;
              if (y > maxY) maxY = y;
            }
          }
        }
      }
      final img.Image decoded = (maxX >= minX && maxY >= minY)
          ? img.copyCrop(
              decodedRaw,
              x: minX,
              y: minY,
              width: maxX - minX + 1,
              height: maxY - minY + 1,
            )
          : decodedRaw;

      int origWidth = decoded.width;
      int origHeight = decoded.height;
      if (origWidth <= 0 || origHeight <= 0) return [];

      // Skala proporsional pas di tengah (sweet spot ~150px / 19mm)
      double scaleW = maxWidth / origWidth;
      double scaleH = maxHeight / origHeight;
      double scale = scaleW < scaleH ? scaleW : scaleH;
      if (scale > 1.0) scale = 1.0;

      int targetWidth = (origWidth * scale).round();
      int targetHeight = (origHeight * scale).round();
      if (targetWidth <= 0 || targetHeight <= 0) return [];

      final img.Image resized = img.copyResize(
        decoded,
        width: targetWidth,
        height: targetHeight,
        interpolation: img.Interpolation.linear,
      );

      final List<int> bytes = [];

      // Align center: \x1ba\x01
      bytes.addAll([0x1B, 0x61, 0x01]);

      // Set line spacing to 24 dots (0.33mm * 24 dots): \x1b3\x18 (24)
      bytes.addAll([0x1B, 0x33, 24]);

      final int width = resized.width;
      final int height = resized.height;

      final int nL = width % 256;
      final int nH = width ~/ 256;

      // Loop through 24-dot vertical bands
      for (int y = 0; y < height; y += 24) {
        // ESC * 33 (24-dot double-density) nL nH
        bytes.addAll([0x1B, 0x2A, 33, nL, nH]);

        for (int x = 0; x < width; x++) {
          for (int k = 0; k < 3; k++) {
            int byteVal = 0;
            for (int bit = 0; bit < 8; bit++) {
              int currentY = y + (k * 8) + bit;
              int isBlack = 0;

              if (currentY < height) {
                final pixel = resized.getPixel(x, currentY);
                if (pixel.a > 80) {
                  double luminance =
                      (0.299 * pixel.r) + (0.587 * pixel.g) + (0.114 * pixel.b);
                  if (luminance < 180) {
                    isBlack = 1;
                  }
                }
              }
              byteVal = (byteVal << 1) | isBlack;
            }
            bytes.add(byteVal);
          }
        }
        // Rapatkan jarak baris di band terakhir agar teks nama cafe naik lebih dekat ke logo
        if (y + 24 >= height) {
          bytes.addAll([0x1B, 0x33, 4]);
        }
        // Line feed: \n
        bytes.add(0x0A);
      }

      // Reset line spacing to default (1/6 inch): \x1b2
      bytes.addAll([0x1B, 0x32]);
      // Reset alignment to center: \x1ba\x01
      bytes.addAll([0x1B, 0x61, 0x01]);

      return bytes;
    } catch (_) {
      return [];
    }
  }

  /// Generate stream binary Model 2 QR Code ESC/POS standar Epson universal (GS ( k)
  /// Didukung 100% oleh printer thermal Bluetooth / USB / LAN 58mm & 80mm
  static List<int> buildEscPosQrCode(String data, {int moduleSize = 5}) {
    if (data.isEmpty) return [];
    final List<int> bytes = [];
    final rawData = utf8.encode(data);
    final len = rawData.length + 3;

    // 0. Align center: ESC a 1
    bytes.addAll([0x1B, 0x61, 0x01]);

    // 1. Model 2 QR Code (Function 165: GS ( k pL pH cn fn n1 n2)
    bytes.addAll([0x1D, 0x28, 0x6B, 0x04, 0x00, 0x31, 0x41, 0x32, 0x00]);

    // 2. Module Size (Function 167: GS ( k pL pH cn fn n) - default 5 dots
    bytes.addAll([
      0x1D,
      0x28,
      0x6B,
      0x03,
      0x00,
      0x31,
      0x43,
      moduleSize.clamp(1, 16),
    ]);

    // 3. Error correction Level M (Function 169: GS ( k pL pH cn fn n) - Level M (\x31)
    bytes.addAll([0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x45, 0x31]);

    // 4. Store data into symbol storage area (Function 180: GS ( k pL pH cn fn m d1...dk)
    final pL = len % 256;
    final pH = len ~/ 256;
    bytes.addAll([0x1D, 0x28, 0x6B, pL, pH, 0x31, 0x50, 0x30, ...rawData]);

    // 5. Print the symbol data (Function 181: GS ( k pL pH cn fn m)
    bytes.addAll([0x1D, 0x28, 0x6B, 0x03, 0x00, 0x31, 0x51, 0x30]);

    // Line feed
    bytes.add(0x0A);

    return bytes;
  }

  /// Generate stream binary Barcode 1D (Code 128) ESC/POS
  static List<int> buildEscPosBarcode128(String data, {int height = 50}) {
    if (data.isEmpty) return [];
    final List<int> bytes = [];
    final rawData = utf8.encode(data);

    // Align Center
    bytes.addAll([0x1B, 0x61, 0x01]);
    // Set Barcode Height: GS h <n>
    bytes.addAll([0x1D, 0x68, height.clamp(1, 255)]);
    // Set Barcode Width: GS w 2
    bytes.addAll([0x1D, 0x77, 0x02]);
    // Set Text Position Below Barcode: GS H 2
    bytes.addAll([0x1D, 0x48, 0x02]);
    // Print Code 128 (Format B): GS k 73 <len> {B <data>
    bytes.addAll([0x1D, 0x6B, 73, rawData.length + 2, 0x7B, 0x42, ...rawData]);
    bytes.add(0x0A);

    return bytes;
  }

  // ESC/POS Commands
  static const String esc = '\x1b';
  static const String init = '\x1b@';
  static const String alignCenter = '\x1ba\x01';
  static const String alignLeft = '\x1ba\x00';
  static const String fontNormal = '\x1b!\x00';
  static const String doubleHeight = '\x1b!\x10';
  static const String resetBold = '\x1bE\x00\x1bG\x00';
  static const String cutPaper = '\n\n\n\n\x1d\x56\x00';
  // Perintah ESC/POS standar buka Cash Drawer (Pin 2 + Pin 5, durasi standar 50ms agar pasti terbuka)
  static const List<int> cashDrawerKickBytes = [
    0x1B, 0x70, 0x00, 0x19, 0x7D, // Pin 2: 50ms ON, 250ms OFF
    0x1B, 0x70, 0x01, 0x19, 0x7D, // Pin 5: 50ms ON, 250ms OFF
  ];

  /// Format tanggal & waktu ke susunan standar Indonesia (hari/bulan/tahun jam:menit)
  static String formatDateTimeDMY(String raw) {
    if (raw.isEmpty || raw == '-') return '-';
    try {
      final dt = DateTime.tryParse(raw);
      if (dt != null) {
        final day = dt.day.toString().padLeft(2, '0');
        final month = dt.month.toString().padLeft(2, '0');
        final year = dt.year.toString();
        final hour = dt.hour.toString().padLeft(2, '0');
        final min = dt.minute.toString().padLeft(2, '0');
        return '$day/$month/$year $hour:$min';
      }
    } catch (_) {}

    // Fallback parsing jika string sudah seperti '2026-09-03 14:50:00' atau '2026-09-03 14:50'
    try {
      final parts = raw.split(' ');
      if (parts.isNotEmpty && parts[0].contains('-')) {
        final dParts = parts[0].split('-');
        if (dParts.length == 3 && dParts[0].length == 4) {
          final dateFormatted =
              '${dParts[2].padLeft(2, '0')}/${dParts[1].padLeft(2, '0')}/${dParts[0]}';
          String timeFormatted = '';
          if (parts.length > 1) {
            final tParts = parts[1].split(':');
            if (tParts.length >= 2) {
              timeFormatted =
                  '${tParts[0].padLeft(2, '0')}:${tParts[1].padLeft(2, '0')}';
            } else {
              timeFormatted = parts[1];
            }
          }
          return timeFormatted.isNotEmpty
              ? '$dateFormatted $timeFormatted'
              : dateFormatted;
        }
      }
    } catch (_) {}

    return raw;
  }

  /// Generate ESC/POS byte data untuk Struk Transaksi Pelanggan (58mm / 32 kolom)
  /// Client-Side Native Generator (Offline-first, independen dari backend)
  Future<List<int>> generateCustomerReceiptBytes(
    Map<String, dynamic> payload, {
    bool preferLocal = true,
  }) async {
    final List items = payload['items'] ?? [];

    // Fallback jika tidak memaksa local dan payload hanya berupa rawbt_base64 tanpa rincian item
    if (!preferLocal || items.isEmpty) {
      if (payload['rawbt_base64'] != null &&
          payload['rawbt_base64'].toString().isNotEmpty) {
        try {
          final decoded = base64Decode(payload['rawbt_base64'].toString());
          if (decoded.isNotEmpty) return List<int>.from(decoded);
        } catch (_) {}
      }
    }

    final header = payload['header'] ?? {};
    final shopName = (header['shop_name'] ?? 'POS CAFE')
        .toString()
        .toUpperCase();
    final address = header['address']?.toString() ?? '';
    final phone = header['phone']?.toString() ?? '';

    final invoice = payload['invoice_number']?.toString() ?? '-';
    final rawDate = payload['date']?.toString() ?? '-';
    final date = formatDateTimeDMY(rawDate);
    final cashier = payload['cashier_name']?.toString() ?? 'Staff';
    final orderType =
        payload['order_type']?.toString().toUpperCase() ?? 'DINE IN';
    final tableNumber = payload['table_number']?.toString();
    final customerName = payload['customer_name']?.toString();

    final summary = payload['summary'] ?? {};
    final double subtotal = (summary['subtotal'] != null)
        ? double.tryParse(summary['subtotal'].toString()) ?? 0
        : 0;
    final double discount = (summary['discount'] != null)
        ? double.tryParse(summary['discount'].toString()) ?? 0
        : 0;
    final String? voucherCode = summary['voucher_code']?.toString();
    final String? voucherLabel = summary['voucher_label']?.toString();
    final double pointsDiscount = (summary['points_discount'] != null)
        ? double.tryParse(summary['points_discount'].toString()) ?? 0
        : (summary['points_discount_amount'] != null)
        ? double.tryParse(summary['points_discount_amount'].toString()) ?? 0
        : 0;
    final int pointsRedeemed = (summary['points_redeemed'] != null)
        ? int.tryParse(summary['points_redeemed'].toString()) ?? 0
        : 0;
    final double tax = (summary['tax'] != null)
        ? double.tryParse(summary['tax'].toString()) ?? 0
        : 0;
    final double takeawayFee = (summary['takeaway_fee'] != null)
        ? double.tryParse(summary['takeaway_fee'].toString()) ?? 0
        : 0;
    final double total = (summary['total'] != null)
        ? double.tryParse(summary['total'].toString()) ?? 0
        : 0;
    final String paymentMethod =
        summary['payment_method']?.toString().toUpperCase() ?? 'CASH';
    final double paid = (summary['paid'] != null)
        ? double.tryParse(summary['paid'].toString()) ?? 0
        : 0;
    final double change = (summary['change'] != null)
        ? double.tryParse(summary['change'].toString()) ?? 0
        : 0;
    final String status =
        payload['status']?.toString().toLowerCase() ?? 'completed';

    final footer = payload['footer'] ?? {};
    final footerMsg =
        footer['message']?.toString() ?? 'Terima kasih atas kunjungannya!';
    final wifiName = footer['wifi_name']?.toString();
    final wifiPass = footer['wifi_password']?.toString();

    final List<int> outBytes = [];

    // Inisialisasi awal & bersihkan sisa tebal dari print sebelumnya
    outBytes.addAll(safeEncodeEscPos(init + resetBold + fontNormal));

    // 0. LOGO CAFE ESC/POS (JIKA ADA)
    final bool showLogo = header['show_logo'] != false && header['show_logo_receipt'] != false;
    bool hasLogo = false;
    if (showLogo && header['logo_raster'] != null && header['logo_raster'] is List<int>) {
      outBytes.addAll(header['logo_raster'] as List<int>);
      outBytes.addAll(safeEncodeEscPos(resetBold + fontNormal));
      hasLogo = true;
    } else if (showLogo) {
      // Sinkronkan logo dari Admin Web (di-cache agar 0 ms pada cetak berikutnya),
      // fallback otomatis ke logo lokal jika offline / gagal unduh.
      final logoBytes = await _loadShopLogoEscPosBytes(header);
      if (logoBytes != null && logoBytes.isNotEmpty) {
        outBytes.addAll(logoBytes);
        outBytes.addAll(safeEncodeEscPos(resetBold + fontNormal));
        hasLogo = true;
      }
    }

    final buffer = StringBuffer();

    // 1. HEADER TOKO (CENTER & REGULAR CLEAN)
    buffer.write(alignCenter);
    if (hasLogo) {
      buffer.write(
        '\x1b\x4a\x0a',
      ); // Micro-feed tipis (10 dots ~1.2mm) agar pas dan tidak terlalu renggang
    }
    buffer.write('$shopName\n');
    if (address.isNotEmpty) {
      // Word-wrap alamat pada 32 karakter agar kata tidak terpotong di tengah (misal: B/rebes)
      final words = address.split(RegExp(r'\s+'));
      final lines = <String>[];
      String current = '';
      for (final word in words) {
        if (current.isEmpty) {
          current = word;
        } else if (current.length + 1 + word.length <= 32) {
          current = '$current $word';
        } else {
          lines.add(current);
          current = word;
        }
      }
      if (current.isNotEmpty) lines.add(current);
      for (final l in lines) {
        buffer.write('$l\n');
      }
    }
    if (phone.isNotEmpty) {
      buffer.write('Telp: $phone\n');
    }
    buffer.write('--------------------------------\n');

    // 2. METADATA TRANSAKSI (LEFT)
    String orderNumber = payload['order_number']?.toString().trim() ?? '';
    if (orderNumber.isEmpty && invoice.contains('-')) {
      final lastPart = invoice.split('-').last.trim();
      if (RegExp(r'^\d+$').hasMatch(lastPart)) {
        orderNumber = '#${lastPart.padLeft(3, '0')}';
      } else if (RegExp(r'^[A-Za-z0-9]{2,6}$').hasMatch(lastPart)) {
        orderNumber = '#${lastPart.toUpperCase()}';
      }
    } else if (orderNumber.isNotEmpty && !orderNumber.startsWith('#')) {
      orderNumber = '#$orderNumber';
    }
    if (orderNumber.isNotEmpty) {
      buffer.write(alignCenter);
      buffer.write('NO. ORDER\n');
      // \x1b!\x38 = Double Width + Double Height + Bold (lebar & tegas seperti preview)
      buffer.write('\x1b!\x28$orderNumber$fontNormal$resetBold\n');
      buffer.write('--------------------------------\n');
    }
    buffer.write(alignLeft);
    buffer.write('${line32("No. Nota", invoice)}\n');
    buffer.write('${line32("Waktu", date)}\n');
    buffer.write('${line32("Kasir", cashier)}\n');

    if ((tableNumber != null && tableNumber.isNotEmpty) ||
        (customerName != null && customerName.isNotEmpty)) {
      String orderTypeStr = orderType;
      if (orderType.contains('DINE')) {
        orderTypeStr =
            'DINE IN${tableNumber != null && tableNumber.isNotEmpty ? " ($tableNumber)" : ""}';
      } else if (orderType.contains('TAKE')) {
        orderTypeStr = 'TAKE AWAY';
      } else if (orderType.contains('DELIVERY')) {
        orderTypeStr = 'DELIVERY';
      }
      buffer.write('${line32("Pesanan", orderTypeStr)}\n');

      if (customerName != null && customerName.isNotEmpty) {
        buffer.write('${line32("Pelanggan", customerName)}\n');
      }
    }
    buffer.write('--------------------------------\n');

    // 3. DAFTAR ITEM PESANAN (TIDAK BOLD, FORMAT PERSIS BACKEND)
    for (var item in items) {
      String name = '';
      if (item is Map) {
        name =
            item['name']?.toString() ??
            item['product_name']?.toString() ??
            (item['product'] is Map
                ? item['product']['name']?.toString()
                : null) ??
            item['title']?.toString() ??
            '';
        if (name.isEmpty || name == 'Item' || name == 'Menu') {
          final pId =
              int.tryParse(
                (item['product_id'] ?? item['id'] ?? '0').toString(),
              ) ??
              0;
          if (pId > 0 && Get.isRegistered<PosController>()) {
            final found = Get.find<PosController>().products.firstWhereOrNull(
              (p) => p.id == pId,
            );
            if (found != null && found.name.isNotEmpty) {
              name = found.name;
            }
          }
        }
      }
      if (name.isEmpty) name = 'Item';

      final int qty = (item is Map && item['quantity'] != null)
          ? (item['quantity'] is int
                ? item['quantity']
                : int.tryParse(item['quantity'].toString()) ?? 1)
          : 1;
      final double price = (item is Map && item['price'] != null)
          ? double.tryParse(item['price'].toString()) ?? 0
          : 0;
      final double itemSub = (item is Map && item['subtotal'] != null)
          ? double.tryParse(item['subtotal'].toString()) ?? (price * qty)
          : (price * qty);
      final notes = (item is Map) ? item['notes']?.toString() : null;

      buffer.write('$name\n');
      final qtyPrice = '$qty x ${formatNumber(price)}';
      final subStr = formatNumber(itemSub);
      buffer.write('${line32(qtyPrice, subStr)}\n');

      // Add-ons / Toppings (format persis receipt backend: '  + Extra Shot (4.000)')
      final dynamic rawItemAddons = (item is Map)
          ? (item['addons'] ?? item['order_item_addons'] ?? item['item_addons'])
          : null;
      if (rawItemAddons != null && rawItemAddons is List) {
        for (var addon in rawItemAddons) {
          final aName =
              (addon is Map
                  ? (addon['name'] ??
                            addon['addon_name'] ??
                            (addon['addon'] is Map
                                ? addon['addon']['name']
                                : null))
                        ?.toString()
                  : addon.toString()) ??
              '';
          final aPrice =
              (addon is Map &&
                  (addon['price'] ??
                          addon['addon_price'] ??
                          addon['unit_price'] ??
                          (addon['addon'] is Map
                              ? addon['addon']['price']
                              : null)) !=
                      null)
              ? double.tryParse(
                      (addon['price'] ??
                              addon['addon_price'] ??
                              addon['unit_price'] ??
                              (addon['addon'] is Map
                                  ? addon['addon']['price']
                                  : null))
                          .toString(),
                    ) ??
                    0
              : 0;
          if (aName.isNotEmpty) {
            final addonLine = (aPrice > 0)
                ? '  + $aName (${formatNumber(aPrice)})'
                : '  + $aName';
            buffer.write('$addonLine\n');
          }
        }
      }

      if (notes != null && notes.trim().isNotEmpty) {
        buffer.write(' * $notes\n');
      }
    }
    buffer.write('--------------------------------\n');

    // 4. SUB TOTAL & DISKON & PAJAK
    buffer.write('${line32("Subtotal", formatNumber(subtotal))}\n');

    if (discount > 0) {
      final double discNominal = (discount <= 100 && (voucherCode == null || voucherCode.isEmpty))
          ? (subtotal * discount / 100)
          : discount;
      final String discLabel = (voucherCode != null && voucherCode.isNotEmpty)
          ? (voucherLabel?.isNotEmpty == true ? voucherLabel! : 'Voucher')
          : 'Diskon${discount <= 100 ? " (${discount.toInt()}%)" : ""}';
      buffer.write('${line32(discLabel, "-${formatNumber(discNominal)}")}\n');
    }

    if (pointsDiscount > 0) {
      final String ptLabel = pointsRedeemed > 0
          ? "Tukar Poin ($pointsRedeemed pt)"
          : "Tukar Poin";
      buffer.write('${line32(ptLabel, "-${formatNumber(pointsDiscount)}")}\n');
    }

    if (tax > 0) {
      final double taxNominal = (tax <= 100) ? (subtotal * tax / 100) : tax;
      final String taxLabel = 'Pajak${tax <= 100 ? " (${tax.toInt()}%)" : ""}';
      buffer.write('${line32(taxLabel, "+${formatNumber(taxNominal)}")}\n');
    }

    if (takeawayFee > 0) {
      buffer.write('${line32("Biaya Take Away", "+${formatNumber(takeawayFee)}")}\n');
    }

    // 5. GRAND TOTAL (DOUBLE HEIGHT, BUKAN BOLD)
    buffer.write('--------------------------------\n');
    buffer.write(doubleHeight);
    buffer.write('${line32("TOTAL", "Rp ${formatNumber(total)}")}\n');
    buffer.write(fontNormal);
    buffer.write('--------------------------------\n');

    // 6. PEMBAYARAN & KEMBALIAN
    if (status == 'pending') {
      buffer.write(alignCenter);
      buffer.write('*** TAGIHAN SEMENTARA ***\n');
      buffer.write('(BELUM LUNAS / OPEN BILL)\n');
      buffer.write(alignLeft);
    } else {
      String payMethod = paymentMethod
          .replaceAll('(OFFLINE)', '')
          .replaceAll('OFFLINE', '')
          .trim();
      if (payMethod.isEmpty || payMethod == 'CASH' || payMethod == 'TUNAI') {
        payMethod = 'TUNAI';
      } else if (payMethod == 'QRIS') {
        payMethod = 'QRIS';
      } else if (payMethod == 'TRANSFER') {
        payMethod = 'TRANSFER';
      }
      buffer.write('${line32("Bayar ($payMethod)", formatNumber(paid))}\n');
      buffer.write('${line32("Kembali", formatNumber(change))}\n');
    }

    // 6b. QR CODE STRUK (FEEDBACK / KLAIM POIN LOYALTY SESUAI SETTING BACKEND)
    final receiptQr = (payload['receipt_qr'] is Map)
        ? Map<String, dynamic>.from(payload['receipt_qr'] as Map)
        : null;
    final loyalty = (payload['loyalty'] is Map)
        ? payload['loyalty'] as Map<String, dynamic>
        : null;
    final String? customerPhone =
        loyalty?['customer_phone']?.toString() ??
        payload['customer_phone']?.toString();
    final String? claimToken =
        loyalty?['claim_token']?.toString() ??
        payload['claim_token']?.toString();
    final String? claimUrl =
        loyalty?['claim_url']?.toString() ?? payload['claim_url']?.toString();
    final int pointsEarned = (loyalty?['points_earned'] != null)
        ? int.tryParse(loyalty!['points_earned'].toString()) ?? 0
        : (payload['points_earned'] != null
              ? int.tryParse(payload['points_earned'].toString()) ?? 0
              : 0);

    final bool isGuest = (customerPhone == null || customerPhone.isEmpty);

    String? finalQrUrl;
    String? finalQrTitle;
    String? finalQrSubtitle;

    if (receiptQr != null) {
      final String qrMode = receiptQr['mode']?.toString() ?? 'loyalty';
      final String? qrUrl = receiptQr['url']?.toString();
      if (qrMode != 'none' && qrUrl != null && qrUrl.isNotEmpty) {
        finalQrUrl = qrUrl;
        finalQrTitle = receiptQr['title']?.toString().isNotEmpty == true
            ? receiptQr['title'].toString()
            : (qrMode == 'feedback'
                  ? 'BANTU CEMARA SORE JADI LEBIH BAIK!'
                  : 'KLAIM POIN BELANJAAN INI!');
        finalQrSubtitle = receiptQr['subtitle']?.toString().isNotEmpty == true
            ? receiptQr['subtitle'].toString()
            : (qrMode == 'feedback'
                  ? 'Scan QR kasih masukan (30 dtk):'
                  : 'Scan QR untuk kumpulkan poin:');
      }
    } else if (isGuest &&
        ((claimToken != null && claimToken.isNotEmpty) ||
            (claimUrl != null && claimUrl.isNotEmpty)) &&
        pointsEarned > 0) {
      finalQrUrl = (claimUrl != null && claimUrl.isNotEmpty)
          ? claimUrl
          : 'https://cemarasore.com/claim/$claimToken';
      finalQrTitle = 'KLAIM POIN BELANJAAN INI!';
      finalQrSubtitle = 'Scan QR untuk kumpulkan poin:';
    }

    if (finalQrUrl != null && finalQrUrl.isNotEmpty) {
      buffer.write('--------------------------------\n');
      buffer.write(alignCenter);
      buffer.write('$finalQrTitle\n');
      buffer.write('$finalQrSubtitle\n');

      // Flush buffer sebelum menyisipkan byte binary QR Code ESC/POS
      outBytes.addAll(safeEncodeEscPos(buffer.toString()));
      buffer.clear();

      outBytes.addAll(buildEscPosQrCode(finalQrUrl, moduleSize: 5));

      buffer.write(alignLeft);
    }

    // 7. WIFI CAFE (JIKA ADA)
    if ((wifiName != null && wifiName.isNotEmpty) ||
        (wifiPass != null && wifiPass.isNotEmpty)) {
      buffer.write('--------------------------------\n');
      buffer.write(alignCenter);
      if (wifiName != null && wifiName.isNotEmpty) {
        buffer.write('WiFi: $wifiName\n');
      }
      if (wifiPass != null && wifiPass.isNotEmpty) {
        buffer.write('Pass: $wifiPass\n');
      }
    }

    // 8. FOOTER
    buffer.write('--------------------------------\n');
    buffer.write(alignCenter);
    buffer.write('$footerMsg\n');
    buffer.write('-- Have a Good Coffee Day --\n');

    // FEED & CUT
    buffer.write(cutPaper);

    outBytes.addAll(safeEncodeEscPos(buffer.toString()));
    return List<int>.from(outBytes);
  }

  /// Generate ESC/POS byte data untuk Laporan Tutup Shift Kasir (58mm)
  Future<List<int>> generateShiftReportBytes(
    Map<String, dynamic> payload,
  ) async {
    final header = payload['header'] ?? {};
    final shopName = (header['shop_name'] ?? 'POS CAFE')
        .toString()
        .toUpperCase();
    final address = header['address']?.toString() ?? '';
    final phone = header['phone']?.toString() ?? '';

    final cashier = payload['cashier_name']?.toString() ?? 'Kasir';
    final shiftId = payload['shift_id']?.toString() ?? '#SFT-00001';
    final startTime = payload['start_time']?.toString() ?? '-';
    final endTime = payload['end_time']?.toString() ?? '(Belum Ditutup)';
    final duration = payload['duration']?.toString();
    final status = payload['status']?.toString().toLowerCase() ?? 'closed';

    final summary = payload['summary'] ?? {};
    final double startingCash = (summary['starting_cash'] != null)
        ? double.tryParse(summary['starting_cash'].toString()) ?? 0
        : 0;
    final double cashSales = (summary['cash_sales'] != null)
        ? double.tryParse(summary['cash_sales'].toString()) ?? 0
        : 0;
    final double qrisSales = (summary['qris_sales'] != null)
        ? double.tryParse(summary['qris_sales'].toString()) ?? 0
        : 0;
    final double transferSales = (summary['transfer_sales'] != null)
        ? double.tryParse(summary['transfer_sales'].toString()) ?? 0
        : 0;
    final double totalCashIn = (summary['total_cash_in'] != null)
        ? double.tryParse(summary['total_cash_in'].toString()) ?? 0
        : 0;
    final double totalCashOut = (summary['total_cash_out'] != null)
        ? double.tryParse(summary['total_cash_out'].toString()) ?? 0
        : 0;
    final double totalSales = (summary['total_sales'] != null)
        ? double.tryParse(summary['total_sales'].toString()) ?? 0
        : 0;
    final int totalTx = (summary['total_transactions'] != null)
        ? int.tryParse(summary['total_transactions'].toString()) ?? 0
        : 0;
    final double expectedCash = (summary['expected_cash'] != null)
        ? double.tryParse(summary['expected_cash'].toString()) ?? 0
        : 0;
    final double actualCash = (summary['actual_cash'] != null)
        ? double.tryParse(summary['actual_cash'].toString()) ?? 0
        : 0;
    final double difference = (summary['difference'] != null)
        ? double.tryParse(summary['difference'].toString()) ?? 0
        : 0;
    final String? notes = payload['notes']?.toString();

    final buffer = StringBuffer();
    buffer.write(init);
    buffer.write(resetBold);
    buffer.write(fontNormal);

    // Header
    buffer.write(alignCenter);
    buffer.write('$shopName\n');
    if (address.isNotEmpty) buffer.write('$address\n');
    if (phone.isNotEmpty) buffer.write('Telp: $phone\n');
    buffer.write('--------------------------------\n');
    buffer.write('*** REKAP SHIFT ***\n');
    buffer.write(
      status == 'closed'
          ? 'STATUS: DITUTUP (FINAL)\n'
          : 'STATUS: SHIFT AKTIF\n',
    );
    buffer.write('--------------------------------\n');

    // Meta
    buffer.write(alignLeft);
    buffer.write('${line32("Shift ID", shiftId)}\n');
    buffer.write('${line32("Kasir", cashier)}\n');
    buffer.write('${line32("Buka Shift", startTime)}\n');
    buffer.write('${line32("Tutup Shift", endTime)}\n');
    if (duration != null && duration.isNotEmpty) {
      buffer.write('${line32("Durasi Kerja", duration)}\n');
    }
    buffer.write('--------------------------------\n');

    // Penjualan
    buffer.write('RINCIAN PENJUALAN\n');
    buffer.write('${line32("Total Struk", "$totalTx Trx")}\n');
    buffer.write(
      '${line32("Penjualan Tunai", "Rp ${formatNumber(cashSales)}")}\n',
    );
    buffer.write(
      '${line32("Penjualan QRIS", "Rp ${formatNumber(qrisSales)}")}\n',
    );
    buffer.write(
      '${line32("Penjualan Transfer", "Rp ${formatNumber(transferSales)}")}\n',
    );
    buffer.write('--------------------------------\n');

    // Total Omset
    buffer.write(doubleHeight);
    buffer.write(
      '${line32("TOTAL OMSET", "Rp ${formatNumber(totalSales)}")}\n',
    );
    buffer.write(fontNormal);
    buffer.write('--------------------------------\n');

    // Kas Laci
    buffer.write('REKONSILIASI KAS LACI\n');
    buffer.write(
      '${line32("Modal Kas Awal", "Rp ${formatNumber(startingCash)}")}\n',
    );
    buffer.write(
      '${line32("(+) Total Tunai", "Rp ${formatNumber(cashSales)}")}\n',
    );
    if (totalCashIn > 0) {
      buffer.write(
        '${line32("(+) Kas Masuk", "Rp ${formatNumber(totalCashIn)}")}\n',
      );
    }
    if (totalCashOut > 0) {
      buffer.write(
        '${line32("(-) Kas Keluar", "Rp ${formatNumber(totalCashOut)}")}\n',
      );
    }
    buffer.write(
      '${line32("(=) Kas Harapan", "Rp ${formatNumber(expectedCash)}")}\n',
    );

    if (status == 'closed') {
      buffer.write(
        '${line32("Uang Fisik Kas", "Rp ${formatNumber(actualCash)}")}\n',
      );
      String diffStr = (difference == 0)
          ? 'Rp 0 (PAS)'
          : (difference > 0
                ? '+Rp ${formatNumber(difference)} (LEBIH)'
                : '-Rp ${formatNumber(difference.abs())} (KURANG)');
      buffer.write('--------------------------------\n');
      buffer.write(doubleHeight);
      buffer.write('${line32("SELISIH KAS", diffStr)}\n');
      buffer.write(fontNormal);
    }

    if (notes != null && notes.isNotEmpty) {
      buffer.write('Catatan: $notes\n');
    }

    // Tanda Tangan
    buffer.write('\n');
    buffer.write('${line32("   Kasir", "Supervisor  ")}\n\n\n');
    final kasirName = cashier.length > 10 ? cashier.substring(0, 10) : cashier;
    buffer.write('${line32(" ( $kasirName )", "( .......... )")}\n');

    buffer.write('--------------------------------\n');
    buffer.write(alignCenter);
    final nowStr = DateTime.now()
        .toString()
        .substring(0, 19)
        .replaceAll('-', '/');
    buffer.write('Dicetak: $nowStr\n');
    buffer.write(cutPaper);

    return safeEncodeEscPos(buffer.toString());
  }

  /// Generate ESC/POS byte data untuk Struk Dapur / Kitchen Order Ticket (58mm)
  Future<List<int>> generateKitchenReceiptBytes(
    Map<String, dynamic> payload,
  ) async {
    final header = payload['header'] ?? {};
    final shopName = (header['shop_name'] ?? 'POS CAFE')
        .toString()
        .toUpperCase();

    final invoice = payload['invoice_number']?.toString() ?? '-';
    final rawDate =
        payload['date']?.toString() ??
        DateTime.now().toString().substring(0, 16);
    final date = formatDateTimeDMY(rawDate);
    final cashier = payload['cashier_name']?.toString() ?? 'Kasir';
    final orderType =
        payload['order_type']?.toString().toUpperCase() ?? 'DINE IN';
    final tableNumber = payload['table_number']?.toString();
    final customer = payload['customer_name']?.toString();
    final List items = payload['items'] ?? [];

    final buffer = StringBuffer();
    buffer.write(init);
    buffer.write(resetBold);
    buffer.write(fontNormal);

    // 1. HEADER DAPUR / KITCHEN
    buffer.write(alignCenter);
    final ticketTitle = (payload['ticket_title']?.toString().isNotEmpty == true) ? payload['ticket_title'].toString() : '*** TIKET DAPUR ***';
    buffer.write('$ticketTitle\n');
    buffer.write('$shopName\n');
    buffer.write('--------------------------------\n');

    // 1B. NOMOR ORDER BESAR (AGAR BARISTA & DAPUR TAHU URUTAN ANTREAN)
    String orderNumber = payload['order_number']?.toString().trim() ?? '';
    if (orderNumber.isEmpty && invoice.contains('-')) {
      final lastPart = invoice.split('-').last.trim();
      if (RegExp(r'^\d+$').hasMatch(lastPart)) {
        orderNumber = '#${lastPart.padLeft(3, '0')}';
      } else if (RegExp(r'^[A-Za-z0-9]{2,6}$').hasMatch(lastPart)) {
        orderNumber = '#${lastPart.toUpperCase()}';
      }
    } else if (orderNumber.isNotEmpty && !orderNumber.startsWith('#')) {
      orderNumber = '#$orderNumber';
    }
    if (orderNumber.isNotEmpty) {
      buffer.write(alignCenter);
      buffer.write('NO. ORDER\n');
      buffer.write('\x1b!\x28$orderNumber$fontNormal$resetBold\n');
      buffer.write('--------------------------------\n');
    }

    // 2. METADATA ORDER
    buffer.write(alignLeft);
    buffer.write('${line32("No. Nota", invoice)}\n');
    buffer.write('${line32("Waktu", date)}\n');
    buffer.write('${line32("Kasir", cashier)}\n');

    // 3. TIPE PESANAN & MEJA
    buffer.write('--------------------------------\n');
    buffer.write(alignCenter);
    if (orderType.contains('DINE')) {
      if (tableNumber != null && tableNumber.isNotEmpty) {
        final cleanTable = tableNumber
            .toUpperCase()
            .replaceAll('MEJA', '')
            .trim();
        buffer.write('DINE IN\n');
        buffer.write('\x1b!\x28MEJA $cleanTable$fontNormal$resetBold\n');
      } else {
        buffer.write('DINE IN\n');
      }
    } else if (orderType.contains('TAKE')) {
      buffer.write('TAKE AWAY (BUNGKUS)\n');
    } else if (orderType.contains('DELIVERY')) {
      buffer.write('DELIVERY (KIRIM)\n');
    } else {
      buffer.write('$orderType\n');
    }

    if (customer != null && customer.isNotEmpty) {
      buffer.write('Pelanggan: $customer\n');
    }
    buffer.write('--------------------------------\n');

    // 4. DAFTAR ITEM PESANAN
    buffer.write(alignLeft);
    int totalItems = 0;
    for (var item in items) {
      String name = '';
      if (item is Map) {
        name =
            item['name']?.toString() ??
            item['product_name']?.toString() ??
            (item['product'] is Map
                ? item['product']['name']?.toString()
                : null) ??
            item['title']?.toString() ??
            '';
        if (name.isEmpty || name == 'Item' || name == 'Menu') {
          final pId =
              int.tryParse(
                (item['product_id'] ?? item['id'] ?? '0').toString(),
              ) ??
              0;
          if (pId > 0 && Get.isRegistered<PosController>()) {
            final found = Get.find<PosController>().products.firstWhereOrNull(
              (p) => p.id == pId,
            );
            if (found != null && found.name.isNotEmpty) {
              name = found.name;
            }
          }
        }
      }
      if (name.isEmpty) name = 'Item';

      final int qty = (item is Map && item['quantity'] != null)
          ? (item['quantity'] is int
                ? item['quantity']
                : int.tryParse(item['quantity'].toString()) ?? 1)
          : 1;
      final notes = (item is Map) ? item['notes']?.toString() : null;
      totalItems += qty;

      final bool showCheckbox = payload['show_checkbox'] == true;
      buffer.write(showCheckbox ? '[ ] ${qty}x $name\n' : '${qty}x  $name\n');

      // Format addon di tiket dapur: '   [+] Extra Shot' persis standar F&B pos-inventory
      final dynamic rawKitchenAddons = (item is Map)
          ? (item['addons'] ?? item['order_item_addons'] ?? item['item_addons'])
          : null;
      if (rawKitchenAddons != null && rawKitchenAddons is List) {
        for (var addon in rawKitchenAddons) {
          final aName =
              (addon is Map
                      ? (addon['name'] ??
                                addon['addon_name'] ??
                                (addon['addon'] is Map
                                    ? addon['addon']['name']
                                    : null))
                            ?.toString()
                      : addon.toString())
                  ?.trim() ??
              '';
          if (aName.isNotEmpty) {
            buffer.write('   [+] $aName\n');
          }
        }
      }

      if (notes != null && notes.trim().isNotEmpty) {
        buffer.write(' >> CATATAN: $notes\n');
      }
    }

    // 5. TOTAL ITEM
    buffer.write('--------------------------------\n');
    buffer.write('${line32("TOTAL ITEM", "$totalItems Menu")}\n');
    buffer.write('--------------------------------\n');

    // 6. FOOTER DAPUR
    buffer.write(alignCenter);
    buffer.write('-- SEGERA DISIAPKAN --\n');
    buffer.write(cutPaper);

    return safeEncodeEscPos(buffer.toString());
  }

  /// Kirim raw ESC/POS bytes ke Printer Dapur sesuai mode yang dipilih di Pengaturan:
  /// - 'same': cetak ke printer Bluetooth kasir yang sedang terhubung
  /// - 'bluetooth': auto-switch ke printer Bluetooth dapur (putus -> konek dapur -> cetak -> konek balik kasir)
  /// - 'lan': kirim paralel via TCP Socket (IP:Port 9100) tanpa mengganggu Bluetooth kasir
  Future<bool> _sendToKitchenPrinter(
    List<int> bytes, {
    String label = 'Tiket Dapur',
  }) async {
    final mode = _storageService.kitchenPrinterMode;

    // 1. Mode LAN / WiFi (TCP Socket 9100)
    if (mode == 'lan') {
      if (kIsWeb) {
        AppSnackbar.warning(
          'Tidak Didukung di Web',
          'Cetak printer LAN/WiFi hanya tersedia di aplikasi Android/Desktop.',
        );
        return false;
      }
      final ip = _storageService.kitchenPrinterIp.trim();
      final port = _storageService.kitchenPrinterPort;
      if (ip.isEmpty) {
        AppSnackbar.warning(
          'IP Printer Dapur Kosong',
          'Isi alamat IP Printer Dapur di Pengaturan terlebih dahulu.',
        );
        return false;
      }
      Socket? socket;
      try {
        socket = await Socket.connect(
          ip,
          port,
          timeout: const Duration(seconds: 4),
        );
        socket.add(bytes);
        await socket.flush();
        await socket.close();
        return true;
      } catch (e) {
        try {
          socket?.destroy();
        } catch (_) {}
        AppSnackbar.danger(
          'Gagal Cetak $label (LAN)',
          'Tidak dapat terhubung ke $ip:$port. Pastikan printer menyala & 1 jaringan WiFi.',
        );
        return false;
      }
    }

    // 2. Mode Bluetooth Terpisah (Auto-Switch)
    if (mode == 'bluetooth') {
      final kitchenMac = _storageService.kitchenPrinterMac ?? '';
      final kitchenName = _storageService.kitchenPrinterName ?? 'Printer Dapur';
      if (kitchenMac.isEmpty) {
        AppSnackbar.warning(
          'Printer Dapur Belum Dipilih',
          'Pilih perangkat Bluetooth Printer Dapur di Pengaturan terlebih dahulu.',
        );
        return false;
      }

      final String prevMac = connectedMacAddress.value;
      final String prevName = connectedDeviceName.value;
      final bool wasConnectedToOther =
          isConnected.value && prevMac.isNotEmpty && prevMac != kitchenMac;

      try {
        // Jika saat ini belum terhubung ke printer dapur, lakukan auto-switch
        if (!isConnected.value || prevMac != kitchenMac) {
          try {
            await PrintBluetoothThermal.disconnect;
          } catch (_) {}
          await Future.delayed(const Duration(milliseconds: 500));

          bool switched = await PrintBluetoothThermal.connect(
            macPrinterAddress: kitchenMac,
          );
          if (!switched) {
            await Future.delayed(const Duration(milliseconds: 600));
            switched = await PrintBluetoothThermal.connect(
              macPrinterAddress: kitchenMac,
            );
          }

          if (!switched) {
            AppSnackbar.danger(
              'Gagal Konek Printer Dapur',
              'Tidak dapat terhubung ke $kitchenName. Pastikan printer aktif & dalam jangkauan Bluetooth.',
            );
            // Kembalikan koneksi ke printer kasir jika sebelumnya terhubung
            if (wasConnectedToOther) {
              await Future.delayed(const Duration(milliseconds: 400));
              await connect(prevMac, prevName);
            }
            return false;
          }
        }

        final bool result = await PrintBluetoothThermal.writeBytes(bytes);

        // Kembalikan koneksi ke printer kasir agar siap cetak struk customer berikutnya
        if (wasConnectedToOther) {
          await Future.delayed(const Duration(milliseconds: 400));
          try {
            await PrintBluetoothThermal.disconnect;
          } catch (_) {}
          await Future.delayed(const Duration(milliseconds: 400));
          await connect(prevMac, prevName);
        }

        return result;
      } catch (e) {
        AppSnackbar.danger('Gagal Cetak $label', e.toString());
        return false;
      }
    }

    // 3. Mode Default ('same') — cetak ke printer Bluetooth kasir
    if (!isConnected.value) {
      AppSnackbar.warning(
        'Printer Belum Terhubung',
        'Hubungkan printer thermal Bluetooth terlebih dahulu di Pengaturan.',
      );
      return false;
    }
    try {
      return await PrintBluetoothThermal.writeBytes(bytes);
    } catch (e) {
      AppSnackbar.warning(
        'Gagal Cetak $label',
        'Terjadi kesalahan saat mengirim data ke printer.',
      );
      return false;
    }
  }

  /// Tes cetak khusus ke Printer Dapur (sesuai mode BT / LAN / Same)
  Future<bool> printTestKitchenReceipt() async {
    final StringBuffer buffer = StringBuffer();
    buffer.write(init);
    buffer.write(alignCenter);
    buffer.write('\x1bE\x01');
    buffer.write(doubleHeight);
    buffer.write('TES PRINTER DAPUR\n');
    buffer.write(fontNormal);
    buffer.write(resetBold);
    buffer.write('Cemara Sore POS\n');
    buffer.write('--------------------------------\n');
    buffer.write(alignLeft);
    buffer.write('Mode: ${_storageService.kitchenPrinterMode.toUpperCase()}\n');
    if (_storageService.kitchenPrinterMode == 'lan') {
      buffer.write('Host: ${_storageService.kitchenPrinterIp}:${_storageService.kitchenPrinterPort}\n');
    } else if (_storageService.kitchenPrinterMode == 'bluetooth') {
      buffer.write('Device: ${_storageService.kitchenPrinterName ?? "-"}\n');
    }
    buffer.write('Status: Koneksi Berhasil!\n');
    buffer.write('--------------------------------\n\n\n');
    buffer.write(cutPaper);

    final bytes = List<int>.from(safeEncodeEscPos(buffer.toString()));
    return _sendToKitchenPrinter(bytes, label: 'Tes Printer Dapur');
  }

  /// Eksekusi cetak struk dapur ke printer (mengikuti mode Printer Dapur: Same / BT Terpisah / LAN)
  /// Cetak langsung raw ESC/POS base64 dari backend (misal: Tiket Barista & Tiket Dapur terpisah)
  Future<bool> printRawBase64(
    String base64Str, {
    String label = 'Tiket',
    PrinterRole role = PrinterRole.kitchen,
  }) async {
    try {
      final bytes = List<int>.from(base64Decode(base64Str));
      return await printToRole(role, bytes, label: label);
    } catch (e) {
      AppSnackbar.warning('Gagal Cetak $label', 'Data tiket tidak valid.');
      return false;
    }
  }

  /// Cetak beberapa tiket dapur/barista sekaligus dalam 1 sesi koneksi (hemat waktu switch Bluetooth)
  Future<bool> printRawBase64Batch(
    List<String> base64List, {
    String label = 'Tiket Dapur & Barista',
    PrinterRole role = PrinterRole.kitchen,
  }) async {
    if (base64List.isEmpty) return false;
    try {
      final List<int> combined = [];
      for (final b64 in base64List) {
        combined.addAll(base64Decode(b64));
      }
      return await printToRole(role, combined, label: label);
    } catch (e) {
      AppSnackbar.warning('Gagal Cetak $label', 'Data tiket tidak valid.');
      return false;
    }
  }

  Future<bool> printKitchenReceipt(Map<String, dynamic> kitchenPayload) async {
    try {
      final List<int> rawBytes = await generateKitchenReceiptBytes(
        kitchenPayload,
      );
      // Wajib konversi ke standard List<int> (bukan Uint8List) agar Android MethodChannel
      // menerimanya sebagai java.util.List dan tidak crash ClassCastException
      final List<int> intList = List<int>.from(rawBytes);
      return await printToRole(PrinterRole.kitchen, intList, label: 'Tiket Dapur');
    } catch (e) {
      AppSnackbar.danger('Gagal Mencetak Dapur', e.toString());
      return false;
    }
  }

  static bool _isKitchenFoodItem(Map<String, dynamic> item) {
    final station = (item['station'] ?? '').toString().toLowerCase().trim();
    if (station == 'kitchen' || station == 'dapur' || station == 'food') return true;
    if (station == 'barista' || station == 'bar' || station == 'drink') return false;

    final cat = (item['category_name'] ?? '').toString().toLowerCase();
    const foodKeywords = [
      'food',
      'makanan',
      'main course',
      'snack',
      'pastry',
      'dessert',
      'rice',
      'nasi',
      'mie',
      'pasta',
      'kitchen',
      'dapur',
      'toast',
      'croissant',
      'cake',
      'roti',
      'cemilan',
      'bakery',
    ];
    for (final kw in foodKeywords) {
      if (cat.contains(kw)) return true;
    }
    return false;
  }

  /// Cetak tiket TERPISAH untuk Barista (Minuman) dan Dapur (Makanan)
  Future<bool> printBaristaAndKitchenTickets(Map<String, dynamic> payload) async {
    try {
      final rawItems = (payload['items'] as List?) ?? [];
      final baristaItems = <Map<String, dynamic>>[];
      final kitchenItems = <Map<String, dynamic>>[];

      for (final raw in rawItems) {
        if (raw is Map) {
          final item = Map<String, dynamic>.from(raw);
          if (_isKitchenFoodItem(item)) {
            kitchenItems.add(item);
          } else {
            baristaItems.add(item);
          }
        }
      }

      bool anyPrinted = false;
      final hasBarista = hasPrinterForRole(PrinterRole.barista);
      final hasKitchen = hasPrinterForRole(PrinterRole.kitchen);
      final hasCaptain = hasPrinterForRole(PrinterRole.captain);

      // 1. Tiket Barista: HANYA dicetak jika ada printer dengan role Barista aktif
      if (hasBarista && baristaItems.isNotEmpty) {
        final baristaPayload = Map<String, dynamic>.from(payload)
          ..['ticket_title'] = '*** TIKET BARISTA ***'
          ..['items'] = baristaItems;
        final bytes = List<int>.from(await generateKitchenReceiptBytes(baristaPayload));
        final ok = await printToRole(PrinterRole.barista, bytes, label: 'Tiket Barista');
        if (ok) anyPrinted = true;
      }

      // 2. Tiket Dapur: HANYA dicetak jika ada printer dengan role Dapur aktif
      if (hasKitchen && kitchenItems.isNotEmpty) {
        final kitchenPayload = Map<String, dynamic>.from(payload)
          ..['ticket_title'] = '*** TIKET DAPUR ***'
          ..['items'] = kitchenItems;
        final bytes = List<int>.from(await generateKitchenReceiptBytes(kitchenPayload));
        final ok = await printToRole(PrinterRole.kitchen, bytes, label: 'Tiket Dapur');
        if (ok) anyPrinted = true;
      }

      // 3. Captain Order (Waiters): Rekap SEMUA item (Minuman + Makanan) dengan kotak centang [ ]
      final allCaptainItems = [...baristaItems, ...kitchenItems];
      if (hasCaptain && allCaptainItems.isNotEmpty) {
        final captainPayload = Map<String, dynamic>.from(payload)
          ..['ticket_title'] = '*** CAPTAIN ORDER ***'
          ..['show_checkbox'] = true
          ..['items'] = allCaptainItems;
        final bytes = List<int>.from(await generateKitchenReceiptBytes(captainPayload));
        final ok = await printToRole(PrinterRole.captain, bytes, label: 'Captain Order');
        if (ok) anyPrinted = true;
      }

      return anyPrinted;
    } catch (_) {
      return false;
    }
  }

  /// Cetak manual Tiket Barista (khusus item minuman) ke printer Barista atau printer Kasir aktif
  Future<bool> printBaristaTicketManual(Map<String, dynamic> payload) async {
    try {
      final rawItems = (payload['items'] as List?) ?? [];
      final baristaItems = <Map<String, dynamic>>[];
      for (final raw in rawItems) {
        if (raw is Map) {
          final item = Map<String, dynamic>.from(raw);
          if (!_isKitchenFoodItem(item)) {
            baristaItems.add(item);
          }
        }
      }
      if (baristaItems.isEmpty) {
        AppSnackbar.warning(
          'Tidak Ada Minuman',
          'Pesanan ini tidak memiliki item minuman untuk Tiket Barista.',
        );
        return false;
      }
      final baristaPayload = Map<String, dynamic>.from(payload)
        ..['ticket_title'] = '*** TIKET BARISTA ***'
        ..['items'] = baristaItems;
      final bytes = List<int>.from(await generateKitchenReceiptBytes(baristaPayload));
      final role = hasPrinterForRole(PrinterRole.barista)
          ? PrinterRole.barista
          : PrinterRole.customer;
      return await printToRole(role, bytes, label: 'Tiket Barista');
    } catch (_) {
      return false;
    }
  }

  bool hasCashDrawerPrinter() {
    return profiles.any((p) => p.isEnabled && p.openCashDrawer);
  }

  /// Kirim perintah ESC/POS buka laci kas (Cash Drawer RJ11/RJ12)
  Future<bool> openCashDrawer({PrinterProfileModel? profile}) async {
    if (profile != null) {
      return sendBytesToProfile(
        profile,
        List<int>.from(cashDrawerKickBytes),
        label: 'Buka Laci (${profile.name})',
      );
    }

    final targets = profiles.where((p) => p.isEnabled && p.openCashDrawer).toList();
    if (targets.isEmpty) return false;

    bool anySuccess = false;
    for (final p in targets) {
      final ok = await sendBytesToProfile(
        p,
        List<int>.from(cashDrawerKickBytes),
        label: 'Buka Laci (${p.name})',
      );
      if (ok) anySuccess = true;
    }
    return anySuccess;
  }

  /// Eksekusi cetak struk customer (mengikuti profil Printer Customer / fallback BT aktif)
  Future<bool> printReceipt(
    Map<String, dynamic> receiptPayload, {
    bool triggerCashDrawer = false,
  }) async {
    try {
      final List<int> rawBytes = await generateCustomerReceiptBytes(
        receiptPayload,
      );
      final List<int> intList = List<int>.from(rawBytes);

      if (triggerCashDrawer) {
        final targets = profiles.where((p) => p.handlesRole(PrinterRole.customer)).toList();
        if (targets.isNotEmpty) {
          bool anySuccess = false;
          for (final p in targets) {
            final bytesToSend = p.openCashDrawer
                ? <int>[...cashDrawerKickBytes, ...intList]
                : intList;
            final ok = await sendBytesToProfile(p, bytesToSend, label: 'Struk Customer');
            if (ok) anySuccess = true;
          }
          // Jika ada printer lain khusus Cash Drawer (bukan printer customer), buka juga lacinya
          final extraDrawers = profiles
              .where((p) => p.isEnabled && p.openCashDrawer && !p.printCustomer)
              .toList();
          for (final d in extraDrawers) {
            await openCashDrawer(profile: d);
          }
          return anySuccess;
        }
      }

      return await printToRole(PrinterRole.customer, intList, label: 'Struk Customer');
    } catch (e) {
      AppSnackbar.danger('Gagal Mencetak', e.toString());
      return false;
    }
  }

  /// Eksekusi cetak laporan shift (selalu arahkan ke printer Kasir/Customer, mendukung BT & LAN + auto-reconnect)
  Future<bool> printShiftReport(Map<String, dynamic> shiftPayload) async {
    try {
      final List<int> rawBytes = await generateShiftReportBytes(shiftPayload);
      final List<int> intList = List<int>.from(rawBytes);

      if (hasPrinterForRole(PrinterRole.customer)) {
        return await printToRole(
          PrinterRole.customer,
          intList,
          label: 'Laporan Tutup Shift',
        );
      }

      final fallbackProfile = profiles.firstWhereOrNull((p) => p.isEnabled);
      if (fallbackProfile != null) {
        return await sendBytesToProfile(
          fallbackProfile,
          intList,
          label: 'Laporan Tutup Shift',
        );
      }

      if (isConnected.value) {
        return await _enqueueBtOperation<bool>(
          () => _writeBluetoothChunked(intList),
        );
      }

      AppSnackbar.warning(
        'Printer Belum Diatur',
        'Tambahkan & aktifkan printer di Pengaturan → Manajemen Printer.',
      );
      return false;
    } catch (e) {
      AppSnackbar.danger('Gagal Mencetak', e.toString());
      return false;
    }
  }

  /// Generate ESC/POS byte data untuk Bukti Kas Keluar / Kas Masuk Kasir (58mm)
  Future<List<int>> generateCashMovementSlipBytes(
    Map<String, dynamic> payload,
  ) async {
    final header = payload['header'] ?? {};
    final shopName = (header['shop_name'] ?? 'CEMARA SORE')
        .toString()
        .toUpperCase();
    final isOut = (payload['type']?.toString().toLowerCase() == 'out');
    final title =
        (header['title'] ?? (isOut ? 'BUKTI KAS KELUAR' : 'BUKTI KAS MASUK'))
            .toString();

    final movementNumber = payload['movement_number']?.toString() ?? '-';
    final date =
        payload['date']?.toString() ??
        DateTime.now().toString().substring(0, 16);
    final cashier = payload['cashier_name']?.toString() ?? 'Kasir';
    final shiftId = payload['shift_id'] != null
        ? '#SFT-${payload['shift_id']}'
        : '-';
    final source = payload['source']?.toString() ?? 'Laci Kasir';
    final category = payload['category']?.toString() ?? 'Pengeluaran';
    final double amount = (payload['amount'] != null)
        ? double.tryParse(payload['amount'].toString()) ?? 0.0
        : 0.0;
    final notes = payload['notes']?.toString() ?? '-';

    final buffer = StringBuffer();
    buffer.write(init);
    buffer.write(resetBold);
    buffer.write(fontNormal);

    // Header
    buffer.write(alignCenter);
    buffer.write('$shopName\n');
    buffer.write('--------------------------------\n');
    buffer.write(doubleHeight);
    buffer.write('$title\n');
    buffer.write(fontNormal);
    buffer.write('--------------------------------\n');

    // Meta
    buffer.write(alignLeft);
    buffer.write('${line32("No. Bukti", movementNumber)}\n');
    buffer.write('${line32("Waktu", date)}\n');
    buffer.write('${line32("Kasir", cashier)}\n');
    buffer.write('${line32("Shift ID", shiftId)}\n');
    buffer.write('${line32("Sumber Dana", source)}\n');
    buffer.write('--------------------------------\n');

    // Nominal
    buffer.write('${line32("Kategori", category)}\n');
    buffer.write(doubleHeight);
    final sign = isOut ? '(-) ' : '(+) ';
    buffer.write(
      '${line32(isOut ? "KAS KELUAR" : "KAS MASUK", "$sign Rp ${formatNumber(amount)}")}\n',
    );
    buffer.write(fontNormal);
    buffer.write('--------------------------------\n');

    // Keterangan
    buffer.write('Keperluan / Catatan:\n');
    buffer.write('$notes\n');
    buffer.write('--------------------------------\n');

    // Tanda tangan
    buffer.write('\n');
    buffer.write('${line32("    Kasir", "Disetujui/Penerima")}\n\n\n');
    final kasirName = cashier.length > 10 ? cashier.substring(0, 10) : cashier;
    buffer.write('${line32("  ( $kasirName )", " ( ............ )")}\n');

    buffer.write('--------------------------------\n');
    buffer.write(alignCenter);
    buffer.write('Simpan bukti ini untuk arsip\n');
    buffer.write('rekonsiliasi kas laci kasir.\n');
    buffer.write(cutPaper);

    return safeEncodeEscPos(buffer.toString());
  }

  /// Eksekusi cetak slip bukti kas keluar / kas masuk (selalu arahkan ke printer Kasir/Customer, mendukung BT & LAN)
  Future<bool> printCashMovementSlip(Map<String, dynamic> slipPayload) async {
    try {
      final List<int> rawBytes = await generateCashMovementSlipBytes(
        slipPayload,
      );
      final List<int> intList = List<int>.from(rawBytes);

      bool result = false;
      if (hasPrinterForRole(PrinterRole.customer)) {
        result = await printToRole(
          PrinterRole.customer,
          intList,
          label: 'Bukti Arus Kas',
        );
      } else {
        final fallbackProfile = profiles.firstWhereOrNull((p) => p.isEnabled);
        if (fallbackProfile != null) {
          result = await sendBytesToProfile(
            fallbackProfile,
            intList,
            label: 'Bukti Arus Kas',
          );
        } else if (isConnected.value) {
          result = await _enqueueBtOperation<bool>(
            () => _writeBluetoothChunked(intList),
          );
        } else {
          AppSnackbar.warning(
            'Printer Belum Diatur',
            'Tambahkan & aktifkan printer di Pengaturan → Manajemen Printer.',
          );
          return false;
        }
      }

      if (result) {
        AppSnackbar.success(
          'Struk Dicetak',
          'Bukti arus kas berhasil dikirim ke printer.',
        );
      }
      return result;
    } catch (e) {
      AppSnackbar.danger('Gagal Mencetak', e.toString());
      return false;
    }
  }

  /// Cetak struk uji coba printer (Menggunakan data contoh realistis & Logo)
  Future<bool> printTestReceipt() async {
    List<int>? logoBytes;
    try {
      final ByteData byteData = await rootBundle.load(
        'assets/icons/cafe_logo.png',
      );
      logoBytes = convertImageToEscPosBitImage(
        byteData.buffer.asUint8List(),
        maxWidth: 150,
        maxHeight: 96,
      );
    } catch (_) {
      try {
        final ByteData byteData = await rootBundle.load(
          'assets/icons/app_icon.png',
        );
        logoBytes = convertImageToEscPosBitImage(
          byteData.buffer.asUint8List(),
          maxWidth: 150,
          maxHeight: 96,
        );
      } catch (_) {}
    }

    final testPayload = {
      'header': {
        'shop_name': 'CEMARA SORE',
        'address':
            'Jl. Kh Wahid Hasyim, Slawi Kulon Kec. Slawi, Kab. Tegal Slawi',
        'phone': '081234567890',
        if (logoBytes != null && logoBytes.isNotEmpty) 'logo_raster': logoBytes,
      },
      'invoice_number':
          'INV-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      'date': DateTime.now().toString().substring(0, 16),
      'cashier_name': 'Admin Kasir',
      'order_type': 'DINE IN',
      'table_number': 'MEJA 05',
      'customer_name': 'Budi Santoso',
      'items': [
        {
          'name': 'Kopi Susu Gula Aren',
          'quantity': 2,
          'price': 18000,
          'subtotal': 36000,
          'notes': 'Less Ice',
        },
        {
          'name': 'Croissant Butter',
          'quantity': 1,
          'price': 22000,
          'subtotal': 22000,
          'notes': 'Hangatkan',
        },
      ],
      'summary': {
        'subtotal': 58000,
        'discount': 0,
        'tax': 0,
        'total': 58000,
        'payment_method': 'TUNAI',
        'paid': 60000,
        'change': 2000,
      },
      'customer_phone': '',
      'points_earned': 10,
      'loyalty': {
        'points_earned': 10,
        'claim_token': 'DEMO-CLAIM-123',
        'claim_url': 'https://cemarasore.com/claim/DEMO-CLAIM-123',
      },
      'footer': {
        'message': 'Terima kasih atas kunjungannya!',
        'wifi_name': 'NoliCoffee_Guest',
        'wifi_password': 'kopienakbanget',
      },
    };

    return await printReceipt(testPayload);
  }
}
