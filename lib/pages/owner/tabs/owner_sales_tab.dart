import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/utils/date_helper.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/empty_data_view.dart';
import '../../../core/widgets/smooth_animations.dart';
import '../../../models/owner_models.dart';
import '../../../services/owner_service.dart';
import '../../pos/receipt_webview_page.dart';
import '../widgets/owner_report_webview_page.dart';

class OwnerSalesTab extends StatefulWidget {
  const OwnerSalesTab({super.key});

  @override
  State<OwnerSalesTab> createState() => _OwnerSalesTabState();
}

class _OwnerSalesTabState extends State<OwnerSalesTab> {
  static const Color _ownerTeal = Color(0xFF00796B);
  static const Color _ownerTealLight = Color(0xFFE0F2F1);

  final OwnerService _ownerService = OwnerService();
  final TextEditingController _searchController = TextEditingController();

  String _selectedFilter = 'today';
  DateTime? _customStartDate;
  DateTime? _customEndDate;
  bool _isLoading = true;
  String? _errorMessage;
  OwnerSalesData? _salesData;
  String _searchQuery = '';

  final List<Map<String, String>> _filterOptions = const [
    {'key': 'today', 'label': 'Hari Ini'},
    {'key': '7d', 'label': '7 Hari'},
    {'key': '30d', 'label': '30 Hari'},
    {'key': 'month', 'label': 'Bulan Ini'},
    {'key': 'all', 'label': 'Semua'},
  ];

  bool get _hasCustomDate => _customStartDate != null;

  @override
  void initState() {
    super.initState();
    _loadSalesData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _toIsoDate(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);

  String _formatDateShort(DateTime dt) {
    try {
      return DateFormat('dd MMM yyyy', 'id_ID').format(dt);
    } catch (_) {
      return DateFormat('dd MMM yyyy').format(dt);
    }
  }

  String get _activePeriodLabel {
    if (_customStartDate != null) {
      final start = _customStartDate!;
      final end = _customEndDate ?? start;
      if (start.year == end.year &&
          start.month == end.month &&
          start.day == end.day) {
        return _formatDateShort(start);
      }
      return '${_formatDateShort(start)} - ${_formatDateShort(end)}';
    }
    return _salesData?.filterLabel ??
        _filterOptions.firstWhere(
          (o) => o['key'] == _selectedFilter,
          orElse: () => {'label': 'Hari Ini'},
        )['label']!;
  }

  Future<void> _loadSalesData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await _ownerService.getSalesReport(
        filter: _hasCustomDate ? 'custom' : _selectedFilter,
        startDate: _customStartDate != null ? _toIsoDate(_customStartDate!) : null,
        endDate: _customEndDate != null ? _toIsoDate(_customEndDate!) : null,
      );
      if (!mounted) return;

      if (data != null) {
        setState(() {
          _salesData = data;
          _isLoading = false;
        });
      } else {
        setState(() {
          _errorMessage = 'Gagal memuat laporan penjualan.';
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Terjadi kesalahan: $e';
        _isLoading = false;
      });
    }
  }

