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

  bool get isFilterAllDates =>
      !_filterTodayOnly && _selectedFilterDate == null && _selectedFilterTime == null;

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
      final uName = (m.userName ?? '').toLowerCase();
      final note = (m.note ?? '').toLowerCase();
      final ref = (m.referenceNo ?? '').toLowerCase();

      return pName.contains(q) ||
          sName.contains(q) ||
          uName.contains(q) ||
          note.contains(q) ||
          ref.contains(q);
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

  String _formatDateHeader(int? epochMs) {
    if (epochMs == null || epochMs <= 0) return 'Tanggal Tidak Diketahui';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diffDays = today.difference(target).inDays;

    final dd = dt.day.toString().padLeft(2, '0');
    final datePart = '$dd ${months[dt.month - 1]} ${dt.year}';

    if (diffDays == 0) return 'Hari Ini — $datePart';
    if (diffDays == 1) return 'Kemarin — $datePart';
    return datePart;
  }

  String _dateGroupKey(int? epochMs) {
    if (epochMs == null || epochMs <= 0) return 'unknown';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  String _formatTimeOnly(int? epochMs) {
    if (epochMs == null || epochMs <= 0) return '--:--';
    final dt = DateTime.fromMillisecondsSinceEpoch(epochMs);
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  void _showMovementDetail(StockMovement move) {
    final isIn = move.isIn;
    final isAdjust = move.isAdjust;
    final typeLabel = isIn ? 'Stok Masuk' : (isAdjust ? 'Stock Opname' : 'Barang Keluar / Retur');
    final accentColor = isIn
        ? const Color(0xFF059669)
        : (isAdjust ? const Color(0xFF4F46E5) : const Color(0xFFDC2626));

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    move.productName ?? 'Produk #${move.productId}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${move.quantityDelta >= 0 ? '+${move.quantityDelta}' : '${move.quantityDelta}'} pcs',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: accentColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            _detailRow('Jenis Mutasi', typeLabel),
            _detailRow('Waktu', DateHelper.formatEpochMs(move.createdAtEpochMs)),
            _detailRow('Petugas', move.userName ?? 'Sistem'),
            if (move.supplierName != null && move.supplierName!.isNotEmpty)
              _detailRow('Supplier', move.supplierName!),
            if (move.referenceNo != null && move.referenceNo!.isNotEmpty)
              _detailRow('No. Referensi', move.referenceNo!),
            _detailRow('Catatan', move.note ?? '-'),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: TextStyle(fontSize: 12.5, color: Colors.grey.shade600)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
            ),
          ),
        ],
      ),
    );
  }

  /// Susun item menjadi list gabungan header tanggal + card mutasi
  List<_TimelineEntry> _buildTimelineEntries(List<StockMovement> list) {
    final entries = <_TimelineEntry>[];
    String? lastKey;
    for (final m in list) {
      final key = _dateGroupKey(m.createdAtEpochMs);
      if (key != lastKey) {
        entries.add(_TimelineEntry.header(_formatDateHeader(m.createdAtEpochMs)));
        lastKey = key;
      }
      entries.add(_TimelineEntry.item(m));
    }
    return entries;
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredMovements;
    final timeline = _buildTimelineEntries(filtered);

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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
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
                          hintText: 'Cari produk, supplier, petugas, atau ref...',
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
                      _buildFilterChip('Masuk (IN)', 'IN', const Color(0xFF059669)),
                      const SizedBox(width: 8),
                      _buildFilterChip('Keluar / Retur (OUT)', 'OUT', const Color(0xFFDC2626)),
                      const SizedBox(width: 8),
                      _buildFilterChip('Opname (ADJUST)', 'ADJUST', const Color(0xFF4F46E5)),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),

          // ── DAFTAR RIWAYAT STOK GROUPED BY TANGGAL ─────────────────────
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
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                          itemCount: timeline.length,
                          itemBuilder: (context, index) {
                            final entry = timeline[index];
                            if (entry.headerTitle != null) {
                              return Padding(
                                padding: EdgeInsets.only(top: index == 0 ? 2 : 14, bottom: 8, left: 2),
                                child: Text(
                                  entry.headerTitle!,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF475569),
                                  ),
                                ),
                              );
                            }

                            final move = entry.movement!;
                            return _buildMovementCard(move);
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildMovementCard(StockMovement move) {
    final isIn = move.isIn;
    final isAdjust = move.isAdjust;

    final Color bgCircle;
    final Color iconColor;
    final Color qtyColor;
    final IconData iconData;

    if (isIn) {
      bgCircle = const Color(0xFFD1FAE5);
      iconColor = const Color(0xFF059669);
      qtyColor = const Color(0xFF059669);
      iconData = Icons.arrow_downward_rounded;
    } else if (isAdjust) {
      bgCircle = const Color(0xFFE0E7FF);
      iconColor = const Color(0xFF4F46E5);
      qtyColor = const Color(0xFF4338CA);
      iconData = Icons.sync_rounded;
    } else {
      bgCircle = const Color(0xFFFEE2E2);
      iconColor = const Color(0xFFDC2626);
      qtyColor = const Color(0xFFDC2626);
      iconData = Icons.arrow_upward_rounded;
    }

    final actor = (move.userName != null && move.userName!.trim().isNotEmpty)
        ? move.userName!.trim()
        : (move.supplierName != null && move.supplierName!.trim().isNotEmpty
            ? move.supplierName!.trim()
            : 'Sistem');
    final timeStr = _formatTimeOnly(move.createdAtEpochMs);
    final refLine = (move.referenceNo != null && move.referenceNo!.trim().isNotEmpty)
        ? move.referenceNo!.trim()
        : ((move.note != null && move.note!.trim().isNotEmpty) ? move.note!.trim() : '#MOV-${move.id}');
    final deltaStr = move.quantityDelta >= 0 ? '+${move.quantityDelta} pcs' : '${move.quantityDelta} pcs';

    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.025),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _showMovementDetail(move),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: bgCircle,
                child: Icon(iconData, color: iconColor, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      move.productName ?? 'Produk #${move.productId}',
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$actor • $timeStr',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: Color(0xFF64748B),
                        fontWeight: FontWeight.w500,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      refLine,
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'monospace',
                        color: Color(0xFF64748B),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                deltaStr,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: qtyColor,
                ),
              ),
            ],
          ),
        ),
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

class _TimelineEntry {
  final String? headerTitle;
  final StockMovement? movement;

  const _TimelineEntry.header(this.headerTitle) : movement = null;
  const _TimelineEntry.item(this.movement) : headerTitle = null;
}
