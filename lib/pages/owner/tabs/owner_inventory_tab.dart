import 'package:flutter/material.dart';
import '../../../core/utils/currency_formatter.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/empty_data_view.dart';
import '../../../core/widgets/smooth_animations.dart';
import '../../../models/owner_models.dart';
import '../../../services/owner_service.dart';

class OwnerInventoryTab extends StatefulWidget {
  const OwnerInventoryTab({super.key});

  @override
  State<OwnerInventoryTab> createState() => _OwnerInventoryTabState();
}

class _OwnerInventoryTabState extends State<OwnerInventoryTab> {
  static const Color _ownerTeal = Color(0xFF00796B);
  static const Color _ownerTealLight = Color(0xFFE0F2F1);
  static const int _compactPreviewLimit = 6;

  final OwnerService _ownerService = OwnerService();

  bool _isLoading = true;
  String? _errorMessage;
  OwnerInventoryData? _inventoryData;

  /// 0 = Stok Kritis, 1 = Dead Stock, 2 = Aset Kategori
  int _selectedSection = 0;
  bool _showAllLowStock = false;
  bool _showAllDeadStock = false;
  bool _showAllCategories = false;

  @override
  void initState() {
    super.initState();
    _loadInventoryHealth();
  }

  Future<void> _loadInventoryHealth() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final data = await _ownerService.getInventoryHealth();
      if (!mounted) return;

