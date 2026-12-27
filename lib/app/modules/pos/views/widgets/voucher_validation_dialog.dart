import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_snackbar.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../../../data/models/customer_model.dart';
import '../../../../data/providers/api_provider.dart';
import '../../controllers/cart_controller.dart';
import '../../controllers/pos_controller.dart';

class VoucherValidationDialog extends StatefulWidget {
  final CustomerModel? customer;

  const VoucherValidationDialog({
    super.key,
    this.customer,
  });

  static Future<void> show(
    BuildContext context, {
    CustomerModel? customer,
  }) {
    return showDialog(
      context: context,
      builder: (_) => VoucherValidationDialog(customer: customer),
    );
  }

  @override
  State<VoucherValidationDialog> createState() => _VoucherValidationDialogState();
}

class _VoucherValidationDialogState extends State<VoucherValidationDialog> {
  final ApiProvider _apiService = Get.find<ApiProvider>();
  final CartController _cartController = Get.find<CartController>();
  final TextEditingController _codeController = TextEditingController();

  bool _isLoading = false;
  bool _isRedeemingMerch = false;
  String? _errorMessage;
  Map<String, dynamic>? _validatedVoucher;

  @override
  void dispose() {
    _codeController.dispose();
    super.dispose();
  }

  Future<void> _validateVoucher() async {
    final activeCustomer = widget.customer ?? _cartController.selectedCustomer.value;
    if (activeCustomer == null) {
      setState(() {
        _errorMessage = 'Pilih member pemilik voucher terlebih dahulu sebelum mengecek voucher.';
        _validatedVoucher = null;
      });
      return;
    }

    final raw = _codeController.text.replaceAll(' ', '').trim().toUpperCase().replaceFirst(RegExp(r'^VCR-?'), '');
    if (raw.isEmpty) {
      setState(() {
        _errorMessage = 'Masukkan kode voucher terlebih dahulu.';
        _validatedVoucher = null;
      });
      return;
    }
    final code = 'VCR-$raw';

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _validatedVoucher = null;
    });

    try {
      final cartItems = _cartController.items
          .map((item) => {
                'id': item.product.id,
                'quantity': item.quantity,
                'price': item.product.price,
              })
          .toList();

      final response = await _apiService.post(
        ApiConstants.validateVoucher,
        data: {
          'code': code,
          'customer_id': activeCustomer.id,
          'subtotal': _cartController.subtotal,
          'cart': cartItems,
        },
      );

      if (response.statusCode == 200 && response.data['valid'] == true) {
        HapticFeedback.mediumImpact();
        setState(() {
          _validatedVoucher = response.data['data'] as Map<String, dynamic>?;
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage = response.data['message']?.toString() ?? 'Voucher tidak valid.';
          _isLoading = false;
        });
      }
    } on DioException catch (e) {
      setState(() {
        _errorMessage = e.response?.data?['message']?.toString() ?? 'Voucher tidak valid atau kadaluarsa.';
        _isLoading = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Terjadi kesalahan: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _redeemMerchandise(Map<String, dynamic> v) async {
    final code = v['code']?.toString() ?? '';
    if (code.isEmpty) return;

    setState(() {
      _isRedeemingMerch = true;
      _errorMessage = null;
    });

    try {
      final response = await _apiService.post(
        ApiConstants.redeemMerchandiseVoucher,
        data: {
          'code': code,
          if (widget.customer != null) 'customer_id': widget.customer!.id,
        },
      );

      if (response.statusCode == 200 && response.data['success'] == true) {
        HapticFeedback.heavyImpact();
        if (!mounted) return;
        Navigator.of(context).pop();
        AppSnackbar.success(
          'Hadiah Diserahkan',
          response.data['message']?.toString() ??
              'Hadiah ${v['title'] ?? ''} berhasil diserahkan & voucher ditandai terpakai.',
        );
      } else {
        setState(() {
          _errorMessage = response.data['message']?.toString() ?? 'Gagal mengklaim hadiah.';
          _isRedeemingMerch = false;
        });
      }
    } on DioException catch (e) {
      setState(() {
        _errorMessage = e.response?.data?['message']?.toString() ?? 'Gagal memproses klaim hadiah.';
        _isRedeemingMerch = false;
      });
    } catch (e) {
      setState(() {
        _errorMessage = 'Terjadi kesalahan: $e';
        _isRedeemingMerch = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = _validatedVoucher;
    final discountAmount = (v?['discount_amount'] as num?)?.toDouble() ?? 0;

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
                      Icons.confirmation_number_rounded,
                      color: AppColors.accent(context),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Validasi Voucher',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textMain(context),
                      ),
                    ),
                  ),
                  IconButton(
                    icon: Icon(Icons.close_rounded, color: AppColors.textSub(context)),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // Input Kode Voucher (Pixel-Perfect Same Height 48px)
              SizedBox(
                height: 48,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _codeController,
                        autofocus: true,
                        expands: true,
                        maxLines: null,
                        minLines: null,
                        keyboardType: TextInputType.number,
                        textAlignVertical: TextAlignVertical.center,
                        inputFormatters: [
                          TextInputFormatter.withFunction((oldValue, newValue) {
                            final stripped = newValue.text
                                .toUpperCase()
                                .replaceFirst(RegExp(r'^VCR\s*-?\s*'), '')
                                .replaceAll(RegExp(r'[^0-9]'), '');
                            final limited = stripped.length > 6
                                ? stripped.substring(0, 6)
                                : stripped;
                            return TextEditingValue(
                              text: limited,
                              selection: TextSelection.collapsed(
                                offset: limited.length,
                              ),
                            );
                          }),
                        ],
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          letterSpacing: 1.5,
                        ),
                        decoration: InputDecoration(
                          prefixText: 'VCR - ',
                          prefixStyle: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: AppColors.accent(context),
                            letterSpacing: 0.8,
                          ),
                          hintText: '482910',
                          hintStyle: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 1.5,
                            color: AppColors.textMuted,
                          ),
                          filled: true,
                          fillColor: AppColors.surface(context),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 18),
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
                            borderSide: BorderSide(color: AppColors.accent(context), width: 1.5),
                          ),
                        ),
                        onSubmitted: (_) => _validateVoucher(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: _isLoading ? null : _validateVoucher,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppColors.accentFill(context),
                          foregroundColor: Colors.white,
                          elevation: 0,
                          minimumSize: const Size(76, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        child: _isLoading
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Text(
                                'Cek',
                                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                              ),
                      ),
                    ),
                  ],
                ),
              ),

              if (_errorMessage != null) ...[
                const SizedBox(height: 12),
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
              ],

              if (v != null) ...[
                const SizedBox(height: 14),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.accentSoft(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.accent(context).withAlpha(100)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            v['type'] == 'merchandise'
                                ? Icons.card_giftcard_rounded
                                : v['type'] == 'free_product'
                                    ? Icons.local_cafe_rounded
                                    : Icons.verified_rounded,
                            size: 18,
                            color: AppColors.accent(context),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              v['title']?.toString() ?? 'Voucher Valid',
                              style: TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.accent(context),
                              ),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                            decoration: BoxDecoration(
                              color: AppColors.card(context),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: AppColors.accent(context).withAlpha(80)),
                            ),
                            child: Text(
                              v['type'] == 'merchandise'
                                  ? 'Hadiah Fisik'
                                  : v['type'] == 'free_product'
                                      ? 'Gratis Produk'
                                      : 'Diskon',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: AppColors.accent(context),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      _infoRow('Kode', v['code']?.toString() ?? '-'),
                      if (v['owner_name'] != null)
                        _infoRow('Pemilik', '${v['owner_name']} (${v['owner_phone'] ?? '-'})'),
                      if (v['product_name'] != null)
                        _infoRow('Produk Gratis', v['product_name'].toString()),
                      if (v['type'] != 'merchandise' && discountAmount > 0)
                        _infoRow('Nilai Potongan', CurrencyFormatter.format(discountAmount)),
                      if (v['expires_at_formatted'] != null)
                        _infoRow('Berlaku s/d', v['expires_at_formatted'].toString()),
                      if (v['type'] == 'merchandise') ...[
                        const SizedBox(height: 6),
                        Text(
                          'Serahkan hadiah fisik ke pelanggan lalu tekan tombol di bawah. Tidak perlu membuat transaksi kasir.',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: AppColors.textSub(context),
                            height: 1.3,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        height: 44,
                        child: v['type'] == 'merchandise'
                            ? ElevatedButton.icon(
                                onPressed: _isRedeemingMerch ? null : () => _redeemMerchandise(v),
                                icon: _isRedeemingMerch
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(Icons.card_giftcard_rounded, size: 18),
                                label: Text(
                                  _isRedeemingMerch
                                      ? 'Memproses Klaim...'
                                      : 'Serahkan Hadiah & Tandai Terpakai',
                                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.accentFill(context),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              )
                            : ElevatedButton.icon(
                                onPressed: () {
                                  final code = v['code']?.toString() ?? _codeController.text.trim().toUpperCase();
                                  final title = v['title']?.toString() ?? 'Voucher Digital';
                                  final type = v['type']?.toString() ?? 'discount_nominal';
                                  final productId = (v['product_id'] as num?)?.toInt();
                                  final productPrice = (v['product_price'] as num?)?.toDouble() ?? 0;

                                  // Jika voucher free_product & produknya belum ada di keranjang, otomatis tambahkan 1x
                                  if (type == 'free_product' && productId != null) {
                                    final alreadyInCart = _cartController.items.any((i) => i.product.id == productId);
                                    if (!alreadyInCart && Get.isRegistered<PosController>()) {
                                      final posController = Get.find<PosController>();
                                      final targetProduct = posController.products.firstWhereOrNull((p) => p.id == productId);
                                      if (targetProduct != null) {
                                        _cartController.addItem(targetProduct, quantity: 1);
                                      }
                                    }
                                  }

                                  final effectiveDiscount = discountAmount > 0 ? discountAmount : productPrice;
                                  final voucherValue = (v['value'] as num?)?.toDouble() ?? 0.0;
                                  _cartController.applyVoucher(
                                    code: code,
                                    title: title,
                                    discountAmount: effectiveDiscount,
                                    type: type,
                                    productId: productId,
                                    percent: type == 'discount_percent' ? voucherValue : 0.0,
                                  );
                                  HapticFeedback.mediumImpact();
                                  Navigator.of(context).pop();
                                },
                                icon: const Icon(Icons.check_circle_outline_rounded, size: 18),
                                label: Text(
                                  (v['type'] == 'free_product' &&
                                          v['product_id'] != null &&
                                          !_cartController.items.any((i) => i.product.id == (v['product_id'] as num).toInt()))
                                      ? 'Tambah ${v['product_name'] ?? 'Produk'} (Gratis)'
                                      : 'Gunakan Voucher',
                                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.accentFill(context),
                                  foregroundColor: Colors.white,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                      ),
                    ],
                  ),
                ),
              ],
              if (_cartController.hasVoucher && v == null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.sandBg(context),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.accent(context).withAlpha(80)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          'Terpasang: ${_cartController.appliedVoucherCode.value}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.accent(context),
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: () {
                          _cartController.clearVoucher();
                          Navigator.of(context).pop();
                        },
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.danger,
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Lepas',
                          style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _infoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 12, color: AppColors.textSub(context)),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppColors.textMain(context),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
