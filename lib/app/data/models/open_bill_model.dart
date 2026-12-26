import 'dart:convert';
import '../../core/utils/currency_formatter.dart';
import '../../core/utils/date_formatter.dart';
import 'addon_model.dart';
import 'customer_model.dart';


class OpenBillDetailItem {
  final int id;
  final int productId;
  final String name;
  final int quantity;
  final double price;
  final double subtotal;
  final String? notes;
  final List<AddonModel> addons;

  OpenBillDetailItem({
    required this.id,
    required this.productId,
    required this.name,
    required this.quantity,
    required this.price,
    required this.subtotal,
    this.notes,
    this.addons = const [],
  });

  factory OpenBillDetailItem.fromJson(Map<String, dynamic> json) {
    String itemName = 'Menu Item';
    if (json['product_name'] != null) {
      itemName = json['product_name'].toString();
    } else if (json['name'] != null) {
      itemName = json['name'].toString();
    } else if (json['product'] != null && json['product'] is Map) {
      itemName = json['product']['name']?.toString() ?? 'Menu Item';
    }

    int prodId = 0;
    if (json['product_id'] != null) {
      prodId = int.tryParse(json['product_id'].toString()) ?? 0;
    } else if (json['product'] != null && json['product'] is Map) {
      prodId = int.tryParse(json['product']['id']?.toString() ?? '0') ?? 0;
    } else if (json['id'] != null) {
      prodId = int.tryParse(json['id'].toString()) ?? 0;
    }

    final qty = int.tryParse((json['quantity'] ?? json['qty'] ?? '1').toString()) ?? 1;
    final prc = double.tryParse((json['price'] ?? json['unit_price'] ?? '0').toString()) ?? 0.0;
    final sub = double.tryParse((json['subtotal'] ?? json['total_price'] ?? (qty * prc)).toString()) ?? (qty * prc);

    var addonsList = <AddonModel>[];
    dynamic rawAddons = json['addons'] ??
        json['order_item_addons'] ??
        json['orderItemAddons'] ??
        json['item_addons'] ??
        json['selected_addons'] ??
        json['order_addons'];

    if (rawAddons is String && rawAddons.trim().isNotEmpty) {
      try {
        rawAddons = jsonDecode(rawAddons);
      } catch (_) {}
    }

    if (rawAddons != null && rawAddons is List) {
      for (final i in rawAddons) {
        if (i is Map) {
          addonsList.add(AddonModel.fromJson(Map<String, dynamic>.from(i)));
        } else if (i is String && i.trim().isNotEmpty) {
          try {
            final decoded = jsonDecode(i);
            if (decoded is Map) {
              addonsList.add(AddonModel.fromJson(Map<String, dynamic>.from(decoded)));
            } else {
              addonsList.add(AddonModel(id: 0, name: i.trim(), price: 0.0));
            }
          } catch (_) {
            addonsList.add(AddonModel(id: 0, name: i.trim(), price: 0.0));
          }
        }
      }
    }

    return OpenBillDetailItem(
      id: int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      productId: prodId,
      name: itemName,
      quantity: qty,
      price: prc,
      subtotal: sub,
      notes: json['notes']?.toString() ?? json['note']?.toString(),
      addons: addonsList,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'product_id': productId,
      'name': name,
      'quantity': quantity,
      'price': price,
      'subtotal': subtotal,
      'notes': notes,
      'addons': addons.map((a) => a.toJson()).toList(),
    };
  }
}

class OpenBillModel {
  final int id;
  final String invoiceNumber;
  final String orderType;
  final String? tableNumber;
  final String? customerName;
  final CustomerModel? customer;
  final double total;
  final double subtotal;
  final double discount;
  final double tax;
  final double takeawayFee;
  final int itemsCount;
  final String createdAt;
  final String? time;
  final String? date;
  final String? timeAgo;
  final List<OpenBillDetailItem> details;
  final bool isOffline;

  OpenBillModel({
    required this.id,
    required this.invoiceNumber,
    this.orderType = 'dine_in',
    this.tableNumber,
    this.customerName,
    this.customer,
    required this.total,
    this.subtotal = 0.0,
    this.discount = 0.0,
    this.tax = 0.0,
    this.takeawayFee = 0.0,
    this.itemsCount = 0,
    required this.createdAt,
    this.time,
    this.date,
    this.timeAgo,
    this.details = const [],
    this.isOffline = false,
  });

  bool get isDineIn => orderType.toLowerCase() == 'dine_in';
  bool get isTakeAway =>
      orderType.toLowerCase().contains('take') ||
      orderType.toLowerCase().contains('bungkus');