      if (data != null) {
        setState(() {
          _inventoryData = data;
          _isLoading = false;
          // Jika tidak ada stok kritis, arahkan ke tab yang memiliki sorotan penting
          if (data.lowStockProducts.isEmpty && data.deadStockProducts.isNotEmpty) {
            _selectedSection = 1;
          } else if (data.lowStockProducts.isEmpty && data.deadStockProducts.isEmpty) {
            _selectedSection = 2;
          }
        });
      } else {
        setState(() {
          _errorMessage = 'Gagal memuat data kesehatan stok.';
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

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: SkeletonDashboard(hasBanner: false),
      );
    }

    if (_errorMessage != null || _inventoryData == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.inventory_2_outlined, size: 56, color: Colors.grey.shade400),
              const SizedBox(height: 12),
              Text(
                _errorMessage ?? 'Data kesehatan stok tidak tersedia',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Colors.black87),
              ),
              const SizedBox(height: 14),
              ElevatedButton.icon(
                onPressed: _loadInventoryHealth,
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
      );
    }

    final data = _inventoryData!;

    return RefreshIndicator(
      onRefresh: _loadInventoryHealth,
      color: _ownerTeal,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SmoothEntrance(child: _buildCompactSummaryCard(data)),
            const SizedBox(height: 12),
            _buildSegmentedSelector(data),
            const SizedBox(height: 12),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) {
                return FadeTransition(
                  opacity: animation,
                  child: SlideTransition(
                    position: Tween<Offset>(
                      begin: const Offset(0, 0.02),
                      end: Offset.zero,
                    ).animate(animation),
                    child: child,
                  ),
                );
              },
              child: KeyedSubtree(
                key: ValueKey<int>(_selectedSection),
                child: AnimatedSize(
                  duration: const Duration(milliseconds: 220),
                  curve: Curves.easeOutCubic,
                  alignment: Alignment.topCenter,
                  child: _selectedSection == 0
                      ? _buildLowStockSection(data.lowStockProducts)
                      : (_selectedSection == 1
                          ? _buildDeadStockSection(data.deadStockProducts, data.deadStockValue)
                          : _buildCategorySection(data.assetByCategory)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCompactSummaryCard(OwnerInventoryData data) {
    final outOfStockCount = data.lowStockProducts.where((p) => p.stock <= 0).length;
    final hasCritical = outOfStockCount > 0 || data.lowStockCount >= 10;
    final hasWarning = !hasCritical && (data.lowStockCount > 0 || data.deadStockCount > 0);

    final statusText = hasCritical
        ? 'Perlu Restock'
        : (hasWarning ? 'Perlu Perhatian' : 'Stok Sehat');
    final statusIcon = hasCritical
        ? Icons.error_outline_rounded
        : (hasWarning ? Icons.info_outline_rounded : Icons.verified_rounded);
    final statusBg = hasCritical
        ? const Color(0xFFFEE2E2)
        : (hasWarning ? const Color(0xFFFEF3C7) : Colors.white.withValues(alpha: 0.2));
    final statusFg = hasCritical
        ? const Color(0xFFB91C1C)
        : (hasWarning ? const Color(0xFFB45309) : Colors.white);

    return Column(
      children: [
        // 1. Hero Card Valuasi Aset (Teal Gradient)
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFF00796B), Color(0xFF005B4F)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            boxShadow: [
              BoxShadow(
                color: _ownerTeal.withValues(alpha: 0.22),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.account_balance_wallet_rounded, size: 16, color: Colors.white70),
                      SizedBox(width: 6),
                      Text(
                        'Total Valuasi Aset',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Colors.white70,
                        ),
                      ),
                    ],
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(statusIcon, size: 12, color: statusFg),
                        const SizedBox(width: 4),
                        Text(
                          statusText,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: statusFg,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  formatRupiah(data.totalAssetValue),
                  style: const TextStyle(
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          const Icon(Icons.inventory_2_outlined, size: 14, color: Colors.white70),
                          const SizedBox(width: 5),
                          Flexible(
                            child: Text(
                              '${data.totalSku} Total SKU',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(width: 1, height: 14, color: Colors.white24),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(left: 10),
                        child: Row(
                          children: [
                            const Icon(Icons.lock_clock_outlined, size: 14, color: Colors.white70),
                            const SizedBox(width: 5),
                            Flexible(
                              child: Text(
                                'Endap: ${formatRupiah(data.deadStockValue)}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        // 2. Kartu Indikator Cepat (Stok Kritis & Dead Stock)
        Row(
          children: [
            Expanded(
              child: _buildStatusPill(
                icon: Icons.warning_amber_rounded,
                label: 'Stok Kritis',
                count: '${data.lowStockCount} SKU',
                sub: outOfStockCount > 0 ? '$outOfStockCount habis • perlu order' : 'Di bawah stok min',
                color: data.lowStockCount > 0 ? const Color(0xFFDC2626) : _ownerTeal,
                bg: data.lowStockCount > 0 ? const Color(0xFFFEF2F2) : _ownerTealLight,
                isActive: _selectedSection == 0,
                onTap: () => setState(() => _selectedSection = 0),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _buildStatusPill(
                icon: Icons.hourglass_disabled_rounded,
                label: 'Dead Stock (>30h)',
                count: '${data.deadStockCount} SKU',
                sub: 'Modal tidak berputar',
                color: data.deadStockCount > 0 ? const Color(0xFFD97706) : _ownerTeal,
                bg: data.deadStockCount > 0 ? const Color(0xFFFFFBEB) : _ownerTealLight,
                isActive: _selectedSection == 1,
                onTap: () => setState(() => _selectedSection = 1),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStatusPill({
    required IconData icon,
    required String label,
    required String count,
    required String sub,
    required Color color,
    required Color bg,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isActive ? color.withValues(alpha: 0.65) : Colors.grey.shade200,
            width: isActive ? 1.4 : 1,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(icon, size: 16, color: color),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: Colors.grey.shade700,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              count,
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sub,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade500),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSegmentedSelector(OwnerInventoryData data) {
    final tabs = [
      (index: 0, label: 'Kritis (${data.lowStockProducts.length})'),
      (index: 1, label: 'Dead Stock (${data.deadStockProducts.length})'),
      (index: 2, label: 'Kategori (${data.assetByCategory.length})'),
    ];

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: Colors.grey.shade200.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: tabs.map((tab) {
          final isSelected = _selectedSection == tab.index;
          return Expanded(
            child: GestureDetector(
              onTap: () => setState(() => _selectedSection = tab.index),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                padding: const EdgeInsets.symmetric(vertical: 9),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? Colors.white : Colors.transparent,
                  borderRadius: BorderRadius.circular(9),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ]
                      : null,
                ),
                child: Text(
                  tab.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                    color: isSelected ? _ownerTeal : Colors.grey.shade700,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildLowStockSection(List<LowStockProductItem> items) {
    if (items.isEmpty) {
      return const EmptyDataView(
        icon: Icons.check_circle_outline_rounded,
        title: 'Semua Stok Aman',
        subtitle: 'Tidak ada produk yang berada di bawah batas stok minimum.',
      );
    }

    final sorted = List<LowStockProductItem>.from(items)
      ..sort((a, b) => a.stock.compareTo(b.stock));
    final visible = _showAllLowStock ? sorted : sorted.take(_compactPreviewLimit).toList();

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
              const Text(
                'Prioritas Restock',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              Text(
                'Menampilkan ${visible.length} dari ${sorted.length}',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...visible.asMap().entries.map((entry) {
            final idx = entry.key;
            final item = entry.value;
            final isOut = item.stock <= 0;
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                border: idx < visible.length - 1
                    ? Border(bottom: BorderSide(color: Colors.grey.shade100))
                    : null,
              ),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: isOut ? Colors.red.shade600 : const Color(0xFFD97706),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${item.category} • Min: ${item.minimumStock} ${item.unit}',
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: isOut ? Colors.red.shade50 : const Color(0xFFFEF3C7),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      isOut ? 'Habis (0)' : 'Sisa ${item.stock}',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isOut ? Colors.red.shade700 : const Color(0xFFB45309),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
          if (sorted.length > _compactPreviewLimit)
            _buildExpandToggle(
              expanded: _showAllLowStock,
              total: sorted.length,
              onPressed: () => setState(() => _showAllLowStock = !_showAllLowStock),
            ),
        ],
      ),
    );
  }

  Widget _buildDeadStockSection(List<DeadStockProductItem> items, int totalDeadValue) {
    if (items.isEmpty) {
      return const EmptyDataView(
        icon: Icons.trending_up_rounded,
        title: 'Perputaran Barang Lancar',
        subtitle: 'Tidak ada produk yang mengendap lebih dari 30 hari.',
      );
    }

    final sorted = List<DeadStockProductItem>.from(items)
      ..sort((a, b) => b.value.compareTo(a.value));
    final visible = _showAllDeadStock ? sorted : sorted.take(_compactPreviewLimit).toList();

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
              const Text(
                'Stok Mengendap Tertinggi',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              Text(
                formatRupiah(totalDeadValue),
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...visible.asMap().entries.map((entry) {
            final idx = entry.key;
            final item = entry.value;
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                border: idx < visible.length - 1
                    ? Border(bottom: BorderSide(color: Colors.grey.shade100))
                    : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                        ),
                        Text(
                          '${item.category} • ${item.stock} unit mengendap',
                          style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    formatRupiah(item.value),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ],
              ),
            );
          }),
          if (sorted.length > _compactPreviewLimit)
            _buildExpandToggle(
              expanded: _showAllDeadStock,
              total: sorted.length,
              onPressed: () => setState(() => _showAllDeadStock = !_showAllDeadStock),
            ),
        ],
      ),
    );
  }

  Widget _buildCategorySection(List<CategoryAssetItem> categories) {
    if (categories.isEmpty) {
      return const EmptyDataView(
        icon: Icons.pie_chart_outline_rounded,
        title: 'Belum Ada Kategori',
        subtitle: 'Data valuasi aset per kategori belum tersedia.',
      );
    }

    final sorted = List<CategoryAssetItem>.from(categories)
      ..sort((a, b) => b.totalValue.compareTo(a.totalValue));
    final visible = _showAllCategories ? sorted : sorted.take(_compactPreviewLimit).toList();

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
              const Text(
                'Sebaran Aset per Kategori',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
              ),
              const Spacer(),
              Text(
                '${sorted.length} Kategori',
                style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...visible.asMap().entries.map((entry) {
            final idx = entry.key;
            final cat = entry.value;
            final progress = (cat.percentage / 100).clamp(0.02, 1.0);
            return Padding(
              padding: EdgeInsets.only(bottom: idx == visible.length - 1 ? 0 : 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${cat.category} (${cat.skuCount} SKU)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                        ),
                      ),
                      Text(
                        '${formatRupiah(cat.totalValue)} • ${cat.percentage.toStringAsFixed(1)}%',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: _ownerTeal),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 6,
                      backgroundColor: Colors.grey.shade100,
                      valueColor: const AlwaysStoppedAnimation<Color>(_ownerTeal),
                    ),
                  ),
                ],
              ),
            );
          }),
          if (sorted.length > _compactPreviewLimit)
            _buildExpandToggle(
              expanded: _showAllCategories,
              total: sorted.length,
              onPressed: () => setState(() => _showAllCategories = !_showAllCategories),
            ),
        ],
      ),
    );
  }

  Widget _buildExpandToggle({
    required bool expanded,
    required int total,
    required VoidCallback onPressed,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: SizedBox(
        width: double.infinity,
        child: TextButton.icon(
          onPressed: onPressed,
          icon: Icon(
            expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
            size: 18,
          ),
          label: Text(expanded ? 'Tampilkan Lebih Ringkas' : 'Lihat Semua ($total Item)'),
          style: TextButton.styleFrom(
            foregroundColor: _ownerTeal,
            backgroundColor: _ownerTealLight.withValues(alpha: 0.45),
            padding: const EdgeInsets.symmetric(vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
      ),
    );
  }
}
