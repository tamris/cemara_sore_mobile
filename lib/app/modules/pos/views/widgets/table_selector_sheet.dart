import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../../../core/theme/app_colors.dart';
import '../../controllers/pos_controller.dart';
import '../../controllers/cart_controller.dart';
import 'member_selector_modal.dart';

class TableSelectorSheet extends StatefulWidget {
  final bool requireTableForDineIn;
  final String? actionLabel;

  const TableSelectorSheet({
    super.key,
    this.requireTableForDineIn = false,
    this.actionLabel,
  });

  static Future<bool?> show(
    BuildContext context, {
    bool requireTableForDineIn = false,
    String? actionLabel,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => TableSelectorSheet(
        requireTableForDineIn: requireTableForDineIn,
        actionLabel: actionLabel,
      ),
    );
  }

  /// Smart Guard:
  /// - Dine In: wajib isi nomor meja
  /// - Take Away / Delivery: wajib isi nama pelanggan (atau pilih member)
  /// Jika masih kosong, otomatis buka pop-up lalu lanjutkan aksi.
  static Future<bool> ensureTableSelected(
    BuildContext context, {
    required String actionLabel,
  }) async {
    final cartController = Get.find<CartController>();
    final orderType = cartController.orderType.value;
    final needsTable =
        orderType == 'dine_in' && cartController.tableNumber.value.trim().isEmpty;
    final needsCustomerName =
        (orderType == 'take_away' || orderType == 'delivery') &&
        cartController.customerName.value.trim().isEmpty &&
        cartController.selectedCustomer.value == null;

    if (!needsTable && !needsCustomerName) return true;

    final applied = await show(
      context,
      requireTableForDineIn: true,
      actionLabel: actionLabel,
    );

    if (applied != true) return false;
    final updatedType = cartController.orderType.value;
    if (updatedType == 'dine_in') {
      return cartController.tableNumber.value.trim().isNotEmpty;
    }
    if (updatedType == 'take_away' || updatedType == 'delivery') {
      return cartController.customerName.value.trim().isNotEmpty ||
          cartController.selectedCustomer.value != null;
    }
    return true;
  }

  @override
  State<TableSelectorSheet> createState() => _TableSelectorSheetState();
}

class _TableSelectorSheetState extends State<TableSelectorSheet> {
  late String _selectedOrderType;
  late String _selectedTable;
  late TextEditingController _customerController;
  late TextEditingController _customTableController;
  bool _showTableError = false;
  bool _showCustomerError = false;

  @override
  void initState() {
    super.initState();
    final cartController = Get.find<CartController>();
    _selectedOrderType = cartController.orderType.value;
    
    final rawTable = cartController.tableNumber.value.trim();
    if (int.tryParse(rawTable) != null) {
      _selectedTable = int.parse(rawTable).toString().padLeft(2, '0');
    } else {
      _selectedTable = rawTable;
    }

    _customerController = TextEditingController(text: cartController.customerName.value);
    _customTableController = TextEditingController(text: _isCustomTable(_selectedTable) ? _selectedTable : '');
  }

  bool _isCustomTable(String tbl) {
    if (tbl.isEmpty) return false;
    final intNum = int.tryParse(tbl);
    return intNum == null || intNum < 1 || intNum > 10;
  }

  bool _isSameTable(String a, String b) {
    if (a.isEmpty || b.isEmpty) return false;
    final cleanA = a.replaceAll(RegExp(r'[^0-9]'), '');
    final cleanB = b.replaceAll(RegExp(r'[^0-9]'), '');
    if (cleanA.isNotEmpty && cleanB.isNotEmpty) {
      return int.tryParse(cleanA) == int.tryParse(cleanB);
    }
    return a.trim().toLowerCase() == b.trim().toLowerCase();
  }

