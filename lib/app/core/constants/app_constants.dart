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
  static const String appVersion = '1.0.8';
  static const String appBuild = '9';
  static const String appReleaseType = 'Stabil';

  static String get fullVersion => 'v$appVersion+$appBuild';
  static String get versionTag => 'v$appVersion';
  static String get displayVersion => '$appName v$appVersion';

  /// Catatan pembaruan aplikasi (tambahkan versi baru di paling atas)
  static const List<ReleaseNote> releaseNotes = [
    ReleaseNote(
      version: '1.0.8',
      date: '2 Jan 2027',
      highlights: [
        'Penukaran voucher sekarang wajib memilih akun member pemiliknya terlebih dahulu agar lebih aman.',
        'Perbaikan tampilan popup Sesi Spin Wheel agar tetap rapi saat keyboard muncul di tablet.',
        'Pesan informasi saat mengecek pembaruan aplikasi dibuat lebih jelas dan mudah dipahami.',
      ],
    ),
    ReleaseNote(
      version: '1.0.7',
      date: '2 Jan 2027',
      highlights: [
        'Pembaruan aplikasi sekarang bisa dicek dan dipasang langsung dari menu Pengaturan.',
        'Nomor meja pada struk dan tiket pesanan diperbesar agar lebih mudah dibaca.',
        'Kasir tetap bisa bertransaksi seperti biasa meski internet terputus atau sistem sedang dalam pemeliharaan, dan data otomatis tersimpan kembali saat normal.',
        'Pengaturan printer dibuat lebih rapi agar perangkat yang sudah terdaftar tidak muncul ganda.',
      ],
    ),
    ReleaseNote(
      version: '1.0.6',
      date: '27 Des 2026',
      highlights: [
        'Validasi wajib nomor meja untuk pesanan Dine In dan wajib nama pelanggan untuk Take Away / Delivery sebelum Bayar atau Simpan Bill.',
        'Indikator status "Belum pilih meja" / "Belum isi nama pelanggan" langsung di header keranjang.',
      ],
    ),
    ReleaseNote(
      version: '1.0.5',
      date: '26 Des 2026',
      highlights: [
        'Dukungan penuh biaya Take Away di POS, Modal Pembayaran, Open Bill, Riwayat Transaksi, dan sinkronisasi offline.',
        'Perbaikan input nomor/nama meja kustom saat memilih tipe pesanan.',
      ],
    ),
    ReleaseNote(
      version: '1.0.4',
      date: '24 Des 2026',
      highlights: [
        'Penambahan peran printer Captain Order untuk tiket pesanan gabungan.',
        'Pengurutan kategori dan produk A–Z yang lebih rapi untuk operasional kafe.',
      ],
    ),
    ReleaseNote(
      version: '1.0.3',
      date: '20 Des 2026',
      highlights: [
        'Penguatan mode offline: nomor urut harian persisten, token idempotensi anti dobel, dan timeout kasir super cepat.',
      ],
    ),
    ReleaseNote(
      version: '1.0.2',
      date: '18 Des 2026',
      highlights: [
        'Penambahan QR Code Feedback pelanggan pada struk belanja.',
        'Popup otomatis Catatan Pembaruan 1x setelah update versi aplikasi.',
      ],
    ),
    ReleaseNote(
      version: '1.0.1',
      date: '16 Des 2026',
      highlights: [
        'Antrean cetak Bluetooth anti-tabrakan (mutex queue), auto-wake printer, sinkronisasi logo admin, dan nomor order di tiket Barista/Dapur.',
        'Optimasi kecepatan checkout, Open Bill, dan riwayat transaksi.',
      ],
    ),
    ReleaseNote(
      version: '1.0.0',
      date: '15 Des 2026',
      highlights: [
        'Rilis awal aplikasi kasir Cemara Sore POS.',
        'Manajemen Multi-Printer (Bluetooth & LAN/WiFi) untuk Kasir, Barista, Dapur, dan Cash Drawer RJ11.',
        'Integrasi Member Loyalty: Sesi Spin Wheel 6 digit & Validasi Voucher.',
        'Dukungan tampilan Light Mode, Dark Mode, dan Ikuti Perangkat.',
      ],
    ),
  ];
}
