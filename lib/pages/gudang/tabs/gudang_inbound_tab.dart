import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/utils/date_helper.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/empty_data_view.dart';
import '../../../models/stock_movement.dart';
import '../../../services/gudang_service.dart';

class GudangInboundTab extends StatefulWidget {
  final VoidCallback? onFilterChanged;

  const GudangInboundTab({super.key, this.onFilterChanged});

  @override
  GudangInboundTabState createState() => GudangInboundTabState();
}

class GudangInboundTabState extends State<GudangInboundTab> {
  final GudangService _gudangService = GudangService();
  List<StockMovement> _movements = [];
  bool _isLoading = true;
  String _selectedType = 'ALL'; // 'ALL', 'IN', 'OUT', 'ADJUST'
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();

  // Filter Tanggal & Waktu
  DateTime? _selectedFilterDate;
  TimeOfDay? _selectedFilterTime;
  bool _filterTodayOnly = false;

  static const _primaryOrange = Color(0xFFE65100);

  bool get hasActiveDateTimeFilter =>
      _selectedFilterDate != null || _selectedFilterTime != null || _filterTodayOnly;

  bool get isFilterTodayOnly => _filterTodayOnly && _selectedFilterDate == null;

  bool get isFilterAllDates => !_filterTodayOnly && _selectedFilterDate == null && _selectedFilterTime == null;

  Future<void> reload() async {
    await _loadMovements(silent: true);
  }

  @override
  void initState() {
    super.initState();
    _loadMovements();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMovements({bool silent = false}) async {
    if (!silent) {
      setState(() => _isLoading = true);
    }
    final moves = await _gudangService.getStockMovements();
    if (mounted) {
      setState(() {
        _movements = moves;
        _isLoading = false;
      });
    }
  }

  Theme _pickerTheme(BuildContext context, Widget? child) {
    return Theme(
      data: Theme.of(context).copyWith(
        colorScheme: const ColorScheme.light(
          primary: _primaryOrange,
          onPrimary: Colors.white,
          onSurface: Color(0xFF1E293B),
        ),
      ),
      child: child ?? const SizedBox.shrink(),
    );
  }

  /// Filter Tanggal & Jam dalam 1 Alur (DatePicker -> TimePicker)
  Future<void> pickDateTimeFilterCombined() async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: _selectedFilterDate ?? DateTime.now(),
      firstDate: DateTime(2022),
      lastDate: DateTime(2035),
      helpText: 'LANGKAH 1/2: PILIH TANGGAL MUTASI',
      cancelText: 'Batal',
      confirmText: 'Lanjut ke Jam',
      builder: _pickerTheme,
    );

    if (pickedDate == null || !mounted) return;

    final pickedTime = await showTimePicker(
      context: context,
      initialTime: _selectedFilterTime ?? TimeOfDay.now(),
      helpText: 'LANGKAH 2/2: PILIH JAM MUTASI',
      cancelText: 'Lewati Jam',
      confirmText: 'Terapkan Filter',
      builder: _pickerTheme,
    );

    if (!mounted) return;

