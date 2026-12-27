import 'dart:math';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../data/models/addon_model.dart';
import '../../../data/models/cart_item_model.dart';
import '../../../data/models/customer_model.dart';
import '../../../data/models/product_model.dart';
import '../../../data/models/printer_profile_model.dart';
import '../../../data/models/open_bill_model.dart';
import '../../../data/providers/api_provider.dart';
import '../../../data/services/storage_service.dart';
import '../../../data/services/offline_sync_service.dart';
import '../../../data/services/esc_pos_printer_service.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/utils/app_snackbar.dart';
import '../../../core/utils/date_formatter.dart';
import 'pos_controller.dart';
import '../views/widgets/payment_success_dialog.dart';
import '../../shift/controllers/shift_controller.dart';
import '../../shift/views/shift_dialogs.dart';
import '../../open_bills/controllers/open_bills_controller.dart';
import '../../transactions/controllers/transactions_controller.dart';

class CartController extends GetxController {
  final ApiProvider _apiProvider = Get.find<ApiProvider>();
  final StorageService _storageService = Get.find<StorageService>();
  final OfflineSyncService _offlineSyncService = Get.find<OfflineSyncService>();
  final EscPosPrinterService _printerService = Get.find<EscPosPrinterService>();

  final RxList<CartItemModel> items = <CartItemModel>[].obs;
  final RxString orderType = 'dine_in'.obs; // 'dine_in', 'take_away', 'delivery'
  final RxString tableNumber = ''.obs;
  final RxString customerName = ''.obs;

  // --- Loyalty & Membership ---
  final Rx<CustomerModel?> selectedCustomer = Rx<CustomerModel?>(null);
  final RxInt redeemPoints = 0.obs;

  final RxDouble discountPercent = 0.0.obs;
  final RxDouble taxPercent = 0.0.obs;
  final RxString paymentMethod = 'cash'.obs; // 'cash', 'qris', 'transfer', 'debit'
  final RxDouble paidAmount = 0.0.obs;

  final Rx<int?> activeOpenBillId = Rx<int?>(null);
  final RxString activeOpenBillInvoice = ''.obs;
  final RxBool isProcessing = false.obs;

  /// Judul deskriptif untuk banner bill yang sedang diedit (Meja / Nama Pelanggan / Invoice)
  String get activeOpenBillTitle {
    final tbl = tableNumber.value.trim();
    final cust = customerName.value.trim();
    final inv = activeOpenBillInvoice.value.trim();

    if (tbl.isNotEmpty && cust.isNotEmpty) {
      final cleanTbl = tbl.replaceFirst(RegExp(r'^(meja|table)\s*', caseSensitive: false), '');
      return 'Meja $cleanTbl • $cust';
    }
    if (tbl.isNotEmpty) {
      final cleanTbl = tbl.replaceFirst(RegExp(r'^(meja|table)\s*', caseSensitive: false), '');
      return 'Meja $cleanTbl';
    }
    if (cust.isNotEmpty) {
      return cust;
    }
    if (inv.isNotEmpty) {
      return inv;
    }
    if (activeOpenBillId.value != null && activeOpenBillId.value! > 0) {
      return '#${activeOpenBillId.value}';
    }
    return '';
  }

  // --- Loyalty & Membership Getters ---
  final RxString appliedVoucherCode = ''.obs;
  final RxString appliedVoucherTitle = ''.obs;
  final RxString appliedVoucherType = ''.obs;
  final RxnInt appliedVoucherProductId = RxnInt();
  final RxDouble appliedVoucherDiscountRaw = 0.0.obs;
  final RxDouble appliedVoucherPercent = 0.0.obs;

  bool get hasVoucher => appliedVoucherCode.value.isNotEmpty;
  String get appliedVoucherSummaryLabel {
    if (!hasVoucher) return '';
    return appliedVoucherType.value == 'free_product'
        ? 'Voucher Produk'
        : 'Voucher Diskon';
  }
  double get voucherDiscountAmount {
    if (!hasVoucher) return 0.0;
    final billBeforeVoucher = max(0.0, subtotal - discountAmount);
    if (billBeforeVoucher <= 0) return 0.0;

    // Untuk voucher free_product, potongan hanya berlaku jika produk target ada di keranjang
    if (appliedVoucherType.value == 'free_product' && appliedVoucherProductId.value != null) {
      final matched = items.where((item) => item.product.id == appliedVoucherProductId.value);
      if (matched.isEmpty) return 0.0;
      return min(matched.first.product.price, billBeforeVoucher);
    }

    // Untuk voucher discount_percent, hitung ulang dinamis mengikuti subtotal keranjang saat ini
    if (appliedVoucherType.value == 'discount_percent' && appliedVoucherPercent.value > 0) {
      final pct = appliedVoucherPercent.value.clamp(0.0, 100.0);
      return (billBeforeVoucher * (pct / 100.0)).roundToDouble();
    }

    return min(appliedVoucherDiscountRaw.value, billBeforeVoucher);
  }

