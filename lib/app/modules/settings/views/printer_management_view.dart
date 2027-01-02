import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/app_snackbar.dart';
import '../../../data/models/printer_profile_model.dart';
import '../../../data/services/esc_pos_printer_service.dart';

class PrinterManagementView extends StatelessWidget {
  const PrinterManagementView({super.key});

  EscPosPrinterService get _printerService => Get.find<EscPosPrinterService>();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Manajemen Printer',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: () => _showPrinterFormDialog(context),
              icon: Icon(Icons.add_rounded, size: 18, color: AppColors.accent(context)),
              label: Text(
                'Tambah',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.accent(context),
                ),
              ),
            ),
          ),
        ],
      ),
      body: Obx(() {
        final profiles = _printerService.profiles;

        if (profiles.isEmpty) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      color: AppColors.accentSoft(context),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.print_rounded,
                      size: 40,
                      color: AppColors.accent(context),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Belum Ada Printer Terdaftar',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textMain(context),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Tambahkan printer Bluetooth atau LAN/WiFi lalu atur tugasnya untuk Struk Customer, Barista, atau Dapur.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: AppColors.textSub(context),
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.accentFill(context),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    ),
                    onPressed: () => _showPrinterFormDialog(context),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Tambah Printer Pertama'),
                  ),
                ],
              ),
            ),
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.all(16),
          itemCount: profiles.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) => _buildPrinterCard(context, profiles[index]),
        );
      }),
    );
  }

  Widget _buildPrinterCard(BuildContext context, PrinterProfileModel profile) {
    return Obx(() {
    final isLan = profile.connectionType == PrinterConnectionType.lan;
    final isBtConnected = !isLan &&
        _printerService.isConnected.value &&
        (profile.macAddress?.isNotEmpty ?? false) &&
        _printerService.connectedMacAddress.value.toUpperCase() ==
            profile.macAddress!.toUpperCase();

    final bool isAnotherBtConnected = !isLan &&
        !isBtConnected &&
        _printerService.isConnected.value &&
        _printerService.profiles
            .where((p) =>
                p.isEnabled && p.connectionType == PrinterConnectionType.bluetooth)
            .length > 1;

    final String statusText = !profile.isEnabled
        ? 'Nonaktif'
        : isLan
            ? 'Siap (LAN/WiFi)'
            : isBtConnected
                ? 'Terhubung'
                : isAnotherBtConnected
                    ? 'Siap (Auto-Switch)'
                    : 'Belum Terhubung';

    final Color statusColor = !profile.isEnabled
        ? AppColors.textMuted
        : (isLan || isBtConnected)
            ? AppColors.success
            : isAnotherBtConnected
                ? AppColors.info
                : AppColors.warning;

    final Color statusBg = !profile.isEnabled
        ? AppColors.surface(context)
        : (isLan || isBtConnected)
            ? AppColors.successBg(context)
            : isAnotherBtConnected
                ? AppColors.infoBg(context)
                : AppColors.warningBg(context);

    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: profile.isEnabled
                        ? AppColors.accentSoft(context)
                        : AppColors.surface(context),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: profile.isEnabled
                          ? AppColors.accent(context).withAlpha(80)
                          : AppColors.border(context),
                    ),
                  ),
                  child: Icon(
                    isLan ? Icons.lan_rounded : Icons.bluetooth_rounded,
                    color: profile.isEnabled
                        ? AppColors.accent(context)
                        : AppColors.textMuted,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              profile.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.bold,
                                color: profile.isEnabled
                                    ? AppColors.textMain(context)
                                    : AppColors.textSub(context),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: statusBg,
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: statusColor.withAlpha(90)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: statusColor,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  statusText,
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: statusColor,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        profile.addressSummary,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSub(context),
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(
                  value: profile.isEnabled,
                  activeThumbColor: AppColors.accent(context),
                  onChanged: (val) => _printerService.toggleProfileEnabled(profile.id, val),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: profile.roleLabels.isEmpty
                  ? [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.warningBg(context),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Belum ada tugas cetak',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppColors.isDark(context)
                                ? Colors.amber.shade200
                                : Colors.amber.shade900,
                          ),
                        ),
                      ),
                    ]
                  : profile.roleLabels
                      .map(
                        (role) => Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.surface(context),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: AppColors.border(context)),
                          ),
                          child: Text(
                            role,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textMain(context),
                            ),
                          ),
                        ),
                      )
                      .toList(),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 9),
                    ),
                    onPressed: () async {
                      final ok = await _printerService.printTestProfile(profile);
                      if (ok) {
                        AppSnackbar.success(
                          'Tes Cetak Berhasil',
                          'Slip tes berhasil dikirim ke ${profile.name}.',
                        );
                      }
                    },
                    icon: const Icon(Icons.print_rounded, size: 16),
                    label: const Text('Tes Cetak', style: TextStyle(fontSize: 12)),
                  ),
                ),
                if (profile.openCashDrawer) ...[
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    ),
                    onPressed: () async {
                      final ok = await _printerService.openCashDrawer(profile: profile);
                      if (ok) {
                        AppSnackbar.success(
                          'Laci Kas Dibuka',
                          'Perintah buka laci berhasil dikirim ke ${profile.name}.',
                        );
                      }
                    },
                    icon: const Icon(Icons.point_of_sale_rounded, size: 16),
                    label: const Text('Laci', style: TextStyle(fontSize: 12)),
                  ),
                ],
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  ),
                  onPressed: () => _showPrinterFormDialog(context, existing: profile),
                  icon: const Icon(Icons.edit_outlined, size: 16),
                  label: const Text('Edit', style: TextStyle(fontSize: 12)),
                ),
                const SizedBox(width: 8),
                IconButton(
                  tooltip: 'Hapus Printer',
                  onPressed: () => _confirmDelete(context, profile),
                  icon: const Icon(Icons.delete_outline_rounded, color: AppColors.danger, size: 20),
                ),
              ],
            ),
          ],
        ),
      ),
    );
    });
  }

  void _confirmDelete(BuildContext context, PrinterProfileModel profile) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.card(ctx),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: Text(
          'Hapus Printer?',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppColors.textMain(ctx),
          ),
        ),
        content: Text(
          'Printer "${profile.name}" akan dihapus dari daftar.',
          style: TextStyle(fontSize: 13, color: AppColors.textSub(ctx)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text('Batal', style: TextStyle(color: AppColors.textSub(ctx))),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              _printerService.deleteProfile(profile.id);
              Navigator.of(ctx).pop();
            },
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  void _showPrinterFormDialog(BuildContext context, {PrinterProfileModel? existing}) {
    showDialog(
      context: context,
      builder: (_) => _PrinterFormDialog(existing: existing),
    );
  }
}

