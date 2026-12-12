import 'package:flutter/material.dart';
import '../../core/utils/date_helper.dart';
import '../../core/widgets/app_skeleton.dart';
import '../../core/widgets/empty_data_view.dart';
import '../../models/supplier.dart';
import '../../models/supplier_mutation.dart';
import '../../services/supplier_service.dart';

class GudangSupplierMutationsPage extends StatefulWidget {
  final Supplier supplier;

  const GudangSupplierMutationsPage({super.key, required this.supplier});

  @override
  State<GudangSupplierMutationsPage> createState() => _GudangSupplierMutationsPageState();
}

class _GudangSupplierMutationsPageState extends State<GudangSupplierMutationsPage> {
  final SupplierService _supplierService = SupplierService();
  final TextEditingController _searchController = TextEditingController();

  String _selectedFilter = 'ALL'; // ALL, IN, OUT
  DateTime? _startDate;
  DateTime? _endDate;
  bool _isLoading = true;
  List<SupplierMutation> _allMutations = [];
  Map<String, dynamic> _summary = {'totalIn': 0, 'totalOut': 0, 'net': 0};

  static const _primaryOrange = Color(0xFFE65100);

  @override
  void initState() {
    super.initState();
    _loadMutations();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadMutations() async {
    setState(() => _isLoading = true);
    final result = await _supplierService.getSupplierMutations(
      widget.supplier.id,
      type: _selectedFilter == 'ALL' ? null : _selectedFilter,
      startDate: _startDate,
      endDate: _endDate,
    );

    if (mounted) {
      setState(() {
        _allMutations = (result['mutations'] as List<SupplierMutation>?) ?? [];
        _summary = (result['summary'] as Map<String, dynamic>?) ?? {
          'totalIn': 0,
          'totalOut': 0,
          'net': 0,
        };
        _isLoading = false;
      });
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: _startDate != null && _endDate != null
          ? DateTimeRange(start: _startDate!, end: _endDate!)
          : DateTimeRange(
              start: now.subtract(const Duration(days: 30)),
              end: now,
            ),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'Pilih Rentang Tanggal Pasokan',
      cancelText: 'Batal',
      confirmText: 'Terapkan',
      saveText: 'Pilih',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: _primaryOrange,
              onPrimary: Colors.white,
              onSurface: Color(0xFF1E293B),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _startDate = picked.start;
        _endDate = picked.end;
      });
      _loadMutations();
    }
  }

  void _clearDateRange() {
    setState(() {
      _startDate = null;
      _endDate = null;
    });
    _loadMutations();
  }

  String _formatShortDate(DateTime dt) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    return '${dt.day} ${months[dt.month - 1]}';
  }

  String _formatFullDate(DateTime dt) {
    const months = [
      'Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni',
      'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'
    ];
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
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

  List<SupplierMutation> get _filteredMutations {
    final query = _searchController.text.trim().toLowerCase();

    return _allMutations.where((m) {
      final matchesQuery = query.isEmpty ||
          m.productName.toLowerCase().contains(query) ||
          (m.barcode != null && m.barcode!.toLowerCase().contains(query)) ||
          (m.referenceNo != null && m.referenceNo!.toLowerCase().contains(query)) ||
          (m.note != null && m.note!.toLowerCase().contains(query)) ||
          (m.userName != null && m.userName!.toLowerCase().contains(query));
      if (!matchesQuery) return false;

      if (_startDate != null) {
        final startMs = DateTime(_startDate!.year, _startDate!.month, _startDate!.day).millisecondsSinceEpoch;
        if ((m.createdAtEpochMs ?? 0) < startMs) return false;
      }
      if (_endDate != null) {
        final endMs = DateTime(_endDate!.year, _endDate!.month, _endDate!.day, 23, 59, 59, 999).millisecondsSinceEpoch;
        if ((m.createdAtEpochMs ?? 0) > endMs) return false;
      }

      return true;
    }).toList();
  }

  List<_SupplierTimelineEntry> _buildTimelineEntries(List<SupplierMutation> list) {
    final entries = <_SupplierTimelineEntry>[];
    String? lastKey;
    for (final m in list) {
      final key = _dateGroupKey(m.createdAtEpochMs);
      if (key != lastKey) {
        entries.add(_SupplierTimelineEntry.header(_formatDateHeader(m.createdAtEpochMs)));
        lastKey = key;
      }
      entries.add(_SupplierTimelineEntry.item(m));
    }
    return entries;
  }

  void _showMutationDetail(SupplierMutation item) {
    final isIn = item.type == 'IN';
    final accentColor = isIn ? const Color(0xFF059669) : const Color(0xFFDC2626);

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
                    item.productName,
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
                    '${isIn ? "+" : ""}${item.quantityDelta} pcs',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: accentColor),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Divider(height: 1),
            const SizedBox(height: 12),
            _detailRow('Jenis', isIn ? 'Barang Masuk (Pasokan)' : 'Retur / Barang Keluar'),
            _detailRow('Supplier', widget.supplier.name),
            _detailRow('Waktu', DateHelper.formatEpochMs(item.createdAtEpochMs)),
            _detailRow('Petugas', item.userName ?? 'Admin Gudang'),
            if (item.barcode != null && item.barcode!.isNotEmpty)
              _detailRow('Barcode', item.barcode!),
            if (item.referenceNo != null && item.referenceNo!.isNotEmpty)
              _detailRow('No. Referensi', item.referenceNo!),
            _detailRow('Catatan', (item.note != null && item.note!.isNotEmpty) ? item.note! : '-'),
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
            width: 105,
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

  @override
  Widget build(BuildContext context) {
    final totalIn = _summary['totalIn'] ?? 0;
    final totalOut = _summary['totalOut'] ?? 0;
    final net = _summary['net'] ?? (totalIn - totalOut);
    final filtered = _filteredMutations;
    final timeline = _buildTimelineEntries(filtered);

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: _primaryOrange,
        foregroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Riwayat Pasokan Rekanan',
              style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: Colors.white),
            ),
            Text(
              widget.supplier.name,
              style: TextStyle(
                fontSize: 11.5,
                color: Colors.white.withValues(alpha: 0.9),
                fontWeight: FontWeight.normal,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: _startDate != null
                ? 'Filter Aktif: ${_formatShortDate(_startDate!)} - ${_formatShortDate(_endDate!)}'
                : 'Filter Rentang Tanggal',
            icon: Badge(
              isLabelVisible: _startDate != null,
              backgroundColor: Colors.amberAccent,
              smallSize: 8,
              child: const Icon(Icons.calendar_month_rounded, color: Colors.white, size: 22),
            ),
            onPressed: _pickDateRange,
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // ── COMPACT SUPPLIER HEADER + KPI + SEARCH + CHIPS ──────────────
          Container(
            color: Colors.white,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Info Rekanan Ringkas
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: _primaryOrange.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.business_rounded, color: _primaryOrange, size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.supplier.name,
                            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 1),
                          Text(
                            [
                              if (widget.supplier.contactPerson != null && widget.supplier.contactPerson!.isNotEmpty)
                                'PIC: ${widget.supplier.contactPerson}',
                              if (widget.supplier.phone != null && widget.supplier.phone!.isNotEmpty)
                                widget.supplier.phone!,
                            ].join('  •  '),
                            style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // 3 Compact KPI Boxes
                Row(
                  children: [
                    Expanded(
                      child: _buildCompactKpi(
                        title: 'Masuk',
                        value: '+$totalIn',
                        textColor: const Color(0xFF047857),
                        bgColor: const Color(0xFFECFDF5),
                        borderColor: const Color(0xFFA7F3D0),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildCompactKpi(
                        title: 'Retur',
                        value: totalOut > 0 ? '-$totalOut' : '0',
                        textColor: const Color(0xFFBE123C),
                        bgColor: const Color(0xFFFFF1F2),
                        borderColor: const Color(0xFFFECDD3),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildCompactKpi(
                        title: 'Net Saldo',
                        value: '${net >= 0 ? "+" : ""}$net',
                        textColor: _primaryOrange,
                        bgColor: const Color(0xFFFFF7ED),
                        borderColor: const Color(0xFFFFEDD5),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Banner Rentang Tanggal Aktif
                if (_startDate != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF7ED),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: const Color(0xFFFFEDD5)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.event_note_rounded, size: 15, color: _primaryOrange),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Periode: ${_formatFullDate(_startDate!)} s/d ${_formatFullDate(_endDate!)}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: _primaryOrange),
                          ),
                        ),
                        InkWell(
                          onTap: _clearDateRange,
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.red.shade50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: Colors.red.shade200),
                            ),
                            child: Text(
                              'Reset',
                              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Colors.red.shade700),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Search Bar
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Cari barang, ref, petugas, atau catatan...',
                    hintStyle: TextStyle(fontSize: 12.5, color: Colors.grey.shade400),
                    prefixIcon: const Icon(Icons.search_rounded, size: 19, color: Color(0xFF9E9E9E)),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: const Color(0xFFF3F4F6),
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Filter Chips (Pas muat 1 layar tanpa terpotong)
                Row(
                  children: [
                    _buildFilterChip('Semua', 'ALL', _primaryOrange),
                    const SizedBox(width: 8),
                    _buildFilterChip('Masuk (IN)', 'IN', const Color(0xFF059669)),
                    const SizedBox(width: 8),
                    _buildFilterChip('Retur (OUT)', 'OUT', const Color(0xFFDC2626)),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE5E7EB)),

          // ── DAFTAR RIWAYAT PASOKAN GROUPED PER TANGGAL ──────────────────
          Expanded(
            child: _isLoading
                ? ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: 5,
                    itemBuilder: (_, _) => const SkeletonProductTile(),
                  )
                : filtered.isEmpty
                    ? EmptyDataView(
                        icon: Icons.history_rounded,
                        title: 'Belum Ada Riwayat Mutasi',
                        subtitle: _startDate != null || _searchController.text.isNotEmpty
                            ? 'Tidak ada mutasi yang sesuai dengan filter atau rentang tanggal yang dipilih.'
                            : 'Belum ada catatan transaksi barang masuk atau retur untuk supplier ini.',
                        actionLabel: 'Muat Ulang',
                        onAction: _loadMutations,
                      )
                    : RefreshIndicator(
                        color: _primaryOrange,
                        onRefresh: _loadMutations,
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

                            return _buildMutationCard(entry.mutation!);
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }

  Widget _buildMutationCard(SupplierMutation item) {
    final isIn = item.type == 'IN';
    final bgCircle = isIn ? const Color(0xFFD1FAE5) : const Color(0xFFFEE2E2);
    final accentColor = isIn ? const Color(0xFF059669) : const Color(0xFFDC2626);
    final iconData = isIn ? Icons.arrow_downward_rounded : Icons.arrow_upward_rounded;

    final actor = (item.userName != null && item.userName!.trim().isNotEmpty)
        ? item.userName!.trim()
        : 'Admin Gudang';
    final timeStr = _formatTimeOnly(item.createdAtEpochMs);
    final subInfo = (item.referenceNo != null && item.referenceNo!.trim().isNotEmpty)
        ? item.referenceNo!.trim()
        : ((item.note != null && item.note!.trim().isNotEmpty) ? item.note!.trim() : '-');
    final deltaStr = '${isIn ? "+" : ""}${item.quantityDelta} pcs';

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
        onTap: () => _showMutationDetail(item),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: bgCircle,
                child: Icon(iconData, color: accentColor, size: 19),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.productName,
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
                    if (subInfo != '-') ...[
                      const SizedBox(height: 2),
                      Text(
                        subInfo,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF64748B),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Text(
                deltaStr,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: accentColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCompactKpi({
    required String title,
    required String value,
    required Color textColor,
    required Color bgColor,
    required Color borderColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Text(
              title,
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: textColor),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          const SizedBox(width: 4),
          Text(
            value,
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w900, color: textColor),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String value, Color color) {
    final isSelected = _selectedFilter == value;
    return InkWell(
      onTap: () {
        if (_selectedFilter != value) {
          setState(() => _selectedFilter = value);
          _loadMutations();
        }
      },
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6.5),
        decoration: BoxDecoration(
          color: isSelected ? color : const Color(0xFFF3F4F6),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : const Color(0xFF374151),
          ),
        ),
      ),
    );
  }
}

class _SupplierTimelineEntry {
  final String? headerTitle;
  final SupplierMutation? mutation;

  const _SupplierTimelineEntry.header(this.headerTitle) : mutation = null;
  const _SupplierTimelineEntry.item(this.mutation) : headerTitle = null;
}
