import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_snackbar.dart';
import '../../../../data/models/customer_model.dart';
import '../../../../data/providers/api_provider.dart';

class SpinSessionDialog extends StatefulWidget {
  final CustomerModel customer;

  const SpinSessionDialog({
    super.key,
    required this.customer,
  });

  static Future<void> show(
    BuildContext context, {
    required CustomerModel customer,
  }) {
    return showDialog(
      context: context,
      builder: (_) => SpinSessionDialog(customer: customer),
    );
  }

  @override
  State<SpinSessionDialog> createState() => _SpinSessionDialogState();
}

class _SpinSessionDialogState extends State<SpinSessionDialog> {
  final ApiProvider _apiService = Get.find<ApiProvider>();

  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  int _pointsBalance = 0;
  int _spinCostPoints = 10;
  bool _canSpin = false;

  Map<String, dynamic>? _activeSession;
  int _remainingSeconds = 0;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _pointsBalance = widget.customer.pointsBalance;
    _fetchActiveSession();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    super.dispose();
  }

  void _startCountdown(int seconds) {
    _countdownTimer?.cancel();
    _remainingSeconds = seconds;
    if (_remainingSeconds <= 0) return;

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      if (_remainingSeconds <= 1) {
        timer.cancel();
        setState(() {
          _remainingSeconds = 0;
          _activeSession = null;
        });
      } else {
        setState(() {
          _remainingSeconds--;
        });
      }
    });
  }

  String _formatCountdown(int totalSeconds) {
    final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final s = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _fetchActiveSession() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final response = await _apiService.get(
        ApiConstants.activeSpinSession(widget.customer.id),
      );
      if (response.statusCode == 200 && response.data['success'] == true) {
        final data = response.data['data'] as Map<String, dynamic>;
        final cust = data['customer'] as Map<String, dynamic>?;
        final session = data['active_session'] as Map<String, dynamic>?;

        setState(() {
          if (cust != null) {
            _pointsBalance = (cust['points_balance'] as num?)?.toInt() ?? _pointsBalance;
            _spinCostPoints = (cust['spin_cost_points'] as num?)?.toInt() ?? 10;
            _canSpin = cust['can_spin'] == true;
          }
          _activeSession = session;
          _isLoading = false;
        });

        if (session != null) {
          final rem = (session['remaining_seconds'] as num?)?.toInt() ?? 0;
          _startCountdown(rem);
        } else {
          _countdownTimer?.cancel();
        }
      } else {
        setState(() {
          _errorMessage = response.data['message']?.toString() ?? 'Gagal memuat sesi spin.';
          _isLoading = false;
        });
      }
    } on DioException catch (e) {
      setState(() {
        _errorMessage = e.response?.data?['message']?.toString() ?? 'Gagal terhubung ke server.';
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Terjadi kesalahan: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _generateSession() async {
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final response = await _apiService.post(
        ApiConstants.generateSpinSession,
        data: {'customer_id': widget.customer.id},
      );
      if ((response.statusCode == 200 || response.statusCode == 201) &&
          response.data['success'] == true) {
        final data = response.data['data'] as Map<String, dynamic>;
        HapticFeedback.mediumImpact();
        setState(() {
          _activeSession = {
            'id': data['id'],
            'code': data['code'],
            'expires_at': data['expires_at'],
            'remaining_seconds': data['remaining_seconds'],
            'is_unlocked': false,
            'spins_count': 0,
          };
          _isSubmitting = false;
        });
        final rem = (data['remaining_seconds'] as num?)?.toInt() ?? 300;
        _startCountdown(rem);
        AppSnackbar.success(
          'Kode Spin Aktif',
          response.data['message']?.toString() ?? 'Kode sesi spin berhasil dibuat (aktif 5 menit).',
        );
      } else {
        setState(() {
          _errorMessage = response.data['message']?.toString() ?? 'Gagal membuat kode spin.';
          _isSubmitting = false;
        });
      }
    } on DioException catch (e) {
      setState(() {
        _errorMessage = e.response?.data?['message']?.toString() ?? 'Gagal membuat kode spin.';
        _isSubmitting = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Terjadi kesalahan: $e';
        _isSubmitting = false;
      });
    }
  }

  Future<void> _revokeSession() async {
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final response = await _apiService.post(
        ApiConstants.revokeSpinSession,
        data: {'customer_id': widget.customer.id},
      );
      if (response.statusCode == 200 && response.data['success'] == true) {
        _countdownTimer?.cancel();
        HapticFeedback.lightImpact();
        setState(() {
          _activeSession = null;
          _remainingSeconds = 0;
          _isSubmitting = false;
        });
        AppSnackbar.info(
          'Sesi Dibatalkan',
          response.data['message']?.toString() ?? 'Sesi spin aktif berhasil dibatalkan.',
        );
      } else {
        setState(() {
          _errorMessage = response.data['message']?.toString() ?? 'Gagal membatalkan sesi spin.';
          _isSubmitting = false;
        });
      }
    } on DioException catch (e) {
      setState(() {
        _errorMessage = e.response?.data?['message']?.toString() ?? 'Gagal membatalkan sesi spin.';
        _isSubmitting = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Terjadi kesalahan: $e';
        _isSubmitting = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final code = _activeSession?['code']?.toString() ?? '';
    final isUnlocked = _activeSession?['is_unlocked'] == true;
    final spinsCount = (_activeSession?['spins_count'] as num?)?.toInt() ?? 0;

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      backgroundColor: AppColors.card(context),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft(context),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      Icons.casino_rounded,
                      color: AppColors.accent(context),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Sesi Spin Wheel',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textMain(context),
                          ),
                        ),
                        Text(
                          '${widget.customer.displayName} • $_pointsBalance Poin',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSub(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: AppColors.textSub(context)),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else ...[
                if (_errorMessage != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.dangerBg(context),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppColors.danger.withAlpha(80)),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.danger,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (_activeSession != null && code.isNotEmpty) ...[
                  // Active 6-digit Spin Code Card
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppColors.sandBg(context),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.accent(context).withAlpha(60), width: 1.5),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'KODE SESI SPIN (5 MENIT)',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: AppColors.accent(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        SelectableText(
                          code,
                          style: TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 6,
                            color: AppColors.accent(context),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(Icons.timer_outlined, size: 15, color: AppColors.accentDark(context)),
                            const SizedBox(width: 4),
                            Text(
                              _formatCountdown(_remainingSeconds),
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: AppColors.accentDark(context),
                              ),
                            ),
                            if (isUnlocked) ...[
                              const SizedBox(width: 8),
                              Text(
                                '• ${spinsCount}x spin',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: AppColors.textSub(context),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: code));
                            HapticFeedback.selectionClick();
                            AppSnackbar.success('Disalin', 'Kode spin $code berhasil disalin.');
                          },
                          icon: const Icon(Icons.copy_rounded, size: 16),
                          label: const Text('Salin Kode'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.accent(context),
                            side: BorderSide(color: AppColors.accent(context)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton.icon(
                          onPressed: _isSubmitting ? null : _revokeSession,
                          icon: const Icon(Icons.block_rounded, size: 16),
                          label: const Text('Batalkan'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.danger,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ] else ...[
                  // No active session (Clean & Minimal)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    decoration: BoxDecoration(
                      color: AppColors.surface(context),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Biaya per Spin',
                              style: TextStyle(fontSize: 12.5, color: AppColors.textSub(context)),
                            ),
                            Text(
                              '$_spinCostPoints Poin',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textMain(context),
                              ),
                            ),
                          ],
                        ),
                        if (!_canSpin) ...[
                          const SizedBox(height: 6),
                          Text(
                            'Poin belum cukup ($_pointsBalance / $_spinCostPoints poin)',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: AppColors.danger,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    onPressed: (_canSpin && !_isSubmitting) ? _generateSession : null,
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.vpn_key_rounded, size: 18),
                    label: Text(_isSubmitting ? 'Membuat Kode...' : 'Buat Kode Spin (5 Menit)'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentFill(context),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}