  void applyVoucher({
    required String code,
    required String title,
    required double discountAmount,
    String type = 'discount_nominal',
    int? productId,
    double percent = 0.0,
  }) {
    appliedVoucherCode.value = code.trim().toUpperCase();
    appliedVoucherTitle.value = title;
    appliedVoucherType.value = type;
    appliedVoucherProductId.value = productId;
    appliedVoucherDiscountRaw.value = discountAmount;
    appliedVoucherPercent.value = type == 'discount_percent' ? percent : 0.0;
  }

  void clearVoucher() {
    appliedVoucherCode.value = '';
    appliedVoucherTitle.value = '';
    appliedVoucherType.value = '';
    appliedVoucherProductId.value = null;
    appliedVoucherDiscountRaw.value = 0.0;
    appliedVoucherPercent.value = 0.0;
  }

  bool get hasCustomer => selectedCustomer.value != null;
  int get customerExchangeRate => selectedCustomer.value?.exchangeRate ?? 1000;
  double get pointsDiscountAmount {
    final discount = (redeemPoints.value * customerExchangeRate).toDouble();
    final billBeforePoints = max(0.0, subtotal - discountAmount);
    if (billBeforePoints <= 0) return 0.0;
    return min(discount, billBeforePoints);
  }

  int get maxRedeemablePoints {
    final cust = selectedCustomer.value;
    if (cust == null || cust.pointsBalance <= 0) return 0;
    final rate = cust.exchangeRate > 0 ? cust.exchangeRate : 1000;
    final billBeforePoints = max(0.0, subtotal - discountAmount);
    if (billBeforePoints <= 0) {
      // Jika keranjang belum diisi / subtotal 0, jangan kunci ke 0 agar kasir tetap bisa memilih poin & testing
      return cust.pointsBalance;
    }
    final maxPointsCoveringTotal = (billBeforePoints / rate).floor();
    return min(cust.pointsBalance, maxPointsCoveringTotal);
  }

  final RxString taxName = 'Pajak'.obs;
  final RxString taxMode = 'exclude'.obs;
  final RxDouble takeawayFeeConfig = 0.0.obs;

  void applyTaxSettings({
    required bool enabled,
    required String name,
    required double rate,
    required String mode,
    double takeawayFee = 0.0,
  }) {
    taxPercent.value = enabled ? rate : 0.0;
    taxName.value = name.isNotEmpty ? name : 'Pajak';
    taxMode.value = mode.isNotEmpty ? mode : 'exclude';
    takeawayFeeConfig.value = takeawayFee > 0 ? takeawayFee : 0.0;
  }

  // --- Kalkulasi Realtime ---
  double get subtotal => items.fold(0.0, (sum, item) => sum + item.subtotal);
  double get discountAmount => (subtotal * discountPercent.value) / 100.0;
  double get takeawayFee =>
      (orderType.value == 'take_away' && items.isNotEmpty && takeawayFeeConfig.value > 0)
          ? takeawayFeeConfig.value
          : 0.0;
  double get taxAmount {
    final taxableBase = max(0.0, subtotal - discountAmount - pointsDiscountAmount - voucherDiscountAmount);
    if (taxPercent.value <= 0 || taxableBase <= 0) return 0.0;
    if (taxMode.value == 'include') {
      return (taxableBase - (taxableBase / (1.0 + taxPercent.value / 100.0))).roundToDouble();
    }
    return ((taxableBase * taxPercent.value) / 100.0).roundToDouble();
  }
  double get grandTotal {
    final base = max(0.0, subtotal - discountAmount - pointsDiscountAmount - voucherDiscountAmount);
    final withTax = taxMode.value == 'include' ? base : base + taxAmount;
    return withTax + takeawayFee;
  }
  double get changeAmount => (paymentMethod.value == 'cash') ? max(0.0, paidAmount.value - grandTotal) : 0.0;
  int get totalItemsCount => items.fold(0, (sum, item) => sum + item.quantity);
  bool get isCartEmpty => items.isEmpty;

  /// Tambah item ke keranjang (dengan custom gula, es, catatan, dan add-ons)
  void addItem(
    ProductModel product, {
    int quantity = 1,
    String sugarLevel = 'Normal',
    String iceLevel = 'Normal Ice',
    String notes = '',
    List<AddonModel> addons = const [],
  }) {
    final newItem = CartItemModel(
      product: product,
      quantity: quantity,
      sugarLevel: sugarLevel,
      iceLevel: iceLevel,
      notes: notes,
      addons: addons,
    );

    // Cek apakah item dengan konfigurasi yang sama persis sudah ada di keranjang
    final existingIndex = items.indexWhere((item) => item.itemKey == newItem.itemKey);
    if (existingIndex != -1) {
      items[existingIndex].quantity += quantity;
      items.refresh();
    } else {
      items.add(newItem);
    }
  }

  /// Tambah kuantitas item
  void increaseQuantity(int index) {
    if (index >= 0 && index < items.length) {
      items[index].quantity++;
      items.refresh();
    }
  }

  /// Kurangi kuantitas item
  void decreaseQuantity(int index) {
    if (index >= 0 && index < items.length) {
      if (items[index].quantity > 1) {
        items[index].quantity--;
        items.refresh();
      } else {
        removeItem(index);
      }
    }
  }

