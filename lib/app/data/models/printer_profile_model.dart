import 'dart:convert';

enum PrinterConnectionType { bluetooth, lan }

enum PrinterRole { customer, barista, kitchen, captain }

class PrinterProfileModel {
  final String id;
  final String name;
  final PrinterConnectionType connectionType;
  final String? macAddress;
  final String? deviceName;
  final String? ipAddress;
  final int port;
  final bool printCustomer;
  final bool printBarista;
  final bool printKitchen;
  final bool printCaptain;
  final bool openCashDrawer;
  final bool isEnabled;

  const PrinterProfileModel({
    required this.id,
    required this.name,
    required this.connectionType,
    this.macAddress,
    this.deviceName,
    this.ipAddress,
    this.port = 9100,
    this.printCustomer = false,
    this.printBarista = false,
    this.printKitchen = false,
    this.printCaptain = false,
    this.openCashDrawer = false,
    this.isEnabled = true,
  });

  bool handlesRole(PrinterRole role) {
    if (!isEnabled) return false;
    switch (role) {
      case PrinterRole.customer:
        return printCustomer;
      case PrinterRole.barista:
        return printBarista;
      case PrinterRole.kitchen:
        return printKitchen;
      case PrinterRole.captain:
        return printCaptain;
    }
  }

  String get addressSummary {
    if (connectionType == PrinterConnectionType.lan) {
      return '${ipAddress ?? "-"}:$port (LAN/WiFi)';
    }
    final dev = (deviceName != null && deviceName!.isNotEmpty) ? deviceName! : 'Bluetooth';
    final mac = (macAddress != null && macAddress!.isNotEmpty) ? ' • $macAddress' : '';
    return '$dev$mac';
  }

  List<String> get roleLabels {
    final labels = <String>[];
    if (printCustomer) labels.add('Struk Customer');
    if (printBarista) labels.add('Barista');
    if (printKitchen) labels.add('Dapur');
    if (printCaptain) labels.add('Captain Order');
    if (openCashDrawer) labels.add('Cash Drawer');
    return labels;
  }

  PrinterProfileModel copyWith({
    String? id,
    String? name,
    PrinterConnectionType? connectionType,
    String? macAddress,
    String? deviceName,
    String? ipAddress,
    int? port,
    bool? printCustomer,
    bool? printBarista,
    bool? printKitchen,
    bool? printCaptain,
    bool? openCashDrawer,
    bool? isEnabled,
  }) {
    return PrinterProfileModel(
      id: id ?? this.id,
      name: name ?? this.name,
      connectionType: connectionType ?? this.connectionType,
      macAddress: macAddress ?? this.macAddress,
      deviceName: deviceName ?? this.deviceName,
      ipAddress: ipAddress ?? this.ipAddress,
      port: port ?? this.port,
      printCustomer: printCustomer ?? this.printCustomer,
      printBarista: printBarista ?? this.printBarista,
      printKitchen: printKitchen ?? this.printKitchen,
      printCaptain: printCaptain ?? this.printCaptain,
      openCashDrawer: openCashDrawer ?? this.openCashDrawer,
      isEnabled: isEnabled ?? this.isEnabled,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'name': name,
      'connection_type': connectionType.name,
      'mac_address': macAddress,
      'device_name': deviceName,
      'ip_address': ipAddress,
      'port': port,
      'print_customer': printCustomer,
      'print_barista': printBarista,
      'print_kitchen': printKitchen,
      'print_captain': printCaptain,
      'open_cash_drawer': openCashDrawer,
      'is_enabled': isEnabled,
    };
  }

  factory PrinterProfileModel.fromJson(Map<String, dynamic> json) {
    final connStr = json['connection_type']?.toString() ?? 'bluetooth';
    return PrinterProfileModel(
      id: json['id']?.toString() ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: json['name']?.toString() ?? 'Printer',
      connectionType: connStr == 'lan'
          ? PrinterConnectionType.lan
          : PrinterConnectionType.bluetooth,
      macAddress: json['mac_address']?.toString(),
      deviceName: json['device_name']?.toString(),
      ipAddress: json['ip_address']?.toString(),
      port: (json['port'] as num?)?.toInt() ?? 9100,
      printCustomer: json['print_customer'] == true,
      printBarista: json['print_barista'] == true,
      printKitchen: json['print_kitchen'] == true,
      printCaptain: json['print_captain'] == true,
      openCashDrawer: json['open_cash_drawer'] == true,
      isEnabled: json['is_enabled'] != false,
    );
  }

  static List<PrinterProfileModel> decodeList(String? raw) {
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => PrinterProfileModel.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  static String encodeList(List<PrinterProfileModel> profiles) {
    return jsonEncode(profiles.map((p) => p.toJson()).toList());
  }
}
