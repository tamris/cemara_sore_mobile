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
  final CustomerModel? customer;

  const SpinSessionDialog({
    super.key,
    this.customer,
  });

  static Future<void> show(
    BuildContext context, {
    CustomerModel? customer,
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
  final TextEditingController _searchController = TextEditingController();
  Timer? _searchDebounce;

  CustomerModel? _selectedCustomer;
  List<CustomerModel> _members = [];
  bool _isSearchingMembers = false;

  bool _isLoading = false;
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
    _selectedCustomer = widget.customer;
    if (_selectedCustomer != null) {
      _pointsBalance = _selectedCustomer!.pointsBalance;
      _fetchActiveSession();
    } else {
      _loadMembers();
    }
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _searchDebounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMembers([String query = '']) async {
    setState(() {
      _isSearchingMembers = true;
      _errorMessage = null;
    });
    try {
      final clean = query.trim();
      final response = clean.length >= 2
          ? await _apiService.get(
              ApiConstants.customerSearch,
              queryParameters: {'query': clean},
            )
          : await _apiService.get(ApiConstants.customers);

      if (response.statusCode == 200 && response.data['success'] == true) {
        final raw = response.data['data'] as List? ?? [];
        setState(() {
          _members = raw
              .map((e) => CustomerModel.fromJson(e as Map<String, dynamic>))
              .toList();
          _isSearchingMembers = false;
        });
      } else {
        setState(() => _isSearchingMembers = false);
      }
    } catch (_) {
      setState(() => _isSearchingMembers = false);
    }
  }

  void _onSearchChanged(String val) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      _loadMembers(val);
    });
  }

  void _selectCustomer(CustomerModel member) {
    HapticFeedback.selectionClick();
    setState(() {
      _selectedCustomer = member;
      _pointsBalance = member.pointsBalance;
      _activeSession = null;
      _remainingSeconds = 0;
      _errorMessage = null;
    });
    _fetchActiveSession();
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
    final customer = _selectedCustomer;
    if (customer == null) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final response = await _apiService.get(
        ApiConstants.activeSpinSession(customer.id),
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
    final customer = _selectedCustomer;
    if (customer == null) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final response = await _apiService.post(
        ApiConstants.generateSpinSession,
        data: {'customer_id': customer.id},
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
    final customer = _selectedCustomer;
    if (customer == null) return;
    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });
    try {
      final response = await _apiService.post(
        ApiConstants.revokeSpinSession,
        data: {'customer_id': customer.id},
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
                      Icons.key_rounded,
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
                          _selectedCustomer != null
                              ? '${_selectedCustomer!.displayName} • $_pointsBalance Poin'
                              : 'Pilih member untuk buat kode 6 digit',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSub(context),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.customer == null && _selectedCustomer != null)
                    TextButton(
                      onPressed: () {
                        _countdownTimer?.cancel();
                        setState(() {
                          _selectedCustomer = null;
                          _activeSession = null;
                          _errorMessage = null;
                        });
                        if (_members.isEmpty) _loadMembers();
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.accent(context),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      child: const Text(
                        'Ganti',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: AppColors.textSub(context)),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              if (_selectedCustomer == null) ...[
                TextField(
                  controller: _searchController,
                  autofocus: true,
                  onChanged: _onSearchChanged,
                  decoration: InputDecoration(
                    hintText: 'Cari nama atau nomor WA member...',
                    prefixIcon: Icon(Icons.search_rounded, size: 18, color: AppColors.textSub(context)),
                    filled: true,
                    fillColor: AppColors.surface(context),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: AppColors.border(context)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: AppColors.border(context)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide(color: AppColors.accent(context), width: 1.4),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 260),
                    child: _isSearchingMembers
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: CircularProgressIndicator(
                              strokeWidth: 2.5,
                              color: AppColors.accent(context),
                            ),
                          ),
                        )
                      : _members.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Text(
                                  'Member tidak ditemukan.',
                                  style: TextStyle(fontSize: 12.5, color: AppColors.textSub(context)),
                                ),
                              ),
                            )
                          : ListView.separated(
                              shrinkWrap: true,
                              itemCount: _members.length,
                              separatorBuilder: (_, __) => const SizedBox(height: 6),
                              itemBuilder: (context, index) {
                                final m = _members[index];
                                return Material(
                                  color: AppColors.surface(context),
                                  borderRadius: BorderRadius.circular(10),
                                  child: InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => _selectCustomer(m),
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: AppColors.border(context)),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  m.displayName,
                                                  style: TextStyle(
                                                    fontSize: 13,
                                                    fontWeight: FontWeight.bold,
                                                    color: AppColors.textMain(context),
                                                  ),
                                                ),
                                                Text(
                                                  m.formattedPhone,
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    color: AppColors.textSub(context),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                            decoration: BoxDecoration(
                                              color: AppColors.accentSoft(context),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              '${m.pointsBalance} Poin',
                                              style: TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: AppColors.accent(context),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                  ),
                ),
              ] else if (_isLoading)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 28),
                  child: Center(child: CircularProgressIndicator()),
                )
              else
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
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
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