class _PrinterFormDialog extends StatefulWidget {
  final PrinterProfileModel? existing;

  const _PrinterFormDialog({this.existing});

  @override
  State<_PrinterFormDialog> createState() => _PrinterFormDialogState();
}

class _PrinterFormDialogState extends State<_PrinterFormDialog> {
  final EscPosPrinterService _printerService = Get.find<EscPosPrinterService>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _ipCtrl;
  late final TextEditingController _portCtrl;

  late PrinterConnectionType _connType;
  String? _selectedMac;
  String? _selectedDeviceName;
  late bool _printCustomer;
  late bool _printBarista;
  late bool _printKitchen;
  late bool _printCaptain;
  late bool _openCashDrawer;

  static const _printerKeywords = [
    'rpp', 'printer', 'pos', 'thermal', 'mpt', 'mtp',
    'xp-', '58', '80', 'epson', 'panda', 'vsc',
    'kassen', 'iware', 'gprinter', 'sunmi', 'bt-',
  ];

  String? _findRoleOwner(bool Function(PrinterProfileModel p) predicate) {
    final currentId = widget.existing?.id;
    for (final p in _printerService.profiles) {
      if (p.id == currentId) continue;
      if (predicate(p)) return p.name;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _nameCtrl = TextEditingController(text: e?.name ?? '');
    _ipCtrl = TextEditingController(text: e?.ipAddress ?? '');
    _portCtrl = TextEditingController(text: '${e?.port ?? 9100}');
    _connType = e?.connectionType ?? PrinterConnectionType.bluetooth;
    _selectedMac = e?.macAddress;
    _selectedDeviceName = e?.deviceName;
    final customerTaken = _findRoleOwner((p) => p.printCustomer) != null;
    final kitchenTaken = _findRoleOwner((p) => p.printKitchen) != null;
    _printCustomer = e?.printCustomer ?? (e == null && !customerTaken && _printerService.profiles.isEmpty);
    _printBarista = e?.printBarista ?? false;
    _printKitchen = e?.printKitchen ?? (e == null && !kitchenTaken && _printerService.profiles.isNotEmpty);
    _printCaptain = e?.printCaptain ?? false;
    _openCashDrawer = e?.openCashDrawer ?? false;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _ipCtrl.dispose();
    _portCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      AppSnackbar.warning('Nama Printer Kosong', 'Isi nama printer (misal: Printer Kasir / Dapur).');
      return;
    }
    if (_connType == PrinterConnectionType.bluetooth && (_selectedMac == null || _selectedMac!.isEmpty)) {
      AppSnackbar.warning('Perangkat Belum Dipilih', 'Scan lalu pilih perangkat Bluetooth printer.');
      return;
    }
    if (_connType == PrinterConnectionType.lan && _ipCtrl.text.trim().isEmpty) {
      AppSnackbar.warning('IP Printer Kosong', 'Masukkan alamat IP printer LAN/WiFi.');
      return;
    }

    final profile = PrinterProfileModel(
      id: widget.existing?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      name: name,
      connectionType: _connType,
      macAddress: _connType == PrinterConnectionType.bluetooth ? _selectedMac : null,
      deviceName: _connType == PrinterConnectionType.bluetooth ? _selectedDeviceName : null,
      ipAddress: _connType == PrinterConnectionType.lan ? _ipCtrl.text.trim() : null,
      port: int.tryParse(_portCtrl.text.trim()) ?? 9100,
      printCustomer: _printCustomer,
      printBarista: _printBarista,
      printKitchen: _printKitchen,
      printCaptain: _printCaptain,
      openCashDrawer: _openCashDrawer,
      isEnabled: widget.existing?.isEnabled ?? true,
    );

    await _printerService.addOrUpdateProfile(profile);
    if (!mounted) return;
    Navigator.of(context).pop();
    AppSnackbar.success(
      widget.existing != null ? 'Printer Diperbarui' : 'Printer Ditambahkan',
      '${profile.name} berhasil disimpan.',
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: AppColors.card(context),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 440),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.print_rounded, color: AppColors.accent(context)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.existing != null ? 'Edit Printer' : 'Tambah Printer',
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
              const SizedBox(height: 12),

              TextField(
                controller: _nameCtrl,
                decoration: InputDecoration(
                  labelText: 'Nama Printer',
                  hintText: 'Contoh: Printer Kasir / Barista / Dapur',
                  filled: true,
                  fillColor: AppColors.surface(context),
                ),
              ),
              const SizedBox(height: 14),

              Text(
                'Jenis Koneksi',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textSub(context),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Expanded(
                    child: _buildConnChip(
                      label: 'Bluetooth',
                      icon: Icons.bluetooth_rounded,
                      selected: _connType == PrinterConnectionType.bluetooth,
                      onTap: () => setState(() => _connType = PrinterConnectionType.bluetooth),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildConnChip(
                      label: 'LAN / WiFi',
                      icon: Icons.lan_rounded,
                      selected: _connType == PrinterConnectionType.lan,
                      onTap: () => setState(() => _connType = PrinterConnectionType.lan),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              if (_connType == PrinterConnectionType.bluetooth) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      _selectedDeviceName != null
                          ? 'Terpilih: $_selectedDeviceName'
                          : 'Pilih Perangkat Printer BT',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _selectedDeviceName != null
                            ? AppColors.accent(context)
                            : AppColors.textSub(context),
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => _printerService.scanDevices(),
                      icon: const Icon(Icons.bluetooth_searching_rounded, size: 16),
                      label: const Text('Scan', style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
                Obx(() {
                  if (_printerService.isScanning.value) {
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: AppColors.accent(context),
                        ),
                      ),
                    );
                  }
                  final devices = _printerService.availableDevices;
                  if (devices.isEmpty) {
                    return Text(
                      'Tekan "Scan" untuk mencari printer Bluetooth yang sudah dipasangkan.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.textSub(context)),
                    );
                  }
                  final usedMacs = _printerService.profiles
                      .where((p) =>
                          p.id != widget.existing?.id &&
                          p.connectionType == PrinterConnectionType.bluetooth &&
                          (p.macAddress?.isNotEmpty ?? false))
                      .map((p) => p.macAddress!.toUpperCase())
                      .toSet();
                  final unusedDevices = devices
                      .where((d) => !usedMacs.contains(d.macAdress.toUpperCase()))
                      .toList();
                  if (unusedDevices.isEmpty) {
                    return Text(
                      'Semua printer Bluetooth yang terpasang sudah terdaftar.',
                      style: TextStyle(fontSize: 11.5, color: AppColors.textSub(context)),
                    );
                  }
                  final filtered = unusedDevices.where((d) {
                    final lower = d.name.toLowerCase();
                    return _printerKeywords.any((kw) => lower.contains(kw)) ||
                        _selectedMac == d.macAdress;
                  }).toList();
                  final displayList = filtered.isNotEmpty ? filtered : unusedDevices;

                  return ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 160),
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: displayList.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 6),
                      itemBuilder: (context, idx) {
                        final d = displayList[idx];
                        final isPicked = _selectedMac == d.macAdress;
                        return Material(
                          color: isPicked
                              ? AppColors.accentSoft(context)
                              : AppColors.surface(context),
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () => setState(() {
                              _selectedMac = d.macAdress;
                              _selectedDeviceName = d.name;
                              if (_nameCtrl.text.trim().isEmpty) {
                                _nameCtrl.text = d.name;
                              }
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: isPicked
                                      ? AppColors.accent(context)
                                      : AppColors.border(context),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.print_outlined,
                                    size: 18,
                                    color: isPicked
                                        ? AppColors.accent(context)
                                        : AppColors.textSub(context),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          d.name,
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.textMain(context),
                                          ),
                                        ),
                                        Text(
                                          d.macAdress,
                                          style: const TextStyle(
                                            fontSize: 10.5,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  if (isPicked)
                                    Icon(Icons.check_circle, size: 18, color: AppColors.accent(context)),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  );
                }),
              ] else ...[
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: _ipCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'IP Printer',
                          hintText: '192.168.1.200',
                          filled: true,
                          fillColor: AppColors.surface(context),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 1,
                      child: TextField(
                        controller: _portCtrl,
                        keyboardType: TextInputType.number,
                        decoration: InputDecoration(
                          labelText: 'Port',
                          hintText: '9100',
                          filled: true,
                          fillColor: AppColors.surface(context),
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              const SizedBox(height: 16),
              Text(
                'Tugas Cetak Printer Ini',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textSub(context),
                ),
              ),
              const SizedBox(height: 8),
              Builder(builder: (context) {
                final customerOwner = _findRoleOwner((p) => p.printCustomer);
                final baristaOwner = _findRoleOwner((p) => p.printBarista);
                final kitchenOwner = _findRoleOwner((p) => p.printKitchen);
                final captainOwner = _findRoleOwner((p) => p.printCaptain);
                final drawerOwner = _findRoleOwner((p) => p.openCashDrawer);

                return Column(
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: _buildRoleChip(
                            label: 'Struk Kasir',
                            icon: Icons.receipt_long_rounded,
                            selected: _printCustomer,
                            disabledBy: customerOwner,
                            onTap: customerOwner != null
                                ? null
                                : () => setState(() => _printCustomer = !_printCustomer),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildRoleChip(
                            label: 'Barista',
                            icon: Icons.local_cafe_rounded,
                            selected: _printBarista,
                            disabledBy: baristaOwner,
                            onTap: baristaOwner != null
                                ? null
                                : () => setState(() => _printBarista = !_printBarista),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: _buildRoleChip(
                            label: 'Dapur',
                            icon: Icons.restaurant_rounded,
                            selected: _printKitchen,
                            disabledBy: kitchenOwner,
                            onTap: kitchenOwner != null
                                ? null
                                : () => setState(() => _printKitchen = !_printKitchen),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _buildRoleChip(
                            label: 'Captain Order',
                            icon: Icons.checklist_rounded,
                            selected: _printCaptain,
                            disabledBy: captainOwner,
                            onTap: captainOwner != null
                                ? null
                                : () => setState(() => _printCaptain = !_printCaptain),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Opacity(
                      opacity: drawerOwner != null ? 0.5 : 1.0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.surface(context),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppColors.border(context)),
                        ),
                        child: SwitchListTile(
                          dense: true,
                          contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                          activeThumbColor: Colors.white,
                          activeTrackColor: AppColors.accentFill(context),
                          title: Text(
                            'Buka Laci Kas Otomatis (RJ11)',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textMain(context),
                            ),
                          ),
                          subtitle: Text(
                            drawerOwner != null
                                ? 'Sudah dipakai oleh $drawerOwner'
                                : 'Otomatis terbuka saat transaksi tunai selesai',
                            style: TextStyle(fontSize: 11, color: AppColors.textSub(context)),
                          ),
                          value: drawerOwner != null ? false : _openCashDrawer,
                          onChanged: drawerOwner != null
                              ? null
                              : (v) => setState(() => _openCashDrawer = v),
                        ),
                      ),
                    ),
                  ],
                );
              }),

              const SizedBox(height: 14),
              SizedBox(
                height: 48,
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.accentFill(context),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  onPressed: _save,
                  icon: const Icon(Icons.save_rounded, size: 18),
                  label: Text(
                    widget.existing != null ? 'Simpan Perubahan' : 'Simpan Printer',
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRoleChip({
    required String label,
    required IconData icon,
    required bool selected,
    String? disabledBy,
    VoidCallback? onTap,
  }) {
    final isDisabled = disabledBy != null;
    return Tooltip(
      message: isDisabled ? 'Sudah dipakai oleh $disabledBy' : label,
      child: Opacity(
        opacity: isDisabled ? 0.45 : 1.0,
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(
              color: (!isDisabled && selected)
                  ? AppColors.accentSoft(context)
                  : AppColors.surface(context),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: (!isDisabled && selected)
                    ? AppColors.accent(context)
                    : AppColors.border(context),
                width: (!isDisabled && selected) ? 1.4 : 1,
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isDisabled
                      ? Icons.lock_outline_rounded
                      : (selected ? Icons.check_circle_rounded : icon),
                  size: 15,
                  color: isDisabled
                      ? AppColors.textMuted
                      : (selected ? AppColors.accent(context) : AppColors.textSub(context)),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: (!isDisabled && selected) ? FontWeight.w700 : FontWeight.w500,
                      color: isDisabled
                          ? AppColors.textMuted
                          : (selected ? AppColors.accent(context) : AppColors.textMain(context)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildConnChip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.accentSoft(context) : AppColors.surface(context),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.accent(context) : AppColors.border(context),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? AppColors.accent(context) : AppColors.textSub(context),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: selected ? FontWeight.bold : FontWeight.w500,
                color: selected ? AppColors.accent(context) : AppColors.textSub(context),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