  /// Hapus item dari keranjang
  void removeItem(int index) {
    if (index >= 0 && index < items.length) {
      items.removeAt(index);
    }
  }

  /// Perbarui kustomisasi/kuantitas item yang sudah ada di keranjang
  void updateItem(int index, CartItemModel updatedItem) {
    if (index >= 0 && index < items.length) {
      items[index] = updatedItem;
      items.refresh();
    }
  }

  /// Kosongkan seluruh keranjang & reset bill aktif
  void clearCart() {
    items.clear();
    items.refresh();
    discountPercent.value = 0.0;
    if (Get.isRegistered<PosController>()) {
      final s = Get.find<PosController>().cafeSettings.value;
      applyTaxSettings(
        enabled: s.taxEnabled,
        name: s.taxName,
        rate: s.taxRate,
        mode: s.taxMode,
        takeawayFee: s.takeawayFee,
      );
    } else {
      taxPercent.value = 0.0;
    }
    paidAmount.value = 0.0;
    tableNumber.value = '';
    customerName.value = '';
    selectedCustomer.value = null;
    redeemPoints.value = 0;
    clearVoucher();
    activeOpenBillId.value = null;
    activeOpenBillInvoice.value = '';
    orderType.value = 'dine_in';
  }

  /// Hubungkan member ke transaksi kasir
  void selectCustomer(CustomerModel customer) {
    selectedCustomer.value = customer;
    if (customer.name != null && customer.name!.trim().isNotEmpty) {
      customerName.value = customer.name!.trim();
    }
    redeemPoints.value = 0;
  }

  /// Lepaskan member dari transaksi kasir
  void removeCustomer() {
    selectedCustomer.value = null;
    customerName.value = '';
    redeemPoints.value = 0;
    clearVoucher();
  }

  /// Atur jumlah poin yang ingin ditukarkan untuk diskon
  void setRedeemPoints(int points) {
    final maxPts = maxRedeemablePoints;
    if (points > maxPts) {
      redeemPoints.value = maxPts;
    } else if (points < 0) {
      redeemPoints.value = 0;
    } else {
      redeemPoints.value = points;
    }
  }

  /// Batalkan penukaran poin
  void clearRedeemPoints() {
    redeemPoints.value = 0;
  }

  /// Toggle tukar semua poin yang tersedia / batalkan tukar poin
  void toggleMaxRedeem() {
    if (redeemPoints.value > 0) {
      redeemPoints.value = 0;
    } else {
      redeemPoints.value = maxRedeemablePoints;
    }
  }

  /// Set tipe pesanan & nomor meja
  void setOrderDetails({required String type, String? table, String? name}) {
    orderType.value = type;
    tableNumber.value = table ?? '';
    customerName.value = name ?? '';
  }

  /// Set nominal bayar langsung (preset uang pas / quick cash)
  void setPaidAmount(double amount) {
    paidAmount.value = amount;
  }

  /// Muat data dari Open Bill ke dalam keranjang (Resume Bill)
  void loadFromOpenBill(OpenBillModel bill, List<ProductModel> allProducts) {
    clearCart();
    activeOpenBillId.value = bill.id;
    activeOpenBillInvoice.value = bill.invoiceNumber;
    orderType.value = bill.orderType;
    tableNumber.value = bill.tableNumber ?? '';
    customerName.value = bill.customerName ?? '';
    if (bill.customer != null) {
      selectCustomer(bill.customer!);
    }
    discountPercent.value = bill.discount > 0 && bill.subtotal > 0
        ? ((bill.discount / bill.subtotal) * 100).roundToDouble()
        : 0.0;
    // Pertahankan tarif pajak aktif toko dari clearCart() kecuali pajak toko nonaktif namun bill memiliki pajak eksplisit
    final storeTaxEnabled = Get.isRegistered<PosController>() &&
        Get.find<PosController>().cafeSettings.value.taxEnabled;
    if (!storeTaxEnabled) {
      taxPercent.value = bill.tax > 0 && (bill.subtotal - bill.discount) > 0
          ? ((bill.tax / (bill.subtotal - bill.discount)) * 100).roundToDouble()
          : 0.0;
    }

    for (var detail in bill.details) {
      // 1. Cari produk berdasarkan ID yang valid
      ProductModel? matchedProduct;
      if (detail.productId > 0) {
        matchedProduct = allProducts.firstWhereOrNull((p) => p.id == detail.productId);
      }

      // 2. Jika tidak ditemukan berdasarkan ID, cari berdasarkan Nama
      if (matchedProduct == null && detail.name.isNotEmpty) {
        matchedProduct = allProducts.firstWhereOrNull(
          (p) => p.name.trim().toLowerCase() == detail.name.trim().toLowerCase(),
        );
      }

      final finalProduct = matchedProduct ??
          ProductModel(
            id: detail.productId > 0 ? detail.productId : (allProducts.isNotEmpty ? allProducts.first.id : 1),
            categoryId: 0,
            categoryName: 'Menu',
            name: detail.name,
            price: detail.price,
          );

      items.add(CartItemModel(
        product: finalProduct,
        quantity: detail.quantity,
        basePrice: finalProduct.price,
        price: detail.price,
        addons: detail.addons,
        notes: detail.notes ?? '',
      ));
    }
    items.refresh();
  }

