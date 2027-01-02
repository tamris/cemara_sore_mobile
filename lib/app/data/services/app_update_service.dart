import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../core/constants/app_constants.dart';
import '../../core/utils/app_snackbar.dart';
import 'storage_service.dart';

class AppUpdateService extends GetxService with WidgetsBindingObserver {
  static const _channel = MethodChannel('com.cemarasore.pos/permissions');
  bool _isDialogOpen = false;
  bool _isChecking = false;
  int? _dismissedBuild;
  DateTime? _lastAutoCheckAt;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }

  @override
  void onReady() {
    super.onReady();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Future.delayed(const Duration(milliseconds: 1200), () {
        checkForUpdate();
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final now = DateTime.now();
      if (_lastAutoCheckAt == null || now.difference(_lastAutoCheckAt!).inMinutes >= 5) {
        checkForUpdate();
      }
    }
  }

  Future<void> checkForUpdate({bool manual = false}) async {
    if (_isChecking) return;
    if (_isDialogOpen && !manual) return;

    _isChecking = true;
    if (!manual) {
      _lastAutoCheckAt = DateTime.now();
    }

    try {
      final storage = Get.find<StorageService>();
      final baseUrl = storage.baseUrl.replaceAll(RegExp(r'/+$'), '');
      final dio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 8),
        receiveTimeout: const Duration(seconds: 8),
        headers: {'Accept': 'application/json'},
      ));

      final response = await dio.get('$baseUrl/app/version');
      final body = response.data;
      if (body is! Map || body['status'] != 'success' || body['data'] is! Map) {
        if (manual) {
          AppSnackbar.info('Pembaruan Aplikasi', 'Belum ada rilis terbaru yang tersedia.');
        }
        return;
      }

      final data = Map<String, dynamic>.from(body['data'] as Map);
      final serverBuild = int.tryParse('${data['build_number'] ?? 0}') ?? 0;
      final localBuild = int.tryParse(AppConstants.appBuild) ?? 1;

      if (serverBuild <= localBuild) {
        if (manual) {
          AppSnackbar.success(
            'Sudah Versi Terbaru',
            'Cemara Sore POS v${AppConstants.appVersion} (Build ${AppConstants.appBuild}) sudah paling baru.',
          );
        }
        return;
      }

      if (!manual && _dismissedBuild == serverBuild) {
        return;
      }

      final version = '${data['version'] ?? ''}'.trim();
      final downloadUrl = '${data['download_url'] ?? ''}'.trim();
      final releaseNotes = '${data['release_notes'] ?? ''}'.trim();
      final fileSize = '${data['file_size_formatted'] ?? ''}'.trim();
      final isMandatory = data['is_mandatory'] == true || data['is_mandatory'] == 1;

      if (downloadUrl.isEmpty) return;

      await _waitForOverlayReady();
      if (Get.overlayContext == null) return;

      _showUpdateDialog(
        version: version,
        buildNumber: serverBuild,
        downloadUrl: downloadUrl,
        releaseNotes: releaseNotes,
        fileSize: fileSize,
        isMandatory: isMandatory,
        apiBaseUrl: baseUrl,
      );
    } catch (_) {
      if (manual) {
        AppSnackbar.warning('Gagal Cek Update', 'Tidak dapat terhubung ke server. Periksa koneksi internet.');
      }
      // Mode offline-first: abaikan error jaringan saat pengecekan otomatis
    } finally {
      _isChecking = false;
    }
  }

  Future<void> _waitForOverlayReady() async {
    for (int i = 0; i < 6; i++) {
      if (Get.overlayContext != null) return;
      await Future.delayed(const Duration(milliseconds: 500));
    }
  }

  void _showUpdateDialog({
    required String version,
    required int buildNumber,
    required String downloadUrl,
    required String releaseNotes,
    required String fileSize,
    required bool isMandatory,
    required String apiBaseUrl,
  }) {
    if (_isDialogOpen) return;
    _isDialogOpen = true;

    Get.dialog(
      PopScope(
        canPop: !isMandatory,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          titlePadding: const EdgeInsets.fromLTRB(22, 22, 22, 8),
          contentPadding: const EdgeInsets.fromLTRB(22, 4, 22, 16),
          actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          title: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: isMandatory
                      ? Colors.amber.withValues(alpha: 0.15)
                      : const Color(0xFF102F15).withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  isMandatory ? Icons.system_update_rounded : Icons.download_rounded,
                  size: 20,
                  color: isMandatory ? Colors.amber.shade800 : const Color(0xFF102F15),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isMandatory ? 'Update Aplikasi Diperlukan' : 'Update Tersedia',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'v${AppConstants.appVersion} → v$version${fileSize.isNotEmpty ? ' · $fileSize' : ''}',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Colors.grey.shade600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isMandatory
                    ? 'Silakan perbarui Cemara Sore POS ke versi terbaru untuk melanjutkan penggunaan aplikasi.'
                    : 'Versi terbaru Cemara Sore POS sudah tersedia. Perbarui sekarang untuk pengalaman yang lebih baik.',
                style: const TextStyle(fontSize: 13, height: 1.45),
              ),
              if (releaseNotes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.grey.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Catatan Rilis:',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        releaseNotes,
                        style: const TextStyle(fontSize: 12, height: 1.4),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          actions: [
            if (!isMandatory)
              TextButton(
                onPressed: () {
                  _dismissedBuild = buildNumber;
                  Get.back();
                },
                child: const Text('Nanti Saja'),
              ),
            ElevatedButton.icon(
              onPressed: () => _openDownloadUrl(downloadUrl, apiBaseUrl),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF102F15),
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
              ),
              icon: const Icon(Icons.download_rounded, size: 17),
              label: const Text('Update Sekarang'),
            ),
          ],
        ),
      ),
      barrierDismissible: !isMandatory,
    ).whenComplete(() {
      _isDialogOpen = false;
    });
  }

  Future<void> _openDownloadUrl(String url, String apiBaseUrl) async {
    final uri = Uri.tryParse(url.trim());
    final apiHost = Uri.tryParse(apiBaseUrl)?.host.toLowerCase() ?? '';
    final host = uri?.host.toLowerCase() ?? '';
    final isAllowedHost = host == apiHost ||
        host.endsWith('.r2.dev') ||
        host.endsWith('.cloudflarestorage.com') ||
        host == 'github.com' ||
        host == 'objects.githubusercontent.com';

    if (uri == null ||
        (uri.scheme.toLowerCase() != 'https' && uri.scheme.toLowerCase() != 'http') ||
        !isAllowedHost) {
      AppSnackbar.danger('Tautan Tidak Valid', 'Tautan unduhan tidak berasal dari server resmi.');
      return;
    }

    try {
      await _channel.invokeMethod('openUrl', {'url': uri.toString()});
    } catch (_) {
      AppSnackbar.warning('Gagal Membuka Browser', 'Silakan buka ${uri.toString()} di browser.');
    }
  }
}