  @override
  void dispose() {
    _customerController.dispose();
    _customTableController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final posController = Get.find<PosController>();
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.card(context),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, 12, 20, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const SizedBox(height: 16),

            Text(
              'Tipe Pesanan & Meja',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.textMain(context)),
            ),
            if (widget.requireTableForDineIn) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: AppColors.warningBg(context),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.warning.withAlpha(140)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, size: 17, color: AppColors.warning),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _selectedOrderType == 'dine_in'
                            ? 'Pilih nomor meja dulu untuk pesanan Dine In.'
                            : _selectedOrderType == 'delivery'
                                ? 'Isi nama pelanggan dulu untuk pesanan Delivery.'
                                : 'Isi nama pelanggan dulu untuk pesanan Take Away.',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.warning,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),

            // Order Type Selector (Dine In / Take Away / Delivery)
            Row(
              children: [
                _buildOrderTypeButton('dine_in', 'Dine In (Meja)', Icons.table_restaurant_rounded),
                const SizedBox(width: 8),
                _buildOrderTypeButton('take_away', 'Take Away', Icons.shopping_bag_outlined),
                const SizedBox(width: 8),
                _buildOrderTypeButton('delivery', 'Delivery', Icons.delivery_dining_rounded),
              ],
            ),
            const SizedBox(height: 20),

            // Bagian Pemilihan Meja (Jika Dine In)
            if (_selectedOrderType == 'dine_in') ...[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text.rich(
                    TextSpan(
                      text: 'Pilih Nomor Meja',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textMain(context),
                      ),
                      children: const [
                        TextSpan(
                          text: ' *',
                          style: TextStyle(color: AppColors.danger),
                        ),
                      ],
                    ),
                  ),
                  // Legenda
                  Row(
                    children: [
                      _buildLegendDot(AppColors.tableAvailable, 'Kosong'),
                      const SizedBox(width: 8),
                      _buildLegendDot(AppColors.tableOccupied, 'Terisi'),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Grid Meja 01 - 20
              Builder(
                builder: (context) {
                  final occupied = posController.occupiedTables.toList();
                  return GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 5,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                      childAspectRatio: 1.2,
                    ),
                    itemCount: 10,
                    itemBuilder: (context, index) {
                      final tableNum = (index + 1).toString().padLeft(2, '0');
                      final isOccupied = occupied.contains(tableNum) || occupied.contains('${index + 1}');
                      final isSelected = _isSameTable(_selectedTable, tableNum);

                      Color bgColor = AppColors.card(context);
                      Color borderColor = AppColors.tableAvailable;
                      Color textColor = AppColors.textMain(context);

                      if (isSelected) {
                        bgColor = AppColors.accentFill(context);
                        borderColor = AppColors.accent(context);
                        textColor = Colors.white;
                      } else if (isOccupied) {
                        bgColor = AppColors.dangerBg(context);
                        borderColor = AppColors.tableOccupied;
                        textColor = AppColors.tableOccupied;
                      }

                      return Material(
                        color: bgColor,
                        borderRadius: BorderRadius.circular(10),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () {
                            setState(() {
                              if (_isSameTable(_selectedTable, tableNum)) {
                                // Jika meja yang sama diklik -> BATALKAN / CANCEL
                                _selectedTable = '';
                                _customTableController.clear();
                              } else {
                                // Jika meja berbeda diklik -> PILIH
                                _selectedTable = tableNum;
                                _customTableController.clear();
                                _showTableError = false;
                              }
                            });
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: borderColor, width: 1.5),
                            ),
                            alignment: Alignment.center,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  tableNum,
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: textColor,
                                  ),
                                ),
                                if (isOccupied && !isSelected)
                                  const Text(
                                    'Terisi',
                                    style: TextStyle(fontSize: 9, color: AppColors.tableOccupied, fontWeight: FontWeight.bold),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
              const SizedBox(height: 12),

              // Custom Input Meja (misal Meja > 10 / VIP / Outdoor)
              Text(
                'Nomor/Nama Meja Kustom',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textMain(context),
                ),
              ),
              const SizedBox(height: 6),
              TextField(
                controller: _customTableController,
                decoration: const InputDecoration(
                  hintText: 'Misal: 11, 12, VIP-1',
                  prefixIcon: Icon(Icons.meeting_room_outlined),
                ),
                onChanged: (val) {
                  setState(() {
                    _selectedTable = val.trim();
                    if (_selectedTable.isNotEmpty) {
                      _showTableError = false;
                    }
                  });
                },
              ),
              if (_showTableError) ...[
                const SizedBox(height: 6),
                const Text(
                  'Nomor meja wajib diisi untuk pesanan Dine In.',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.danger,
                  ),
                ),
              ],
              const SizedBox(height: 16),
            ],

            // Input Nama Pelanggan & Member Shortcut
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                (_selectedOrderType == 'take_away' ||
                        _selectedOrderType == 'delivery')
                    ? Text.rich(
                        TextSpan(
                          text: 'Nama Pelanggan',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textMain(context),
                          ),
                          children: const [
                            TextSpan(
                              text: ' *',
                              style: TextStyle(color: AppColors.danger),
                            ),
                          ],
                        ),
                      )
                    : Text(
                        'Nama Pelanggan (Opsional)',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textMain(context),
                        ),
                      ),
                TextButton.icon(
                  onPressed: () {
                    // Simpan pilihan tipe pesanan & nomor meja terlebih dahulu agar tidak hilang saat pindah ke Pilih Member WA
                    final cartController = Get.find<CartController>();
                    final tableVal = _customTableController.text.trim().isNotEmpty
                        ? _customTableController.text.trim()
                        : _selectedTable.trim();
                    cartController.setOrderDetails(
                      type: _selectedOrderType,
                      table: _selectedOrderType == 'dine_in' ? tableVal : '',
                      name: _customerController.text.trim(),
                    );
                    Navigator.of(context).pop();
                    MemberSelectorModal.show(context);
                  },
                  icon: Icon(Icons.card_membership_rounded, size: 15, color: AppColors.accent(context)),
                  label: Text(
                    'Pilih Member WA',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppColors.accent(context)),
                  ),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _customerController,
              decoration: const InputDecoration(
                hintText: 'Misal: Kak Rian',
                prefixIcon: Icon(Icons.person_outline),
              ),
              onChanged: (val) {
                if (_showCustomerError && val.trim().isNotEmpty) {
                  setState(() => _showCustomerError = false);
                }
              },
            ),
            if (_showCustomerError) ...[
              const SizedBox(height: 6),
              Text(
                _selectedOrderType == 'delivery'
                    ? 'Nama pelanggan wajib diisi untuk pesanan Delivery.'
                    : 'Nama pelanggan wajib diisi untuk pesanan Take Away.',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.danger,
                ),
              ),
            ],
            const SizedBox(height: 24),

            // Tombol Simpan & Terapkan
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: () {
                  final cartController = Get.find<CartController>();
                  final effectiveTable =
                      _customTableController.text.trim().isNotEmpty
                          ? _customTableController.text.trim()
                          : _selectedTable.trim();
                  final customerName = _customerController.text.trim();

                  if (widget.requireTableForDineIn &&
                      _selectedOrderType == 'dine_in' &&
                      effectiveTable.isEmpty) {
                    setState(() => _showTableError = true);
                    return;
                  }

                  if (widget.requireTableForDineIn &&
                      (_selectedOrderType == 'take_away' ||
                          _selectedOrderType == 'delivery') &&
                      customerName.isEmpty &&
                      cartController.selectedCustomer.value == null) {
                    setState(() => _showCustomerError = true);
                    return;
                  }

                  cartController.setOrderDetails(
                    type: _selectedOrderType,
                    table: _selectedOrderType == 'dine_in' ? effectiveTable : '',
                    name: customerName,
                  );
                  Navigator.of(context).pop(true);
                },
                child: Text(
                  widget.actionLabel ?? 'Terapkan Pengaturan',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOrderTypeButton(String type, String label, IconData icon) {
    final isSelected = _selectedOrderType == type;
    return Expanded(
      child: Material(
        color: isSelected ? AppColors.accentSoft(context) : AppColors.card(context),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            setState(() {
              _selectedOrderType = type;
              if (type != 'dine_in') {
                _showTableError = false;
              }
              if (type != 'take_away' && type != 'delivery') {
                _showCustomerError = false;
              }
            });
          },
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: isSelected ? AppColors.accent(context) : AppColors.border(context),
                width: 1.5,
              ),
            ),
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
        ),
      ),
    );
  }

  Widget _buildLegendDot(Color color, String label) {
    return Row(
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text(label, style: TextStyle(fontSize: 11, color: AppColors.textSub(context))),
      ],
    );
  }
}