  Future<void> _showDateFilterOptions() async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const Text(
                'Filter Tanggal Penjualan',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                'Pilih satu tanggal spesifik atau rentang beberapa hari.',
                style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
              ),
              const SizedBox(height: 12),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                tileColor: const Color(0xFFF8FAFC),
                leading: const CircleAvatar(
                  backgroundColor: _ownerTealLight,
                  child: Icon(Icons.today_rounded, color: _ownerTeal, size: 20),
                ),
                title: const Text('Pilih 1 Tanggal', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: const Text('Lihat riwayat transaksi pada hari tertentu', style: TextStyle(fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickSingleDate();
                },
              ),
              const SizedBox(height: 8),
              ListTile(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                tileColor: const Color(0xFFF8FAFC),
                leading: const CircleAvatar(
                  backgroundColor: _ownerTealLight,
                  child: Icon(Icons.date_range_rounded, color: _ownerTeal, size: 20),
                ),
                title: const Text('Pilih Rentang Tanggal', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
                subtitle: const Text('Tentukan tanggal mulai sampai tanggal akhir', style: TextStyle(fontSize: 12)),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickDateRange();
                },
              ),
              if (_hasCustomDate) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: TextButton.icon(
                    onPressed: () {
                      Navigator.pop(ctx);
                      _resetCustomDate();
                    },
                    icon: const Icon(Icons.restart_alt_rounded, size: 18),
                    label: const Text('Reset ke Hari Ini'),
                    style: TextButton.styleFrom(foregroundColor: Colors.red.shade700),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _pickSingleDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _customStartDate ?? now,
      firstDate: DateTime(2023),
      lastDate: now,
      helpText: 'PILIH TANGGAL PENJUALAN',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: _ownerTeal,
            onPrimary: Colors.white,
            surface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      setState(() {
        _customStartDate = picked;
        _customEndDate = picked;
      });
      _loadSalesData();
    }
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2023),
      lastDate: now,
      initialDateRange: _customStartDate != null
          ? DateTimeRange(start: _customStartDate!, end: _customEndDate ?? _customStartDate!)
          : DateTimeRange(start: now.subtract(const Duration(days: 6)), end: now),
      helpText: 'PILIH RENTANG TANGGAL',
      saveText: 'TERAPKAN',
      builder: (context, child) => Theme(
        data: Theme.of(context).copyWith(
          colorScheme: const ColorScheme.light(
            primary: _ownerTeal,
            onPrimary: Colors.white,
            surface: Colors.white,
          ),
        ),
        child: child!,
      ),
    );

    if (picked != null) {
      setState(() {
        _customStartDate = picked.start;
        _customEndDate = picked.end;
      });
      _loadSalesData();
    }
  }

  void _resetCustomDate() {
    setState(() {
      _customStartDate = null;
      _customEndDate = null;
      _selectedFilter = 'today';
    });
    _loadSalesData();
  }

  void _openPrintReport() {
    final url = _ownerService.getSalesPrintUrl(
      filter: _hasCustomDate ? 'custom' : _selectedFilter,
      startDate: _customStartDate != null ? _toIsoDate(_customStartDate!) : null,
      endDate: _customEndDate != null ? _toIsoDate(_customEndDate!) : null,
      search: _searchQuery,
    );

    OwnerReportWebViewPage.open(
      context,
      reportUrl: url,
      title: 'Cetak Laporan Penjualan',
      subtitle: 'Periode: $_activePeriodLabel',
      printJobName: 'Laporan_Penjualan_${_toIsoDate(DateTime.now())}',
    );
  }

  List<OwnerRecentSaleItem> get _filteredSales {
    final list = _salesData?.sales ?? [];
    if (_searchQuery.trim().isEmpty) return list;
    final q = _searchQuery.trim().toLowerCase();
    return list.where((s) {
      return s.transactionId.toLowerCase().contains(q) ||
          s.cashierName.toLowerCase().contains(q) ||
          s.paymentMethod.toLowerCase().contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _buildHeaderAndFilterBar(),
        Expanded(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 240),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            child: _isLoading
                ? const Padding(
                    key: ValueKey('sales_loading'),
                    padding: EdgeInsets.all(16),
                    child: SkeletonDashboard(hasBanner: false),
                  )
                : _errorMessage != null || _salesData == null
                    ? Center(
                        key: const ValueKey('sales_error'),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.receipt_long_rounded, size: 56, color: Colors.grey.shade400),
                              const SizedBox(height: 12),
                              Text(
                                _errorMessage ?? 'Data penjualan tidak tersedia',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontSize: 13, color: Colors.black87),
                              ),
                              const SizedBox(height: 14),
                              ElevatedButton.icon(
                                onPressed: _loadSalesData,
                                icon: const Icon(Icons.refresh_rounded, size: 18),
                                label: const Text('Coba Lagi'),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: _ownerTeal,
                                  foregroundColor: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : RefreshIndicator(
                        key: const ValueKey('sales_loaded'),
                        onRefresh: _loadSalesData,
                        color: _ownerTeal,
                        child: _buildVirtualizedSalesScroll(),
                      ),
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderAndFilterBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: Colors.grey.shade200)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Riwayat & Analitik Penjualan',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Icon(Icons.calendar_today_rounded, size: 12, color: _hasCustomDate ? _ownerTeal : Colors.grey.shade600),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'Periode: $_activePeriodLabel',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: _hasCustomDate ? FontWeight.w700 : FontWeight.w500,
                              color: _hasCustomDate ? _ownerTeal : Colors.grey.shade600,
                            ),
                          ),
                        ),
                        if (_hasCustomDate) ...[
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: _resetCustomDate,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: Colors.red.shade50,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                'Reset',
                                style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Colors.red.shade700),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _showDateFilterOptions,
                icon: Icon(
                  Icons.date_range_rounded,
                  size: 16,
                  color: _hasCustomDate ? Colors.white : _ownerTeal,
                ),
                label: Text(
                  'Tanggal',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _hasCustomDate ? Colors.white : _ownerTeal,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: _hasCustomDate ? _ownerTeal : Colors.white,
                  side: const BorderSide(color: _ownerTeal),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(width: 6),
              ElevatedButton.icon(
                onPressed: _isLoading ? null : _openPrintReport,
                icon: const Icon(Icons.print_rounded, size: 16),
                label: const Text(
                  'Cetak',
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: _ownerTeal,
                  foregroundColor: Colors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _filterOptions.map((opt) {
                final key = opt['key']!;
                final isSelected = !_hasCustomDate && _selectedFilter == key;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(opt['label']!),
                    selected: isSelected,
                    selectedColor: _ownerTealLight,
                    backgroundColor: const Color(0xFFF1F5F9),
                    side: BorderSide(
                      color: isSelected ? _ownerTeal : Colors.transparent,
                    ),
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? _ownerTeal : Colors.grey.shade700,
                    ),
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) {
                      setState(() {
                        _customStartDate = null;
                        _customEndDate = null;
                        _selectedFilter = key;
                      });
                      _loadSalesData();
                    },
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildKpiGrid(OwnerSalesData data) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.95,
      children: [
        _buildKpiCard(
          label: 'Total Omzet',
          value: formatRupiah(data.revenue),
          icon: Icons.payments_rounded,
          color: _ownerTeal,
          bgColor: _ownerTealLight,
        ),
        _buildKpiCard(
          label: 'Total Transaksi',
          value: '${data.txCount} Struk',
          icon: Icons.receipt_rounded,
          color: const Color(0xFF1D4ED8),
          bgColor: const Color(0xFFEFF6FF),
        ),
        _buildKpiCard(
          label: 'Produk Terjual',
          value: '${data.itemsSold} Item',
          icon: Icons.inventory_2_rounded,
          color: const Color(0xFFD97706),
          bgColor: const Color(0xFFFEF3C7),
        ),
        _buildKpiCard(
          label: 'Rata-rata / Struk',
          value: formatRupiah(data.avgBasket),
          icon: Icons.analytics_rounded,
          color: const Color(0xFF7C3AED),
          bgColor: const Color(0xFFF3E8FF),
        ),
      ],
    );
  }

  Widget _buildKpiCard({
    required String label,
    required String value,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: bgColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Icon(icon, size: 15, color: color),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.grey.shade600),
                ),
              ),
            ],
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCashierPerformance(List<CashierPerformanceItem> list) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.leaderboard_rounded, size: 18, color: _ownerTeal),
              const SizedBox(width: 8),
              const Text(
                'Performa Kasir',
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
              const Spacer(),
              Text(
                '${list.length} Kasir',
                style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (list.isEmpty)
            Text(
              'Belum ada kontribusi kasir pada periode ini.',
              style: TextStyle(fontSize: 12, color: Colors.grey.shade500),
            )
          else
            ...list.asMap().entries.map((entry) {
              final idx = entry.key;
              final item = entry.value;
              final maxRev = list.first.totalRevenue > 0 ? list.first.totalRevenue : 1;
              final ratio = (item.totalRevenue / maxRev).clamp(0.05, 1.0);
              return Padding(
                padding: EdgeInsets.only(bottom: idx == list.length - 1 ? 0 : 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 22,
                          height: 22,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: idx == 0 ? _ownerTealLight : Colors.grey.shade100,
                            shape: BoxShape.circle,
                          ),
                          child: Text(
                            '${idx + 1}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              color: idx == 0 ? _ownerTeal : Colors.grey.shade700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.cashierName,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ),
                        Text(
                          '${item.txCount} trx • ${formatRupiah(item.totalRevenue)}',
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _ownerTeal),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 5,
                        backgroundColor: Colors.grey.shade100,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          idx == 0 ? _ownerTeal : const Color(0xFF4DB6AC),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildVirtualizedSalesScroll() {
    final filtered = _filteredSales;

    return CustomScrollView(
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          sliver: SliverToBoxAdapter(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SmoothEntrance(child: _buildKpiGrid(_salesData!)),
                const SizedBox(height: 16),
                SmoothEntrance(
                  duration: const Duration(milliseconds: 300),
                  child: _buildCashierPerformance(_salesData!.cashierPerformance),
                ),
                const SizedBox(height: 16),
                _buildSalesHistoryHeader(filtered.length),
              ],
            ),
          ),
        ),
        if (filtered.isEmpty)
          const SliverPadding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverToBoxAdapter(
              child: EmptyDataView(
                icon: Icons.receipt_long_rounded,
                title: 'Tidak Ada Transaksi',
                subtitle: 'Belum ada penjualan yang sesuai dengan filter atau kata kunci Anda.',
              ),
            ),
          )
        else
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverList.separated(
              itemCount: filtered.length,
              separatorBuilder: (_, _) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                return _buildSaleItemCard(filtered[index]);
              },
            ),
          ),
      ],
    );
  }

  Widget _buildSalesHistoryHeader(int count) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Riwayat Transaksi',
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: _ownerTealLight,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count Data',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _ownerTeal),
              ),
            ),
            const Spacer(),
            Text(
              'Tap item untuk cetak struk',
              style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _searchController,
          onChanged: (val) => setState(() => _searchQuery = val),
          decoration: InputDecoration(
            hintText: 'Cari no. transaksi, kasir, atau metode...',
            hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade500),
            prefixIcon: const Icon(Icons.search_rounded, size: 20, color: Colors.grey),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            filled: true,
            fillColor: Colors.white,
            contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade300),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: Colors.grey.shade200),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _ownerTeal),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSaleItemCard(OwnerRecentSaleItem s) {
    final isQris = s.paymentMethod.toUpperCase() == 'QRIS';
    void onTap() => ReceiptWebViewPage.open(
          context,
          transactionId: s.transactionId,
        );

    return RepaintBoundary(
      child: SmoothTapScale(
        onTap: onTap,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: isQris ? const Color(0xFFEFF6FF) : _ownerTealLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    isQris ? Icons.qr_code_2_rounded : Icons.payments_outlined,
                    color: isQris ? const Color(0xFF1D4ED8) : _ownerTeal,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.transactionId,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${s.cashierName} • ${s.itemCount} item',
                        style: TextStyle(fontSize: 11.5, color: Colors.grey.shade700),
                      ),
                      Text(
                        DateHelper.formatEpochMs(s.createdAtEpochMs),
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      formatRupiah(s.total),
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                        color: _ownerTeal,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isQris ? const Color(0xFFEFF6FF) : const Color(0xFFECFDF5),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            s.paymentMethod.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: isQris ? const Color(0xFF1D4ED8) : const Color(0xFF047857),
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Icon(Icons.print_outlined, size: 15, color: Colors.grey.shade500),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
