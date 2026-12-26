import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../controllers/cart_controller.dart';
import '../../controllers/pos_controller.dart';

import '../../../shift/controllers/shift_controller.dart';
import '../../../shift/views/shift_dialogs.dart';
import 'member_selector_modal.dart';
import 'spin_session_dialog.dart';
import 'voucher_validation_dialog.dart';

class PaymentModalView extends StatefulWidget {
  const PaymentModalView({super.key});

  static Future<void> show(BuildContext context) async {
    // 1. Periksa apakah kasir sudah membuka shift aktif sebelum bayar
    if (Get.isRegistered<ShiftController>()) {
      final shiftCtrl = Get.find<ShiftController>();
      if (!shiftCtrl.hasActiveShift.value) {
        final opened = await ShiftDialogs.showStartShiftDialog(context);
        if (!opened) return; // Kasir membatalkan buka shift -> jangan tampilkan pembayaran
      }
    }

    if (!context.mounted) return;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const PaymentModalView(),
    );
  }

  @override
  State<PaymentModalView> createState() => _PaymentModalViewState();
}

class _PaymentModalViewState extends State<PaymentModalView> {
  final CartController cartController = Get.find<CartController>();
  final PosController posController = Get.find<PosController>();
  Worker? _pointsWorker;
  late TextEditingController _paidInputController;

  @override
  void initState() {
    super.initState();
    // Jika total tagihan Rp 0 (misal penukaran voucher produk gratis tanpa menu lain), langsung set 'cash'
    // agar kasir bisa menyelesaikan transaksi Rp 0 dalam 1 klik.
    // Jika total > 0, jangan pre-select agar kasir wajib memilih (mencegah salah input Tunai vs QRIS).
    cartController.paymentMethod.value = cartController.grandTotal <= 0 ? 'cash' : '';
    // Default selalu uang pas saat membuka modal pembayaran
    cartController.setPaidAmount(cartController.grandTotal);
    _paidInputController = TextEditingController(
      text: CurrencyFormatter.formatWithoutSymbol(cartController.grandTotal),
    );

    // Otomatis sinkronkan uang yang diterima ke uang pas setiap kali penukaran poin diubah/diterapkan
    _pointsWorker = ever(cartController.redeemPoints, (_) {
      if (mounted) {
        cartController.setPaidAmount(cartController.grandTotal);
        _paidInputController.text = CurrencyFormatter.formatWithoutSymbol(cartController.grandTotal);
        setState(() {});
      }
    });
  }

  @override
  void dispose() {
    _pointsWorker?.dispose();
    _paidInputController.dispose();
    super.dispose();
  }

  /// Generator Rekomendasi Uang Cepat Pintar (Selalu >= Total Tagihan)
  List<double> _getSmartCashSuggestions(double total) {
    if (total <= 0) return [10000, 20000, 50000];

    final Set<double> suggestions = {};

    // Daftar pecahan uang rupiah yang umum
    final List<double> standardNotes = [
      10000,
      20000,
      50000,
      100000,
      150000,
      200000,
      250000,
      300000,
      400000,
      500000,
      1000000,
    ];

    // 1. Pembulatan 10k terdekat
    if (total % 10000 != 0) {
      suggestions.add(((total ~/ 10000) + 1) * 10000.0);
    }
    // 2. Pembulatan 50k terdekat
    if (total % 50000 != 0) {
      suggestions.add(((total ~/ 50000) + 1) * 50000.0);
    }
    // 3. Pembulatan 100k terdekat
    if (total % 100000 != 0) {
      suggestions.add(((total ~/ 100000) + 1) * 100000.0);
    }

    // 4. Tambahkan pecahan standar yang lebih besar dari total
    for (final note in standardNotes) {
      if (note > total) {
        suggestions.add(note);
      }
    }

    final sorted = suggestions.where((s) => s > total).toList()..sort();

    // Ambil 3 rekomendasi nominal tercepat
    return sorted.take(3).toList();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      height: MediaQuery.of(context).size.height * 0.9,
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: Column(
        children: [
          // Handle Bar
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border(context),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Pembayaran Transaksi',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMain(context),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Get.back(),
              ),
            ],
          ),
          const Divider(height: 1),

