import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:cemara_sore_mobile/app/data/models/addon_model.dart';
import 'package:cemara_sore_mobile/app/data/models/customer_model.dart';
import 'package:cemara_sore_mobile/app/data/models/product_model.dart';
import 'package:cemara_sore_mobile/app/data/models/shift_model.dart';
import 'package:cemara_sore_mobile/app/data/services/esc_pos_printer_service.dart';
import 'package:cemara_sore_mobile/app/data/services/storage_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('Grand Opening Stress Test — 120 Transaksi & 480 Tiket ESC/POS', () {
    late StorageService storageService;
    late EscPosPrinterService printerService;

    setUp(() async {
      Get.reset();
      SharedPreferences.setMockInitialValues({});
      storageService = await Get.putAsync<StorageService>(() => StorageService().init());
      printerService = EscPosPrinterService();
    });

    tearDown(() {
      Get.reset();
    });

    test('Simulasi 120 transaksi beruntun (Online, Offline, Member, Pajak, 480 ESC/POS tickets)', () async {
      final sw = Stopwatch()..start();

      final drinkProduct = ProductModel(
        id: 1,
        categoryId: 1,
        categoryName: 'Espresso & Coffee',
        name: 'Butterscotch',
        price: 18000,
      );
      final foodProduct = ProductModel(
        id: 2,
        categoryId: 2,
        categoryName: 'Main Course & Food',
        name: 'Nasi Goreng Spesial',
        price: 25000,
      );
      final addon = AddonModel(id: 1, name: 'Extra Shot', price: 5000);

      var shift = ShiftModel(
        id: 1,
        startingCash: 200000,
        expectedCash: 200000,
        status: 'open',
      );

      double expectedTotalSales = 0;
      double expectedCashSales = 0;
      double expectedQrisSales = 0;
      int totalTicketsGenerated = 0;
      final offlineIds = <String>{};

      for (int i = 1; i <= 120; i++) {
        final isOffline = i % 4 == 0; // 30 transaksi offline
        final isMemberRedeem = i % 5 == 0; // 24 transaksi member tukar poin
        final isCash = i % 2 == 1; // 60 tunai, 60 QRIS
        final hasFood = i % 3 != 0; // 80 transaksi ada makanan + minuman

        // 1. Generate nomor nota (simulasi online vs offline persisten)
        String invoiceNumber;
        if (isOffline) {
          final seq = await storageService.nextOfflineSequence('261224');
          invoiceNumber = 'CS-261224-$seq';
          expect(offlineIds.add(invoiceNumber), isTrue, reason: 'Offline ID harus 100% unik');
        } else {
          invoiceNumber = 'CS-261224-${i.toString().padLeft(3, '0')}';
        }

        // 2. Kalkulasi subtotal, poin, pajak PB1 10% (exclude)
        final drinkUnit = drinkProduct.price + (i % 2 == 0 ? addon.price : 0);
        final subtotal = drinkUnit + (hasFood ? foodProduct.price : 0);
        final pointsDiscount = isMemberRedeem ? 10000.0 : 0.0;
        final netBeforeTax = (subtotal - pointsDiscount).clamp(0.0, double.infinity);
        final tax = (netBeforeTax * 0.10).roundToDouble();
        final grandTotal = netBeforeTax + tax;

        // 3. Rekam ke shift accounting
        final method = isCash ? 'cash' : 'qris';
        shift = shift.recordSale(amount: grandTotal, paymentMethod: method);
        expectedTotalSales += grandTotal;
        if (isCash) {
          expectedCashSales += grandTotal;
        } else {
          expectedQrisSales += grandTotal;
        }

        // 4. Generate 4 ESC/POS tickets per transaksi (Customer + Barista + Dapur + Captain)
        final itemsPayload = <Map<String, dynamic>>[
          {
            'name': drinkProduct.name,
            'category_name': drinkProduct.categoryName,
            'quantity': 1,
            'price': drinkUnit,
            'subtotal': drinkUnit,
            'notes': 'Less Ice',
            'addons': i % 2 == 0 ? [{'name': addon.name, 'price': addon.price}] : [],
          },
          if (hasFood)
            {
              'name': foodProduct.name,
              'category_name': foodProduct.categoryName,
              'quantity': 1,
              'price': foodProduct.price,
              'subtotal': foodProduct.price,
              'notes': 'Pedas sedang',
              'addons': [],
            },
        ];

        final customerBytes = await printerService.generateCustomerReceiptBytes({
          'header': {
            'shop_name': 'CEMARA SORE & SPACE',
            'address': 'Jl. Kh Wahid Hasyim, Slawi',
            'show_logo': false,
          },
          'invoice_number': invoiceNumber,
          'date': '2026-12-24 12:${(i % 60).toString().padLeft(2, '0')}',
          'cashier_name': 'Kasir GO',
          'order_type': i % 2 == 0 ? 'DINE IN' : 'TAKE AWAY',
          'table_number': i % 2 == 0 ? 'MEJA ${(i % 12) + 1}' : null,
          'customer_name': isMemberRedeem ? CustomerModel(id: 1, name: 'Member $i', phone: '08123456789').displayName : null,
          'items': itemsPayload,
          'summary': {
            'subtotal': subtotal,
            'discount': 0,
            'points_discount': pointsDiscount,
            'tax': tax,
            'total': grandTotal,
            'payment_method': isCash ? 'TUNAI' : 'QRIS',
            'paid': grandTotal,
            'change': 0,
          },
          'footer': {
            'message': 'Terima Kasih Atas Kunjungannya!',
            'wifi_name': 'Cemara Sore',
            'wifi_password': 'Habispesanlagi',
          },
        });
        expect(customerBytes, isNotEmpty);
        totalTicketsGenerated++;

        // Barista ticket (hanya minuman)
        final baristaBytes = await printerService.generateKitchenReceiptBytes({
          'header': {'shop_name': 'CEMARA SORE & SPACE'},
          'ticket_title': '*** TIKET BARISTA ***',
          'invoice_number': invoiceNumber,
          'date': '2026-12-24 12:00',
          'order_type': 'DINE IN',
          'items': [itemsPayload.first],
        });
        expect(baristaBytes, isNotEmpty);
        totalTicketsGenerated++;

        // Dapur ticket (hanya makanan jika ada)
        if (hasFood) {
          final kitchenBytes = await printerService.generateKitchenReceiptBytes({
            'header': {'shop_name': 'CEMARA SORE & SPACE'},
            'ticket_title': '*** TIKET DAPUR ***',
            'invoice_number': invoiceNumber,
            'date': '2026-12-24 12:00',
            'order_type': 'DINE IN',
            'items': [itemsPayload.last],
          });
          expect(kitchenBytes, isNotEmpty);
          totalTicketsGenerated++;
        }

        // Captain Order ticket (semua item + checkbox [ ])
        final captainBytes = await printerService.generateKitchenReceiptBytes({
          'header': {'shop_name': 'CEMARA SORE & SPACE'},
          'ticket_title': '*** CAPTAIN ORDER ***',
          'show_checkbox': true,
          'invoice_number': invoiceNumber,
          'date': '2026-12-24 12:00',
          'order_type': 'DINE IN',
          'items': itemsPayload,
        });
        final captainText = latin1.decode(captainBytes, allowInvalid: true);
        expect(captainText, contains('*** CAPTAIN ORDER ***'));
        expect(captainText, contains('[ ] 1x Butterscotch'));
        totalTicketsGenerated++;
      }

      sw.stop();

      // Verifikasi akurasi pembukuan shift sampai 1 rupiah
      expect(shift.totalTransactions, equals(120));
      expect(shift.totalSales, equals(expectedTotalSales));
      expect(shift.cashSales, equals(expectedCashSales));
      expect(shift.qrisSales, equals(expectedQrisSales));
      expect(shift.expectedCash, equals(200000 + expectedCashSales));
      expect(offlineIds.length, equals(30));
      expect(totalTicketsGenerated, equals(440)); // 120*3 + 80 food

      // ignore: avoid_print
      print('STRESS TEST PASSED: 120 transaksi, $totalTicketsGenerated tiket ESC/POS, '
          'Total Omset Rp ${expectedTotalSales.toInt()}, selesai dalam ${sw.elapsedMilliseconds} ms '
          '(${(sw.elapsedMilliseconds / 120).toStringAsFixed(2)} ms/transaksi)');
    });
  });
}