  /// Judul utama: Meja 05 / Nama Pelanggan / Invoice Number
  String get billTitle {
    if (tableNumber != null && tableNumber!.trim().isNotEmpty) {
      return 'Meja ${tableNumber!.trim()}';
    }
    if (customerName != null && customerName!.trim().isNotEmpty) {
      return customerName!.trim();
    }
    return invoiceNumber;
  }

  /// Subtitle tambahan jika meja ada & nama pelanggan juga ada
  String? get customerSubtitle {
    if (tableNumber != null &&
        tableNumber!.trim().isNotEmpty &&
        customerName != null &&
        customerName!.trim().isNotEmpty) {
      return customerName!.trim();
    }
    return null;
  }

  /// Format jam tampilan (HH:mm, misal 14:30)
  String get formattedTime {
    if (time != null && time!.trim().isNotEmpty) {
      return DateFormatter.formatHourMinute(time!.trim());
    }
    return DateFormatter.formatHourMinute(createdAt);
  }

  /// Format tanggal tampilan (misal 04 Sep 2026)
  String get formattedDate {
    if (date != null && date!.trim().isNotEmpty) {
      return date!.trim();
    }
    return DateFormatter.formatDate(createdAt);
  }

  /// Format waktu relatif (misal "15 mnt lalu")
  String get formattedTimeAgo {
    if (timeAgo != null && timeAgo!.trim().isNotEmpty) {
      return timeAgo!.trim();
    }
    return DateFormatter.timeAgo(createdAt);
  }

  /// Format total tagihan dalam rupiah
  String get formattedTotal => CurrencyFormatter.format(total);

  factory OpenBillModel.fromJson(Map<String, dynamic> json) {
    var detailsList = <OpenBillDetailItem>[];
    final rawDetails = json['details'] ??
        json['items'] ??
        json['order_items'] ??
        json['transaction_details'];
    if (rawDetails != null && rawDetails is List) {
      detailsList = rawDetails
          .map((i) => OpenBillDetailItem.fromJson(
              i is Map<String, dynamic> ? i : Map<String, dynamic>.from(i)))
          .toList();
    }

    final tot = double.tryParse((json['total'] ??
                json['grand_total'] ??
                json['total_amount'] ??
                '0')
            .toString()) ??
        0.0;
    final sub = double.tryParse((json['subtotal'] ?? '0').toString()) ??
        (tot > 0 ? tot : 0.0);
    final disc = double.tryParse(
            (json['discount'] ?? json['discount_amount'] ?? '0').toString()) ??
        0.0;
    final tx = double.tryParse(
            (json['tax'] ?? json['tax_amount'] ?? '0').toString()) ??
        0.0;
    final taFee = double.tryParse(
            (json['takeaway_fee'] ?? '0').toString()) ??
        0.0;

    return OpenBillModel(
      id: json['id'] is int
          ? json['id']
          : int.tryParse(json['id']?.toString() ?? '0') ?? 0,
      invoiceNumber: json['invoice_number']?.toString() ??
          json['order_number']?.toString() ??
          '',
      orderType: json['order_type']?.toString() ?? 'dine_in',
      tableNumber: json['table_number']?.toString() ?? json['table']?.toString(),
      customerName: json['customer_name']?.toString() ??
          (json['customer'] is Map ? json['customer']['name']?.toString() : json['customer']?.toString()),
      customer: json['customer'] is Map
          ? CustomerModel.fromJson(Map<String, dynamic>.from(json['customer']))
          : null,
      total: tot,
      subtotal: sub,
      discount: disc,
      tax: tx,
      takeawayFee: taFee,
      itemsCount: json['items_count'] is int
          ? json['items_count']
          : int.tryParse(json['items_count']?.toString() ?? '0') ??
              detailsList.length,
      createdAt: json['created_at']?.toString() ?? '',
      time: json['time']?.toString(),
      date: json['date']?.toString(),
      timeAgo: json['time_ago']?.toString(),
      details: detailsList,
      isOffline: json['is_offline'] == true ||
          (json['id'] is int && (json['id'] as int) < 0) ||
          (int.tryParse(json['id']?.toString() ?? '0') ?? 0) < 0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'invoice_number': invoiceNumber,
      'order_type': orderType,
      'table_number': tableNumber,
      'customer_name': customerName,
      'total': total,
      'subtotal': subtotal,
      'discount': discount,
      'tax': tax,
      'takeaway_fee': takeawayFee,
      'items_count': itemsCount,
      'created_at': createdAt,
      'time': time,
      'date': date,
      'time_ago': timeAgo,
      'is_offline': isOffline,
      'details': details.map((d) => d.toJson()).toList(),
    };
  }
}