    setState(() {
      _selectedFilterDate = pickedDate;
      _selectedFilterTime = pickedTime;
      _filterTodayOnly = false;
    });
    widget.onFilterChanged?.call();
  }

  /// Filter Tanggal Saja (DatePicker)
  Future<void> pickDateFilter() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedFilterDate ?? DateTime.now(),
      firstDate: DateTime(2022),
      lastDate: DateTime(2035),
      helpText: 'Pilih Tanggal Mutasi Stok',
      cancelText: 'Batal',
      confirmText: 'Pilih',
      builder: _pickerTheme,
    );

    if (picked != null && mounted) {
      setState(() {
        _selectedFilterDate = picked;
        _filterTodayOnly = false;
      });
      widget.onFilterChanged?.call();
    }
  }

  /// Filter Jam Saja (TimePicker)
  Future<void> pickTimeFilter() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _selectedFilterTime ?? TimeOfDay.now(),
      helpText: 'Pilih Jam Mutasi Stok',
      cancelText: 'Batal',
      confirmText: 'Pilih',
      builder: _pickerTheme,
    );

    if (picked != null && mounted) {
      setState(() {
        _selectedFilterTime = picked;
      });
      widget.onFilterChanged?.call();
    }
  }

  /// Filter Hari Ini Saja
  void setTodayFilter() {
    setState(() {
      _filterTodayOnly = true;
      _selectedFilterDate = null;
      _selectedFilterTime = null;
    });
    widget.onFilterChanged?.call();
  }

  /// Reset Filter Tanggal & Jam (Tampilkan Semua)
  void resetDateTimeFilter() {
    setState(() {
      _selectedFilterDate = null;
      _selectedFilterTime = null;
      _filterTodayOnly = false;
    });
    widget.onFilterChanged?.call();
  }

  List<StockMovement> get _filteredMovements {
    final now = DateTime.now();
    return _movements.where((m) {
      final matchesType = _selectedType == 'ALL' || m.type.toUpperCase() == _selectedType;
      if (!matchesType) return false;

      // Filter tanggal & waktu
      if (_selectedFilterDate != null || _filterTodayOnly || _selectedFilterTime != null) {
        final epoch = m.createdAtEpochMs;
        if (epoch == null || epoch <= 0) return false;
        final dt = DateTime.fromMillisecondsSinceEpoch(epoch);

        if (_selectedFilterDate != null) {
          if (dt.year != _selectedFilterDate!.year ||
              dt.month != _selectedFilterDate!.month ||
              dt.day != _selectedFilterDate!.day) {
            return false;
          }
        } else if (_filterTodayOnly) {
          if (dt.year != now.year || dt.month != now.month || dt.day != now.day) {
            return false;
          }
        }

        if (_selectedFilterTime != null) {
          if (dt.hour != _selectedFilterTime!.hour) {
            return false;
          }
        }
      }

      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final pName = (m.productName ?? '').toLowerCase();
      final sName = (m.supplierName ?? '').toLowerCase();
      final note = (m.note ?? '').toLowerCase();
      final ref = (m.referenceNo ?? '').toLowerCase();

      return pName.contains(q) || sName.contains(q) || note.contains(q) || ref.contains(q);
    }).toList();
  }

  String _activeFilterLabel(BuildContext context) {
    final parts = <String>[];
    if (_selectedFilterDate != null) {
      parts.add(DateFormat('dd/MM/yyyy').format(_selectedFilterDate!));
    } else if (_filterTodayOnly) {
      parts.add('Hari Ini');
    }
    if (_selectedFilterTime != null) {
      parts.add('Jam ${_selectedFilterTime!.format(context)}');
    }
    return parts.join(' • ');
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredMovements;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      body: Column(
        children: [
          // ── BANNER INDIKATOR FILTER TANGGAL / JAM AKTIF ────────────────
          if (hasActiveDateTimeFilter)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.amber.shade50,
                border: Border(bottom: BorderSide(color: Colors.amber.shade200)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.filter_alt_rounded, size: 16, color: _primaryOrange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Filter Aktif: ${_activeFilterLabel(context)}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _primaryOrange,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: resetDateTimeFilter,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: Colors.red.shade100,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.close_rounded, size: 13, color: Colors.red),
                          SizedBox(width: 3),
                          Text(
                            'Reset',
                            style: TextStyle(fontSize: 11, color: Colors.red, fontWeight: FontWeight.bold),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // ── SEARCH BAR & FILTER MUTASI ────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            color: Colors.white,
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        onChanged: (val) => setState(() => _searchQuery = val.trim()),
                        decoration: InputDecoration(
                          hintText: 'Cari produk, supplier, atau nomor dokumen...',
                          hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade400),
                          prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Color(0xFF9E9E9E)),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear, size: 18),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: const Color(0xFFF3F4F6),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide.none,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Shortcut Cepat Pilih Tanggal & Jam
                    Tooltip(
                      message: 'Filter Tanggal & Jam',
                      child: InkWell(
                        onTap: pickDateTimeFilterCombined,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          height: 44,
                          width: 44,
                          decoration: BoxDecoration(
                            color: hasActiveDateTimeFilter ? _primaryOrange : const Color(0xFFFFF7ED),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: hasActiveDateTimeFilter ? _primaryOrange : const Color(0xFFFFEDD5),
                            ),
                          ),
                          child: Icon(
                            Icons.calendar_month_rounded,
                            size: 20,
                            color: hasActiveDateTimeFilter ? Colors.white : _primaryOrange,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildFilterChip('Semua Mutasi', 'ALL', _primaryOrange),
                      const SizedBox(width: 8),
                      _buildFilterChip('Masuk (IN)', 'IN', Colors.green.shade700),
                      const SizedBox(width: 8),
                      _buildFilterChip('Keluar / Retur (OUT)', 'OUT', Colors.red.shade700),
                      const SizedBox(width: 8),
                      _buildFilterChip('Opname (ADJUST)', 'ADJUST', Colors.blueGrey.shade700),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // ── DAFTAR MUTASI STOK ─────────────────────────────────────────
          Expanded(
            child: _isLoading
                ? ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: 6,
                    itemBuilder: (_, _) => const SkeletonTransactionTile(),
                  )
                : filtered.isEmpty
                    ? EmptyDataView(
                        icon: Icons.swap_vert_rounded,
                        title: hasActiveDateTimeFilter
                            ? 'Tidak Ada Mutasi Pada Filter Ini'
                            : 'Riwayat Mutasi Kosong',
                        subtitle: hasActiveDateTimeFilter
                            ? 'Coba ubah atau reset filter tanggal/jam yang dipilih.'
                            : 'Pencatatan barang masuk, keluar, atau penyesuaian stok akan muncul di sini.',
                        actionLabel: hasActiveDateTimeFilter ? 'Reset Filter' : 'Muat Ulang',
                        onAction: hasActiveDateTimeFilter ? resetDateTimeFilter : _loadMovements,
                      )
                    : RefreshIndicator(
                        color: _primaryOrange,
                        onRefresh: _loadMovements,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final move = filtered[index];
                            final isIn = move.isIn;
                            final isAdjust = move.isAdjust;

                            return Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.grey.shade200),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.03),
                                    blurRadius: 6,
                                    offset: const Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  CircleAvatar(
                                    radius: 20,
                                    backgroundColor: isIn
                                        ? Colors.green.shade50
                                        : isAdjust
                                            ? Colors.blueGrey.shade50
                                            : Colors.red.shade50,
                                    child: Icon(
                                      isIn
                                          ? Icons.arrow_downward_rounded
                                          : isAdjust
                                              ? Icons.tune_rounded
                                              : Icons.arrow_upward_rounded,
                                      color: isIn
                                          ? Colors.green.shade700
                                          : isAdjust
                                              ? Colors.blueGrey.shade700
                                              : Colors.red.shade700,
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                          children: [
                                            Expanded(
                                              child: Text(
                                                move.productName ?? 'Produk ID #${move.productId}',
                                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            Text(
                                              move.quantityDelta >= 0 ? '+${move.quantityDelta}' : '${move.quantityDelta}',
                                              style: TextStyle(
                                                fontWeight: FontWeight.w900,
                                                fontSize: 15,
                                                color: isIn
                                                    ? Colors.green.shade800
                                                    : isAdjust
                                                        ? Colors.blueGrey.shade800
                                                        : Colors.red.shade800,
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          move.note ?? (isIn ? 'Pemasukan stok' : 'Koreksi stok opname'),
                                          style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                                        ),
                                        if (move.supplierName != null && move.supplierName!.isNotEmpty) ...[
                                          const SizedBox(height: 5),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF3F4F6),
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(color: const Color(0xFFE5E7EB)),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Icons.business_outlined, size: 11, color: Color(0xFF4B5563)),
                                                const SizedBox(width: 4),
                                                Text(
                                                  move.supplierName!,
                                                  style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: Color(0xFF374151)),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                        if (move.referenceNo != null && move.referenceNo!.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text(
                                            'Ref: ${move.referenceNo}',
                                            style: const TextStyle(fontSize: 10.5, color: Color(0xFF6B7280), fontStyle: FontStyle.italic),
                                          ),
                                        ],
                                        const SizedBox(height: 5),
                                        Text(
                                          DateHelper.formatEpochMs(move.createdAtEpochMs),
                                          style: TextStyle(fontSize: 10, color: Colors.grey.shade400),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value, Color activeColor) {
    final isSelected = _selectedType == value;
    return ChoiceChip(
      showCheckmark: false,
      label: Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
      selected: isSelected,
      selectedColor: activeColor,
      labelStyle: TextStyle(color: isSelected ? Colors.white : const Color(0xFF333333)),
      backgroundColor: Colors.grey.shade100,
      onSelected: (_) => setState(() => _selectedType = value),
    );
  }
}
