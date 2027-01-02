class CafeSettingsModel {
  final String shopName;
  final String address;
  final String phone;
  final String? shopLogoUrl;
  final bool showLogoReceipt;
  final String receiptQrMode;
  final String feedbackUrl;
  final String receiptFooter;
  final bool autoPrintReceipt;
  final bool autoPrintKitchen;
  final String wifiName;
  final String wifiPassword;
  final int printerPaperWidth;
  final bool taxEnabled;
  final String taxName;
  final double taxRate;
  final String taxMode;
  final double takeawayFee;

  CafeSettingsModel({
    this.shopName = 'POS Cafe',
    this.address = 'Alamat Toko',
    this.phone = '',
    this.shopLogoUrl,
    this.showLogoReceipt = true,
    this.receiptQrMode = 'loyalty',
    this.feedbackUrl = '',
    this.receiptFooter = 'Terima kasih atas kunjungannya!',
    this.autoPrintReceipt = true,
    this.autoPrintKitchen = false,
    this.wifiName = '',
    this.wifiPassword = '',
    this.printerPaperWidth = 58,
    this.taxEnabled = false,
    this.taxName = 'Pajak',
    this.taxRate = 0.0,
    this.taxMode = 'exclude',
    this.takeawayFee = 0.0,
  });

  factory CafeSettingsModel.fromJson(Map<String, dynamic> json) {
    return CafeSettingsModel(
      shopName: json['shop_name'] ?? 'POS Cafe',
      address: json['address'] ?? '',
      phone: json['phone'] ?? '',
      shopLogoUrl: json['shop_logo_url']?.toString(),
      showLogoReceipt: json['show_logo_receipt'] == 1 || json['show_logo_receipt'] == true,
      receiptQrMode: (json['receipt_qr_mode']?.toString().isNotEmpty == true)
          ? json['receipt_qr_mode'].toString()
          : 'loyalty',
      feedbackUrl: json['feedback_url']?.toString() ?? '',
      receiptFooter: json['receipt_footer'] ?? 'Terima kasih atas kunjungannya!',
      autoPrintReceipt: json['auto_print_receipt'] == 1 || json['auto_print_receipt'] == true,
      autoPrintKitchen: json['auto_print_kitchen'] == 1 || json['auto_print_kitchen'] == true,
      wifiName: json['wifi_name'] ?? '',
      wifiPassword: json['wifi_password'] ?? '',
      printerPaperWidth: json['printer_paper_width'] is int
          ? json['printer_paper_width']
          : int.tryParse(json['printer_paper_width']?.toString() ?? '58') ?? 58,
      taxEnabled: json['tax_enabled'] == 1 || json['tax_enabled'] == true,
      taxName: (json['tax_name']?.toString().isNotEmpty == true) ? json['tax_name'].toString() : 'Pajak',
      taxRate: (json['tax_rate'] as num?)?.toDouble() ?? double.tryParse(json['tax_rate']?.toString() ?? '0') ?? 0.0,
      taxMode: (json['tax_mode']?.toString().isNotEmpty == true) ? json['tax_mode'].toString() : 'exclude',
      takeawayFee: (json['takeaway_fee'] as num?)?.toDouble() ?? double.tryParse(json['takeaway_fee']?.toString() ?? '0') ?? 0.0,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'shop_name': shopName,
      'address': address,
      'phone': phone,
      'shop_logo_url': shopLogoUrl,
      'show_logo_receipt': showLogoReceipt,
      'receipt_qr_mode': receiptQrMode,
      'feedback_url': feedbackUrl,
      'receipt_footer': receiptFooter,
      'auto_print_receipt': autoPrintReceipt,
      'auto_print_kitchen': autoPrintKitchen,
      'wifi_name': wifiName,
      'wifi_password': wifiPassword,
      'printer_paper_width': printerPaperWidth,
      'tax_enabled': taxEnabled,
      'tax_name': taxName,
      'tax_rate': taxRate,
      'tax_mode': taxMode,
      'takeaway_fee': takeawayFee,
    };
  }
}