  /// Simpan / Tahan Pesanan sebagai Open Bill (Meja / Nama Pelanggan)
  Future<bool> saveOpenBill({BuildContext? context}) async {
    if (isCartEmpty) {
      return false;
    }

    // Periksa apakah shift kasir sudah dibuka
    if (Get.isRegistered<ShiftController>() && context != null) {
      final shiftCtrl = Get.find<ShiftController>();
      if (!shiftCtrl.hasActiveShift.value) {
        final opened = await ShiftDialogs.showStartShiftDialog(context);
        if (!opened) return false; // Kasir membatalkan buka shift
      }
    }

    if (orderType.value == 'dine_in' && tableNumber.value.isEmpty && customerName.value.isEmpty) {
      AppSnackbar.warning('Pilih Meja', 'Silakan pilih Nomor Meja atau isi Nama Pelanggan untuk Simpan Bill.');
      return false;
    }

    isProcessing.value = true;
    final now = DateTime.now();
    final timeStr = '${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';
    final dateStr = DateFormatter.formatDate(now);

    final billId = (activeOpenBillId.value != null && activeOpenBillId.value != 0)
        ? activeOpenBillId.value!
        : -(DateTime.now().millisecondsSinceEpoch % 1000000);

    final offlineOpenBill = {
      'id': billId,
      'invoice_number': 'BILL-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}',
      'order_type': orderType.value,
      'table_number': tableNumber.value.isNotEmpty ? tableNumber.value : null,
      'customer_name': customerName.value.isNotEmpty ? customerName.value : null,
      'total': grandTotal,
      'subtotal': subtotal,
      'discount': discountAmount,
      'tax': taxAmount,
      'discount_percent': discountPercent.value,
      'tax_percent': taxPercent.value,
      'items_count': totalItemsCount,
      'created_at': now.toIso8601String(),
      'time': timeStr,
      'date': dateStr,
      'is_offline': true,
      'details': items.map((e) => {
        'id': 0,
        'product_id': e.product.id,
        'name': e.product.name,
        'quantity': e.quantity,
        'price': e.price,
        'subtotal': e.subtotal,
        'notes': e.fullNotesString,
        'addons': e.addons.map((a) => a.toJson()).toList(),
      }).toList(),
    };

    try {
      if (_storageService.isOfflineToken) {
        await _apiProvider.ensureAuthenticated();
      }

      if (_storageService.isOfflineToken) {
        // Mode Offline: Simpan langsung ke penyimpanan lokal
        await _storageService.saveOfflineOpenBill(offlineOpenBill);
        if (billId > 0) {
          await _storageService.removeCachedServerOpenBill(billId);
        }

        if (Get.isRegistered<PosController>()) {
          final posCtrl = Get.find<PosController>();
          if (tableNumber.value.isNotEmpty) {
            posCtrl.markTableOccupied(tableNumber.value);
          }
          posCtrl.fetchOpenBillsCount();
        }

        if (Get.isRegistered<OpenBillsController>()) {
          Get.find<OpenBillsController>().fetchOpenBills();
        }

        AppSnackbar.warning('Bill Tersimpan (Offline)', 'Pesanan open bill tersimpan di memori kasir (Offline).');
        clearCart();
        return true;
      }

      final payload = {
        'order_type': orderType.value,
        'table_number': tableNumber.value.isNotEmpty ? tableNumber.value : null,
        'customer_name': customerName.value.isNotEmpty ? customerName.value : null,
        if (selectedCustomer.value != null) 'customer_id': selectedCustomer.value!.id,
        if (selectedCustomer.value != null) 'customer_phone': selectedCustomer.value!.phone,
        'discount_percent': discountPercent.value,
        'tax_percent': taxPercent.value,
        'items': items.map((e) => e.toApiJson()).toList(),
        if (activeOpenBillId.value != null && activeOpenBillId.value! > 0)
          'open_bill_id': activeOpenBillId.value,
      };

      final response = await _apiProvider.post(
        ApiConstants.openBills,
        data: payload,
      );

      if (response.data != null && response.data['success'] == true) {
        if (activeOpenBillId.value != null) {
          await _storageService.removeOfflineOpenBill(activeOpenBillId.value!);
        }

        if (Get.isRegistered<PosController>()) {
          final posCtrl = Get.find<PosController>();
          if (tableNumber.value.isNotEmpty) {
            posCtrl.markTableOccupied(tableNumber.value);
          }
          posCtrl.fetchOpenBillsCount();
        }

        if (Get.isRegistered<OpenBillsController>()) {
          Get.find<OpenBillsController>().fetchOpenBills();
        }

        // Auto-print tiket Barista & Dapur di background saat Simpan Open Bill (non-blocking, 0 ms delay)
        final savedInv = (response.data['data'] is Map
                ? response.data['data']['invoice_number']?.toString()
                : null) ??
            (activeOpenBillInvoice.value.isNotEmpty ? activeOpenBillInvoice.value : 'OPEN-BILL');
        final cafeSettings = Get.isRegistered<PosController>()
            ? Get.find<PosController>().cafeSettings.value
            : null;
        final shouldAutoPrintKitchen = cafeSettings?.autoPrintKitchen ?? false;
        final hasBaristaOrKitchenPrinter =
            _printerService.hasPrinterForRole(PrinterRole.barista) ||
            _printerService.hasPrinterForRole(PrinterRole.kitchen) ||
            _printerService.hasPrinterForRole(PrinterRole.captain);
        if (shouldAutoPrintKitchen && hasBaristaOrKitchenPrinter) {
          final kitchenPayload = {
            'header': {
              'shop_name': (cafeSettings?.shopName.isNotEmpty == true)
                  ? cafeSettings!.shopName
                  : 'CEMARA SORE',
            },
            'invoice_number': savedInv,
            'date': DateTime.now().toString().substring(0, 16),
            'order_type': orderType.value,
            'table_number': tableNumber.value.isNotEmpty ? tableNumber.value : null,
            'customer_name': customerName.value.isNotEmpty ? customerName.value : null,
            'cashier_name': _storageService.user?.name ?? 'Kasir',
            'items': items
                .map((e) => {
                      'name': e.product.name,
                      'category_name': e.product.categoryName,
                      if (e.product.station.isNotEmpty) 'station': e.product.station,
                      'quantity': e.quantity,
                      'notes': e.fullNotesString,
                      'addons': e.addons.map((a) => {'name': a.name}).toList(),
                    })
                .toList(),
          };
          Future<void>(() async {
            await _printerService.printBaristaAndKitchenTickets(kitchenPayload);
          });
        }

        AppSnackbar.success('Bill Tersimpan', 'Pesanan open bill meja berhasil disimpan.');
        clearCart();
        return true;
      } else {
        AppSnackbar.danger('Gagal Simpan Bill', response.data['message'] ?? 'Terjadi kesalahan.');
        return false;
      }
    } catch (e) {
      // Hanya fallback ke penyimpanan offline jika benar-benar kendala jaringan / koneksi terputus
      if (!ApiProvider.isNetworkError(e)) {
        AppSnackbar.danger('Gagal Simpan Bill', ApiProvider.getErrorMessage(e));
        return false;
      }

      // Fallback offline saat request jaringan gagal
      await _storageService.saveOfflineOpenBill(offlineOpenBill);
      if (billId > 0) {
        await _storageService.removeCachedServerOpenBill(billId);
      }

      if (Get.isRegistered<PosController>()) {
        final posCtrl = Get.find<PosController>();
        if (tableNumber.value.isNotEmpty) {
          posCtrl.markTableOccupied(tableNumber.value);
        }
        posCtrl.fetchOpenBillsCount();
      }

      if (Get.isRegistered<OpenBillsController>()) {
        Get.find<OpenBillsController>().fetchOpenBills();
      }

      AppSnackbar.warning(
        'Bill Tersimpan (Offline)',
        'Koneksi server terputus. Pesanan meja disimpan di memori kasir (Offline).',
      );
      clearCart();
      return true;
    } finally {
      isProcessing.value = false;
    }
  }