          Expanded(
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const SizedBox(height: 16),

                  // Total Tagihan Banner
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft(context),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppColors.primaryLight.withAlpha(102)),
                    ),
                    child: Column(
                      children: [
                        Text(
                          'TOTAL TAGIHAN',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.accentDark(context),
                            letterSpacing: 1.0,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Obx(() => Column(
                              children: [
                                Text(
                                  CurrencyFormatter.format(cartController.grandTotal),
                                  style: TextStyle(
                                    fontSize: 26,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.accentDark(context),
                                  ),
                                ),
                                if (cartController.takeawayFee > 0) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    'Termasuk Biaya Take Away +${CurrencyFormatter.format(cartController.takeawayFee)}',
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.warningDark,
                                    ),
                                  ),
                                ],
                              ],
                            )),
                      ],
                    ),
                  ),

                  // Member & Loyalty Status Bar in Payment Screen
                  Obx(() {
                    final customer = cartController.selectedCustomer.value;

                    if (customer == null) {
                      return Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () async {
                            await MemberSelectorModal.show(context);
                            cartController.setPaidAmount(cartController.grandTotal);
                            _paidInputController.text = CurrencyFormatter.formatWithoutSymbol(cartController.grandTotal);
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: AppColors.surface(context),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppColors.border(context)),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  children: [
                                    Icon(Icons.card_membership_rounded, size: 16, color: AppColors.accent(context)),
                                    SizedBox(width: 8),
                                    Text(
                                      'Member: Non-Member (Umum)',
                                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppColors.textMain(context)),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    Text(
                                      '+ Tambah Member',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.accent(context)),
                                    ),
                                    SizedBox(width: 2),
                                    Icon(Icons.chevron_right, size: 14, color: AppColors.accent(context)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }

                    return Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppColors.accentSoft(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.primaryLight.withAlpha(120)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: AppColors.warningBg(context),
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.stars_rounded, size: 16, color: Colors.amber),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'Member: ${customer.displayName}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textMain(context)),
                                        ),
                                        Text(
                                          'Saldo: ${customer.pointsBalance} Poin • Tukar via Spin Wheel',
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: AppColors.textSub(context),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextButton.icon(
                                  onPressed: () {
                                    SpinSessionDialog.show(context, customer: customer);
                                  },
                                  icon: const Icon(Icons.casino_rounded, size: 14),
                                  label: const Text(
                                    'Spin',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppColors.accent(context),
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () {
                                    VoucherValidationDialog.show(context, customer: customer);
                                  },
                                  icon: const Icon(Icons.confirmation_number_rounded, size: 14),
                                  label: const Text(
                                    'Voucher',
                                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                                  ),
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppColors.accentDark(context),
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                                    minimumSize: Size.zero,
                                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                  const SizedBox(height: 18),

                  // Pilihan Metode Pembayaran (3 Kartu Sama Rata)
                  Text(
                    'Pilih Metode Pembayaran:',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textMain(context),
                    ),
                  ),
                  const SizedBox(height: 10),

                  Obx(() {
                    return Row(
                      children: [
                        _buildMethodCard('cash', 'Tunai', Icons.payments_outlined),
                        const SizedBox(width: 8),
                        _buildMethodCard('qris', 'QRIS', Icons.qr_code_scanner_rounded),
                        const SizedBox(width: 8),
                        _buildMethodCard('transfer', 'Transfer', Icons.account_balance_outlined),
                      ],
                    );
                  }),
                  const SizedBox(height: 20),

                  // Bagian Khusus Tunai (Cash Presets & Kembalian)
                  Obx(() {
                    if (cartController.paymentMethod.value != 'cash') {
                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppColors.surface(context),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppColors.border(context)),
                        ),
                        child: Row(
                          children: [
                            Icon(Icons.info_outline_rounded, color: AppColors.accentDark(context), size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Pembayaran non-tunai (${cartController.paymentMethod.value.toUpperCase()}) akan diverifikasi secara pas/lunas tanpa uang kembalian.',
                                style: TextStyle(fontSize: 12, color: AppColors.textSub(context), height: 1.3),
                              ),
                            ),
                          ],
                        ),
                      );
                    }

                    final grandTotal = cartController.grandTotal;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Uang Yang Diterima Kasir:',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textMain(context),
                          ),
                        ),
                        const SizedBox(height: 8),

                        // Input Nominal Diterima
                        TextField(
                          controller: _paidInputController,
                          keyboardType: TextInputType.number,
                          inputFormatters: [
                            FilteringTextInputFormatter.digitsOnly,
                            CurrencyInputFormatter(),
                          ],
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textMain(context),
                          ),
                          decoration: InputDecoration(
                            prefixIcon: Padding(
                              padding: EdgeInsets.symmetric(horizontal: 14),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.payments_rounded, color: AppColors.accent(context), size: 22),
                                  SizedBox(width: 8),
                                  Text(
                                    'Rp',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.accentDark(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0),
                            suffixIcon: IconButton(
                              icon: const Icon(Icons.clear_rounded, size: 18),
                              onPressed: () {
                                HapticFeedback.lightImpact();
                                _paidInputController.clear();
                                cartController.setPaidAmount(0);
                              },
                            ),
                          ),
                          onChanged: (val) {
                            final raw = val.replaceAll(RegExp(r'[^0-9]'), '');
                            cartController.setPaidAmount(double.tryParse(raw) ?? 0);
                          },
                        ),
                        const SizedBox(height: 12),

                        // Preset Uang Pas & Rekomendasi Cepat Dinamis (4 Tombol Sama Rata)
                        _buildQuickCashRow(grandTotal),
                        const SizedBox(height: 16),

                        // Kembalian Box Dinamis (Kurang Bayar / Uang Pas / Kembalian Kasir)
                        _buildCashChangeBox(),
                      ],
                    );
                  }),
                ],
              ),
            ),
          ),

          // Tombol Proses Transaksi
          const SizedBox(height: 12),
          Obx(() {
            final method = cartController.paymentMethod.value;
            final hasMethod = method.isNotEmpty;
            final isCash = method == 'cash';
            final isCashEnough = cartController.paidAmount.value >= cartController.grandTotal;
            final canProceed = hasMethod && (!isCash || isCashEnough);

            return SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton(
                onPressed: (canProceed && !cartController.isProcessing.value)
                    ? () async {
                        HapticFeedback.mediumImpact();
                        await cartController.processCheckout(
                          context: context,
                          onBeforeShowSuccess: () {
                            if (mounted && Navigator.of(context).canPop()) {
                              Navigator.of(context).pop();
                            }
                          },
                        );
                      }
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentFill(context),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  elevation: 0,
                ),
                child: cartController.isProcessing.value
                    ? const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                          ),
                          SizedBox(width: 10),
                          Text('Memproses Transaksi...', style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold)),
                        ],
                      )
                    : Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(Icons.check_circle_outline_rounded, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            hasMethod
                                ? 'Selesaikan & Bayar (${CurrencyFormatter.format(cartController.grandTotal)})'
                                : 'Pilih Metode Pembayaran',
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
              ),
            );
          }),
        ],
      ),
    );
  }

  /// Kembalian Box dengan 3 status jelas: Kurang Bayar, Uang Pas (Lunas), Kembalian Kasir
  Widget _buildCashChangeBox() {
    final paid = cartController.paidAmount.value;
    final total = cartController.grandTotal;
    final isShort = paid < total;
    final isExact = paid == total;

    final bgColor = isShort ? AppColors.dangerBg(context) : AppColors.accentSoft(context);
    final borderColor = isShort ? AppColors.danger.withAlpha(150) : AppColors.accent(context);
    final textColor = isShort ? AppColors.danger : AppColors.accentDark(context);

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor, width: isExact ? 1.0 : 1.5),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isShort
                    ? Icons.warning_amber_rounded
                    : (isExact ? Icons.check_circle_rounded : Icons.payments_rounded),
                color: textColor,
                size: 20,
              ),
              const SizedBox(width: 8),
              Text(
                isShort
                    ? 'KURANG BAYAR:'
                    : (isExact ? 'UANG PAS (LUNAS):' : 'KEMBALIAN KASIR:'),
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: textColor,
                  letterSpacing: 0.5,
                ),
              ),
            ],
          ),
          Text(
            isShort
                ? CurrencyFormatter.format(total - paid)
                : (isExact ? 'Rp 0' : CurrencyFormatter.format(cartController.changeAmount)),
            style: TextStyle(
              fontSize: isExact ? 16 : 20,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }

  /// Komponen Rekomendasi Uang Cepat (4 Tombol Sama Lebar)
  Widget _buildQuickCashRow(double total) {
    final suggestions = _getSmartCashSuggestions(total);
    final isExactSelected = cartController.paidAmount.value == total;

    return Row(
      children: [
        // 1. Tombol Uang Pas
        Expanded(
          child: _buildCashPresetButton(
            label: 'Uang Pas',
            isSelected: isExactSelected,
            showCheck: true,
            onTap: () {
              cartController.setPaidAmount(total);
              _paidInputController.text = CurrencyFormatter.formatWithoutSymbol(total);
            },
          ),
        ),
        // 2. Tombol Rekomendasi Dinamis
        ...suggestions.map((amount) {
          final isSelected = cartController.paidAmount.value == amount;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.only(left: 6.0),
              child: _buildCashPresetButton(
                label: CurrencyFormatter.format(amount),
                isSelected: isSelected,
                onTap: () {
                  if (isSelected) {
                    // Toggle: jika nominal yang sama diklik lagi, reset kembali ke uang pas
                    cartController.setPaidAmount(total);
                    _paidInputController.text = CurrencyFormatter.formatWithoutSymbol(total);
                  } else {
                    cartController.setPaidAmount(amount);
                    _paidInputController.text = CurrencyFormatter.formatWithoutSymbol(amount);
                  }
                },
              ),
            ),
          );
        }),
      ],
    );
  }

  Widget _buildCashPresetButton({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    bool showCheck = false,
  }) {
    return Material(
      color: isSelected ? AppColors.accentSoft(context) : AppColors.surface(context),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        child: Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: 2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppColors.accent(context) : AppColors.border(context),
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (showCheck && isSelected) ...[
                Icon(Icons.check_circle_rounded, size: 13, color: AppColors.accent(context)),
                const SizedBox(width: 3),
              ],
              Flexible(
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                    color: isSelected ? AppColors.accentDark(context) : AppColors.textMain(context),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMethodCard(String key, String label, IconData icon) {
    final isSelected = cartController.paymentMethod.value == key;
    return Expanded(
      child: Material(
        color: isSelected ? AppColors.accentSoft(context) : AppColors.card(context),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            HapticFeedback.selectionClick();
            cartController.paymentMethod.value = key;
            if (key == 'cash') {
              cartController.setPaidAmount(cartController.grandTotal);
              _paidInputController.text = CurrencyFormatter.formatWithoutSymbol(cartController.grandTotal);
            }
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? AppColors.accent(context) : AppColors.border(context),
                width: isSelected ? 1.5 : 1.0,
              ),
            ),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: Column(
                    children: [
                      Icon(icon, color: isSelected ? AppColors.accent(context) : AppColors.textSub(context), size: 22),
                      const SizedBox(height: 4),
                      Text(
                        label,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                          color: isSelected ? AppColors.accentDark(context) : AppColors.textSub(context),
                        ),
                      ),
                    ],
                  ),
                ),
                if (isSelected)
                  Positioned(
                    top: -4,
                    right: 4,
                    child: Icon(Icons.check_circle_rounded, size: 12, color: AppColors.accent(context)),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
