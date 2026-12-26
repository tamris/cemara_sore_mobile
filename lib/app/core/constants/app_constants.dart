class ReleaseNote {
  final String version;
  final String date;
  final List<String> highlights;

  const ReleaseNote({
    required this.version,
    required this.date,
    required this.highlights,
  });
}

class AppConstants {
  static const String appName = 'Cemara Sore POS';
  static const String appVersion = '1.0.0';
  static const String appBuild = '1';
  static const String appReleaseType = 'Stabil';

  static String get fullVersion => 'v$appVersion+$appBuild';
  static String get versionTag => 'v$appVersion';
  static String get displayVersion => '$appName v$appVersion';

  /// Catatan pembaruan aplikasi (tambahkan versi baru di paling atas)
  static const List<ReleaseNote> releaseNotes = [
    ReleaseNote(
      version: '1.0.0',
      date: '15 Des 2026',
      highlights: [
        'Rilis awal aplikasi kasir Cemara Sore POS.',
        'Manajemen Multi-Printer (Bluetooth & LAN/WiFi) untuk Kasir, Barista, Dapur, dan Cash Drawer RJ11.',
        'Cetak tiket Barista & Dapur terpisah otomatis (termasuk saat Simpan Open Bill & mode Offline).',
        'Integrasi Member Loyalty: Sesi Spin Wheel 6 digit & Validasi Voucher (Produk Gratis, Diskon, Hadiah Fisik).',
        'Tutup shift tetap aman dilakukan meski masih ada Open Bill aktif.',
        'Dukungan tampilan Light Mode, Dark Mode, dan Ikuti Perangkat.',
      ],
    ),
  ];
}