  /// Proses Checkout / Pembayaran Transaksi
  Future<bool> processCheckout({
    BuildContext? context,
    VoidCallback? onBeforeShowSuccess,
  }) async {
    if (isCartEmpty) {
      AppSnackbar.warning('Keranjang Kosong', 'Pilih menu terlebih dahulu untuk checkout.');
      return false;
    }

    if (paymentMethod.value == 'cash' && paidAmount.value < grandTotal) {
      AppSnackbar.warning('Uang Kurang', 'Jumlah bayar kurang dari total tagihan.');
      return false;
    }

    isProcessing.value = true;
    final itemsPayload = items.map((e) => e.toApiJson()).toList();
    final savedTable = tableNumber.value;
    final savedCustomer = customerName.value;
    final savedOpenBillId = activeOpenBillId.value;
    final currentOrderType = orderType.value;
    final currentPaymentMethod = paymentMethod.value;
    final currentPaid = (currentPaymentMethod == 'cash') ? paidAmount.value : grandTotal;
    final currentVoucherCode = hasVoucher ? appliedVoucherCode.value : null;
    final attemptNow = DateTime.now();
    final attemptClientUuid =
        'CHK-${attemptNow.microsecondsSinceEpoch}-${Random().nextInt(99999).toString().padLeft(5, '0')}';

    try {
      final payload = {
        'client_uuid': attemptClientUuid,
        'order_type': currentOrderType,
        'table_number': savedTable.isNotEmpty ? savedTable : null,
        'customer_name': savedCustomer.isNotEmpty ? savedCustomer : null,
        if (selectedCustomer.value != null) 'customer_id': selectedCustomer.value!.id,
        if (selectedCustomer.value != null) 'customer_phone': selectedCustomer.value!.phone,
        'payment_method': currentPaymentMethod,
        'discount_percent': discountPercent.value,
        'tax_percent': taxPercent.value,
        if (takeawayFee > 0) 'takeaway_fee': takeawayFee,
        'paid': currentPaid,
        'items': itemsPayload,
        if (currentVoucherCode != null) 'voucher_code': currentVoucherCode,
        if (activeOpenBillId.value != null) 'open_bill_id': activeOpenBillId.value,
      };

      final response = await _apiProvider.post(
        ApiConstants.checkout,
        data: payload,
        options: _apiProvider.checkoutOptions(),
      );

      if (response.data != null && response.data['success'] == true) {
        final txData = response.data['data'];
        final receiptPayload = response.data['receipt_payload'];

        // Auto print berjalan di background (non-blocking) agar tombol Selesaikan & Bayar
        // langsung menutup modal & menampilkan dialog sukses secara instan tanpa menunggu printer BT.
        final cafeSettings = Get.isRegistered<PosController>()
            ? Get.find<PosController>().cafeSettings.value
            : null;
        final shouldAutoPrintReceipt = cafeSettings?.autoPrintReceipt ?? true;
        final isFromOpenBill = savedOpenBillId != null;
        // Jika checkout berasal dari Open Bill, tiket Barista/Dapur sudah dicetak saat Simpan Bill
        final shouldAutoPrintKitchen =
            !isFromOpenBill && (cafeSettings?.autoPrintKitchen ?? false);

        final isCashPayment = currentPaymentMethod.toLowerCase() == 'cash';
        final shouldOpenDrawer =
            isCashPayment && grandTotal > 0 && _printerService.hasCashDrawerPrinter();

        final capturedKitchenPayload = {
          'header': {
            'shop_name': (cafeSettings?.shopName.isNotEmpty == true)
                ? cafeSettings!.shopName
                : 'CEMARA SORE',
          },
          'invoice_number': (txData is Map ? txData['invoice_number'] : null) ?? 'INV',
          'date': DateTime.now().toString().substring(0, 16),
          'order_type': currentOrderType,
          'table_number': savedTable.isNotEmpty ? savedTable : null,
          'customer_name': savedCustomer.isNotEmpty ? savedCustomer : null,
          'cashier_name': _storageService.user?.name ?? 'Kasir',
          'items': items
              .map((e) => {
                    'name': e.product.name,
                    'category_name': e.product.categoryName,
                    if (e.product.station.isNotEmpty) 'station': e.product.station,
                    'quantity': e.quantity,
                    'notes': e.fullNotesString,
                    'addons': e.addons.map((a) => {'name': a.name}).toList(),
                  })
              .toList(),
        };

        if (receiptPayload != null &&
            (shouldAutoPrintReceipt || shouldAutoPrintKitchen || shouldOpenDrawer)) {
          final dynamic capturedReceiptPayload = receiptPayload;
          Future<void>(() async {
            try {
              if (shouldAutoPrintReceipt &&
                  _printerService.hasPrinterForRole(PrinterRole.customer)) {
                await _printerService.printReceipt(
                  capturedReceiptPayload,
                  triggerCashDrawer: shouldOpenDrawer,
                );
              } else if (shouldOpenDrawer) {
                await _printerService.openCashDrawer();
              }
              final hasBaristaOrKitchenPrinter =
                  _printerService.hasPrinterForRole(PrinterRole.barista) ||
                  _printerService.hasPrinterForRole(PrinterRole.kitchen) ||
                  _printerService.hasPrinterForRole(PrinterRole.captain);
              if (shouldAutoPrintKitchen && hasBaristaOrKitchenPrinter) {
                await _printerService.printBaristaAndKitchenTickets(capturedKitchenPayload);
              }
            } catch (_) {}
          });
        }

        // Bebaskan meja secara instan di memori lokal
        if (Get.isRegistered<PosController>() && savedTable.isNotEmpty) {
          Get.find<PosController>().freeTable(savedTable);
        }

        // Jalankan pembersihan open bill & sinkronisasi background tanpa menahan animasi dialog sukses
        Future<void>(() async {
          await _storageService.removeOpenBillOnCheckout(
            billId: savedOpenBillId,
            tableNumber: savedTable,
            isOfflineCheckout: false,
          );
          if (Get.isRegistered<PosController>()) {
            final posCtrl = Get.find<PosController>();
            posCtrl.fetchOpenBillsCount();
            posCtrl.fetchBootstrap(isSilent: true);
          }
          if (Get.isRegistered<OpenBillsController>()) {
            Get.find<OpenBillsController>().fetchOpenBills();
          }
          if (Get.isRegistered<TransactionsController>()) {
            Get.find<TransactionsController>().fetchTodayTransactions(silent: true);
          }
          if (Get.isRegistered<ShiftController>()) {
            Get.find<ShiftController>().fetchCurrentShift();
          }
        });

        final kitchenItems = items.map((e) => {
          'name': e.product.name,
          'category_name': e.product.categoryName,
          if (e.product.station.isNotEmpty) 'station': e.product.station,
          'quantity': e.quantity,
          'notes': e.fullNotesString,
          'addons': e.addons.map((a) => {'name': a.name}).toList(),
        }).toList();

        final posCtrl = Get.isRegistered<PosController>() ? Get.find<PosController>() : null;
        final cafeName = (posCtrl?.cafeSettings.value.shopName.isNotEmpty == true)
            ? posCtrl!.cafeSettings.value.shopName
            : 'CEMARA SORE';
        final cashierName = _storageService.user?.name ?? 'Kasir';

        // Kitchen Payload untuk cetak struk dapur
        final kitchenPayload = {
          'header': {
            'shop_name': cafeName,
          },
          'invoice_number': txData['invoice_number'] ?? 'INV',
          'date': DateTime.now().toString().substring(0, 16),
          'cashier_name': cashierName,
          'order_type': currentOrderType,
          'table_number': savedTable.isNotEmpty ? savedTable : null,
          'customer_name': savedCustomer.isNotEmpty ? savedCustomer : null,
          'items': kitchenItems,
        };

        // Tampilkan dialog sukses transaksi (gunakan nominal otoritatif dari server jika tersedia)
        final serverTotal = (txData is Map && txData['total'] != null)
            ? (double.tryParse(txData['total'].toString()) ?? grandTotal)
            : grandTotal;
        final serverPaid = (txData is Map && txData['paid'] != null)
            ? (double.tryParse(txData['paid'].toString()) ?? currentPaid)
            : currentPaid;
        final serverChange = (txData is Map && txData['change'] != null)
            ? (double.tryParse(txData['change'].toString()) ??
                ((currentPaymentMethod == 'cash') ? max(0.0, serverPaid - serverTotal) : 0.0))
            : ((currentPaymentMethod == 'cash') ? max(0.0, serverPaid - serverTotal) : 0.0);

        onBeforeShowSuccess?.call();
        PaymentSuccessDialog.show(
          invoiceNumber: txData['invoice_number'] ?? 'INV',
          total: serverTotal,
          paid: serverPaid,
          change: serverChange,
          paymentMethod: currentPaymentMethod.toUpperCase(),
          isOffline: false,
          receiptPayload: receiptPayload,
          kitchenPayload: kitchenPayload,
          customerData: txData['customer'] != null ? Map<String, dynamic>.from(txData['customer']) : null,
          loyaltyData: txData['loyalty'] != null ? Map<String, dynamic>.from(txData['loyalty']) : null,
        );

        clearCart();
        return true;
      } else {
        AppSnackbar.danger('Transaksi Gagal', response.data['message'] ?? 'Terjadi kesalahan checkout.');
        return false;
      }
    } catch (e) {
      // Hanya masuk ke antrean offline jika murni kendala jaringan / timeout (bukan penolakan 401/403/422/500 server!)
      if (!ApiProvider.isNetworkError(e)) {
        AppSnackbar.danger('Transaksi Gagal', ApiProvider.getErrorMessage(e));
        return false;
      }

      // Offline fallback: jika error koneksi, simpan ke queue offline dengan clientUuid yang sama (idempotent!)
      final activeShiftId = Get.isRegistered<ShiftController>()
          ? Get.find<ShiftController>().currentShift.value?.id
          : _storageService.activeShift?.id;

      final offlineId = await _offlineSyncService.enqueueTransaction(
        clientUuid: attemptClientUuid,
        orderType: currentOrderType,
        tableNumber: savedTable.isNotEmpty ? savedTable : null,
        customerName: savedCustomer.isNotEmpty ? savedCustomer : null,
        customerPhone: selectedCustomer.value?.phone,
        customerId: selectedCustomer.value?.id,
        voucherCode: currentVoucherCode,
        paymentMethod: currentPaymentMethod,
        discountPercent: discountPercent.value,
        taxPercent: taxPercent.value,
        takeawayFee: takeawayFee,
        total: grandTotal,
        paid: currentPaid,
        items: itemsPayload,
        openBillId: activeOpenBillId.value,
        shiftId: activeShiftId,
      );

      AppSnackbar.warning(
        'Tersimpan Offline',
        'Transaksi disimpan di antrean offline lokal ($offlineId) karena kendala koneksi.',
      );

      final posCtrl = Get.isRegistered<PosController>() ? Get.find<PosController>() : null;
      final cafeName = (posCtrl?.cafeSettings.value.shopName.isNotEmpty == true)
          ? posCtrl!.cafeSettings.value.shopName
          : 'CEMARA SORE';
      final cafeAddress = (posCtrl?.cafeSettings.value.address.isNotEmpty == true)
          ? posCtrl!.cafeSettings.value.address
          : '';
      final cashierName = _storageService.user?.name ?? 'Kasir';

      final now = DateTime.now();
      final formattedNow = '${now.day.toString().padLeft(2, '0')}/${now.month.toString().padLeft(2, '0')}/${now.year} ${now.hour.toString().padLeft(2, '0')}:${now.minute.toString().padLeft(2, '0')}';

      final cleanPaymentMethod = (currentPaymentMethod == 'cash') ? 'TUNAI' : currentPaymentMethod.toUpperCase();

      final offlineKitchenPayload = {
        'header': {
          'shop_name': cafeName,
        },
        'invoice_number': offlineId,
        'date': formattedNow,
        'cashier_name': cashierName,
        'order_type': currentOrderType,
        'table_number': savedTable.isNotEmpty ? savedTable : null,
        'customer_name': savedCustomer.isNotEmpty ? savedCustomer : null,
        'items': items.map((e) => {
          'name': e.product.name,
          'category_name': e.product.categoryName,
          if (e.product.station.isNotEmpty) 'station': e.product.station,
          'quantity': e.quantity,
          'notes': e.fullNotesString,
          'addons': e.addons.map((a) => {'name': a.name}).toList(),
        }).toList(),
      };

      final offlineReceiptPayload = {
        'header': {'shop_name': cafeName, 'address': cafeAddress},
        'invoice_number': offlineId,
        'date': formattedNow,
        'cashier_name': cashierName,
        'order_type': currentOrderType,
        'table_number': savedTable.isNotEmpty ? savedTable : null,
        'customer_name': savedCustomer.isNotEmpty ? savedCustomer : null,
        'items': items.map((e) => {
          'id': e.product.id,
          'product_id': e.product.id,
          'name': e.product.name,
          'quantity': e.quantity,
          'price': e.price,
          'subtotal': e.subtotal,
          'notes': e.fullNotesString,
          'addons': e.addons.map((a) => {'name': a.name, 'price': a.price}).toList(),
        }).toList(),
        'summary': {
          'subtotal': subtotal,
          'discount': discountAmount + voucherDiscountAmount,
          if (hasVoucher) 'voucher_code': appliedVoucherCode.value,
          if (hasVoucher) 'voucher_title': appliedVoucherTitle.value,
          if (hasVoucher) 'voucher_type': appliedVoucherType.value,
          if (hasVoucher)
            'voucher_label': appliedVoucherType.value == 'free_product'
                ? 'Voucher Produk'
                : 'Voucher Diskon',
          'tax': taxAmount,
          'total': grandTotal,
          'payment_method': cleanPaymentMethod,
          'paid': currentPaid,
          'change': (currentPaymentMethod == 'cash') ? max(0.0, currentPaid - grandTotal) : 0.0,
        },
      };

      // Hapus open bill jika transaksi ini menyelesaikan bill tersebut
      await _storageService.removeOpenBillOnCheckout(
        billId: savedOpenBillId,
        tableNumber: savedTable,
        isOfflineCheckout: true,
      );

      // Bebaskan meja jika sebelumnya open bill / dine in saat offline
      if (Get.isRegistered<PosController>()) {
        final posCtrl = Get.find<PosController>();
        if (savedTable.isNotEmpty) {
          posCtrl.freeTable(savedTable);
        }
        posCtrl.fetchOpenBillsCount();
      }

      if (Get.isRegistered<OpenBillsController>()) {
        Get.find<OpenBillsController>().fetchOpenBills();
      }

      if (Get.isRegistered<TransactionsController>()) {
        Get.find<TransactionsController>().fetchTodayTransactions(silent: true);
      }

      if (Get.isRegistered<ShiftController>()) {
        Get.find<ShiftController>().recordOfflineSale(
          amount: grandTotal,
          paymentMethod: cleanPaymentMethod,
        );
      }

      // Offline Auto-Print Struk Customer + Tiket Barista/Dapur + Cash Drawer (non-blocking)
      final offlineCafeSettings = Get.isRegistered<PosController>()
          ? Get.find<PosController>().cafeSettings.value
          : null;
      final offlineAutoPrintReceipt = offlineCafeSettings?.autoPrintReceipt ?? true;
      final offlineIsFromOpenBill = savedOpenBillId != null;
      final offlineAutoPrintKitchen =
          !offlineIsFromOpenBill && (offlineCafeSettings?.autoPrintKitchen ?? false);
      final offlineIsCash = currentPaymentMethod.toLowerCase() == 'cash';
      final offlineOpenDrawer =
          offlineIsCash && grandTotal > 0 && _printerService.hasCashDrawerPrinter();

      if (offlineAutoPrintReceipt || offlineAutoPrintKitchen || offlineOpenDrawer) {
        Future<void>(() async {
          try {
            if (offlineAutoPrintReceipt &&
                _printerService.hasPrinterForRole(PrinterRole.customer)) {
              await _printerService.printReceipt(
                offlineReceiptPayload,
                triggerCashDrawer: offlineOpenDrawer,
              );
            } else if (offlineOpenDrawer) {
              await _printerService.openCashDrawer();
            }
            if (offlineAutoPrintKitchen &&
                (_printerService.hasPrinterForRole(PrinterRole.barista) ||
                    _printerService.hasPrinterForRole(PrinterRole.kitchen) ||
                    _printerService.hasPrinterForRole(PrinterRole.captain))) {
              if (offlineAutoPrintReceipt) {
                await Future.delayed(const Duration(milliseconds: 350));
              }
              await _printerService.printBaristaAndKitchenTickets(offlineKitchenPayload);
            }
          } catch (_) {}
        });
      }

      onBeforeShowSuccess?.call();
      PaymentSuccessDialog.show(
        invoiceNumber: offlineId,
        total: grandTotal,
        paid: currentPaid,
        change: (currentPaymentMethod == 'cash') ? max(0.0, currentPaid - grandTotal) : 0.0,
        paymentMethod: cleanPaymentMethod,
        isOffline: true,
        receiptPayload: offlineReceiptPayload,
        kitchenPayload: offlineKitchenPayload,
      );

      clearCart();
      return true;
    } finally {
      isProcessing.value = false;
    }
  }
}
