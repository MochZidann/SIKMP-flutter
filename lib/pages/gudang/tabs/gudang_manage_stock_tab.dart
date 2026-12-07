import 'package:flutter/material.dart';
import '../../../core/utils/category_helper.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../core/widgets/empty_data_view.dart';
import '../../../core/widgets/product_image_widget.dart';
import '../../../models/product.dart';
import '../../../services/gudang_service.dart';
import '../widgets/batch_stock_in_sheet.dart';
import '../widgets/batch_stock_out_sheet.dart';
import '../widgets/stock_adjust_dialog.dart';
import '../widgets/stock_out_dialog.dart';

class GudangManageStockTab extends StatefulWidget {
  final VoidCallback? onStockChanged;

  const GudangManageStockTab({super.key, this.onStockChanged});

  @override
  GudangManageStockTabState createState() => GudangManageStockTabState();
}

class GudangManageStockTabState extends State<GudangManageStockTab> {
  final GudangService _gudangService = GudangService();
  final TextEditingController _searchController = TextEditingController();

  List<Product> _products = [];
  bool _isLoading = true;
  String _stockFilter = 'ALL'; // 'ALL', 'LOW', 'OUT'
  String _selectedCategory = 'Semua';
  List<String> _categories = ['Semua'];
  final Set<int> _selectedIds = {};

  Future<void> reload() async {
    await _loadProducts(silent: true);
  }

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadProducts({bool silent = false}) async {
    if (!silent) {
      setState(() => _isLoading = true);
    }
    final prods = await _gudangService.getProducts();
    prods.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final catSet = <String>{'Semua'};
    for (final p in prods) {
      final cName = (p.category ?? '').trim();
      if (cName.isNotEmpty) catSet.add(cName);
    }

    if (mounted) {
      final validIds = prods.map((e) => e.id).toSet();
      setState(() {
        _products = prods;
        _categories = catSet.toList();
        _selectedIds.removeWhere((id) => !validIds.contains(id));
        _isLoading = false;
      });
    }
  }

  void _handleStockMutated() {
    setState(() => _selectedIds.clear());
    _loadProducts();
    widget.onStockChanged?.call();
  }

  List<Product> get _filteredProducts {
    final query = _searchController.text.trim().toLowerCase();
    return _products.where((p) {
      final barcode = (p.barcode ?? '').toLowerCase();
      final category = (p.category ?? '').toLowerCase();
      final matchesQuery = query.isEmpty ||
          p.name.toLowerCase().contains(query) ||
          barcode.contains(query) ||
          category.contains(query);

      final matchesCategory = _selectedCategory == 'Semua' ||
          category == _selectedCategory.toLowerCase();

      final matchesStock = _stockFilter == 'ALL' ||
          (_stockFilter == 'LOW' && p.isLowStock) ||
          (_stockFilter == 'OUT' && p.isOutOfStock);

      return matchesQuery && matchesCategory && matchesStock;
    }).toList();
  }

  void _toggleSelect(int productId) {
    setState(() {
      if (_selectedIds.contains(productId)) {
        _selectedIds.remove(productId);
      } else {
        _selectedIds.add(productId);
      }
    });
  }

  void _toggleSelectAllVisible(List<Product> visible) {
    if (visible.isEmpty) return;
    final visibleIds = visible.map((p) => p.id).toSet();
    final allVisibleSelected = visibleIds.every(_selectedIds.contains);
    setState(() {
      if (allVisibleSelected) {
        _selectedIds.removeAll(visibleIds);
      } else {
        _selectedIds.addAll(visibleIds);
      }
    });
  }

  void openBatchStockIn({bool fromSelection = false}) {
    if (_isLoading) return;
    final initial = fromSelection
        ? _products.where((p) => _selectedIds.contains(p.id)).toList()
        : const <Product>[];

    BatchStockInSheet.show(
      context,
      allProducts: _products,
      initialProducts: initial,
      onSuccess: _handleStockMutated,
    );
  }

  void openBatchStockOut({bool fromSelection = false}) {
    if (_isLoading) return;
    final initial = fromSelection
        ? _products.where((p) => _selectedIds.contains(p.id) && p.stock > 0).toList()
        : const <Product>[];

    if (fromSelection && initial.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Semua barang yang dipilih memiliki stok 0 sehingga tidak dapat dikeluarkan.'),
          backgroundColor: Color(0xFFE11D48),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    BatchStockOutSheet.show(
      context,
      allProducts: _products,
      initialProducts: initial,
      onSuccess: _handleStockMutated,
    );
  }

  Future<void> _openBarcodeScanner() async {
    final scannedCode = await BarcodeScannerSheet.show(
      context,
      title: 'Scan Barcode Kelola Stok',
    );

    if (scannedCode == null || !mounted) return;

    _searchController.text = scannedCode;
    setState(() {});

    final matched = _products.where((p) =>
        p.barcode?.trim().toLowerCase() == scannedCode.toLowerCase() ||
        p.id.toString() == scannedCode).firstOrNull;

    if (matched == null && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Barang dengan barcode "$scannedCode" tidak ditemukan'),
          backgroundColor: const Color(0xFFE65100),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  int _getCategoryCount(String cat) {
    if (cat == 'Semua') return _products.length;
    return _products.where((p) => (p.category ?? '').toLowerCase() == cat.toLowerCase()).length;
  }

  @override
  Widget build(BuildContext context) {
    const primaryColor = Color(0xFFE65100);
    final lowCount = _products.where((p) => p.isLowStock).length;
    final outCount = _products.where((p) => p.isOutOfStock).length;
    final filtered = _filteredProducts;
    final allVisibleSelected =
        filtered.isNotEmpty && filtered.every((p) => _selectedIds.contains(p.id));

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      body: Stack(
        children: [
          Column(
            children: [
              // ── TOOLBAR RINGKAS (2 BARIS: SEARCH+SCAN & FILTER CHIPS) ───
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                color: Colors.white,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. Search Bar + Camera Scanner
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _searchController,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: 'Cari nama produk atau barcode...',
                              hintStyle: const TextStyle(fontSize: 13, color: Colors.grey),
                              prefixIcon: const Icon(Icons.search_rounded, color: primaryColor, size: 20),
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
                              fillColor: const Color(0xFFF8FAFC),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: Colors.grey.shade300),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: BorderSide(color: Colors.grey.shade200),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          height: 46,
                          width: 46,
                          decoration: BoxDecoration(
                            color: primaryColor,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: primaryColor.withValues(alpha: 0.25),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: IconButton(
                            tooltip: 'Scan Barcode Kamera',
                            icon: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 22),
                            onPressed: _openBarcodeScanner,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    // 2. Baris Filter Terpadu: Pilih Semua + Kategori + Status Stok
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          // Pilih Semua Checkbox Chip
                          InkWell(
                            onTap: () => _toggleSelectAllVisible(filtered),
                            borderRadius: BorderRadius.circular(8),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                              decoration: BoxDecoration(
                                color: allVisibleSelected ? const Color(0xFFECFDF5) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: allVisibleSelected ? const Color(0xFF059669) : Colors.grey.shade300,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    allVisibleSelected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                    size: 15,
                                    color: allVisibleSelected ? const Color(0xFF059669) : Colors.grey.shade600,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    allVisibleSelected ? 'Batal Pilih' : 'Pilih Semua',
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: allVisibleSelected ? const Color(0xFF059669) : const Color(0xFF334155),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Dropdown Pilihan Kategori
                          PopupMenuButton<String>(
                            tooltip: 'Filter Kategori',
                            onSelected: (cat) => setState(() => _selectedCategory = cat),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            itemBuilder: (ctx) => _categories.map((cat) {
                              final count = _getCategoryCount(cat);
                              final isSelected = _selectedCategory == cat;
                              return PopupMenuItem<String>(
                                value: cat,
                                child: Row(
                                  children: [
                                    Icon(
                                      isSelected ? Icons.check_circle_rounded : Icons.folder_outlined,
                                      size: 16,
                                      color: isSelected ? primaryColor : Colors.grey.shade600,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        cat == 'Semua' ? 'Semua Kategori' : cat,
                                        style: TextStyle(
                                          fontSize: 13,
                                          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                                          color: isSelected ? primaryColor : Colors.black87,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: isSelected ? primaryColor.withValues(alpha: 0.1) : Colors.grey.shade100,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        '$count',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          color: isSelected ? primaryColor : Colors.grey.shade600,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: _selectedCategory != 'Semua' ? const Color(0xFFFFF7ED) : const Color(0xFFF1F5F9),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: _selectedCategory != 'Semua' ? primaryColor : Colors.grey.shade300,
                                  width: _selectedCategory != 'Semua' ? 1.5 : 1.0,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.filter_list_rounded,
                                    size: 14,
                                    color: _selectedCategory != 'Semua' ? primaryColor : Colors.grey.shade700,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    _selectedCategory == 'Semua' ? 'Kategori' : _selectedCategory,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: _selectedCategory != 'Semua' ? primaryColor : const Color(0xFF334155),
                                    ),
                                  ),
                                  const SizedBox(width: 2),
                                  Icon(
                                    Icons.arrow_drop_down_rounded,
                                    size: 18,
                                    color: _selectedCategory != 'Semua' ? primaryColor : Colors.grey.shade600,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Filter Status Stok Chips
                          _buildStatusFilterChip(
                            label: 'Semua',
                            value: 'ALL',
                            count: _products.length,
                            activeColor: primaryColor,
                          ),
                          const SizedBox(width: 6),
                          _buildStatusFilterChip(
                            label: 'Rendah',
                            value: 'LOW',
                            count: lowCount,
                            activeColor: Colors.amber.shade900,
                          ),
                          const SizedBox(width: 6),
                          _buildStatusFilterChip(
                            label: 'Habis',
                            value: 'OUT',
                            count: outCount,
                            activeColor: Colors.red.shade700,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),

              // ── DAFTAR PRODUK ────────────────────────────────────────────
              Expanded(
                child: _isLoading
                    ? ListView.builder(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                        itemCount: 6,
                        itemBuilder: (_, _) => const SkeletonProductTile(),
                      )
                    : filtered.isEmpty
                        ? EmptyDataView(
                            icon: Icons.inventory_2_outlined,
                            title: 'Produk Tidak Ditemukan',
                            subtitle: 'Coba ubah kata kunci atau filter status stok.',
                            actionLabel: 'Muat Ulang',
                            onAction: _loadProducts,
                          )
                        : RefreshIndicator(
                            color: primaryColor,
                            onRefresh: _loadProducts,
                            child: ListView.separated(
                              padding: EdgeInsets.fromLTRB(14, 10, 14, _selectedIds.isNotEmpty ? 88 : 20),
                              itemCount: filtered.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 8),
                              itemBuilder: (context, index) {
                                final p = filtered[index];
                                return _buildCompactStockCard(p);
                              },
                            ),
                          ),
              ),
            ],
          ),

          // ── FLOATING SELECTION BAR (HANYA MUNCUL SAAT ADA ITEM DIPILIH) ─
          if (_selectedIds.isNotEmpty)
            Positioned(
              left: 14,
              right: 14,
              bottom: 14,
              child: _buildSelectionFloatingBar(),
            ),
        ],
      ),
    );
  }

  /// Mode Multi-Pilih: Selection Bar di bagian bawah layar
  Widget _buildSelectionFloatingBar() {
    return Container(
      key: const ValueKey('selection_bar'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xFF111827).withValues(alpha: 0.96),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.35)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.24),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 26,
            height: 26,
            decoration: const BoxDecoration(
              color: Color(0xFF10B981),
              shape: BoxShape.circle,
            ),
            alignment: Alignment.center,
            child: Text(
              '${_selectedIds.length}',
              style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.bold),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${_selectedIds.length} Dipilih',
              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          TextButton(
            onPressed: () => setState(() => _selectedIds.clear()),
            style: TextButton.styleFrom(
              foregroundColor: Colors.grey.shade300,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(0, 34),
            ),
            child: const Text('Batal', style: TextStyle(fontSize: 12)),
          ),
          const SizedBox(width: 4),
          ElevatedButton.icon(
            onPressed: () => openBatchStockIn(fromSelection: true),
            icon: const Icon(Icons.add_rounded, size: 15),
            label: const Text('Masuk', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF059669),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              minimumSize: const Size(0, 34),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
          const SizedBox(width: 6),
          ElevatedButton.icon(
            onPressed: () => openBatchStockOut(fromSelection: true),
            icon: const Icon(Icons.remove_rounded, size: 15),
            label: const Text('Keluar', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE11D48),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
              minimumSize: const Size(0, 34),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
          ),
        ],
      ),
    );
  }

  /// Kartu Produk Proporsional (Tanpa Kode Produk & Tanpa Button Masuk per Produk)
  Widget _buildCompactStockCard(Product p) {
    final catColor = CategoryHelper.getColor(p.category);
    final isOut = p.isOutOfStock;
    final isLow = p.isLowStock;
    final isSelected = _selectedIds.contains(p.id);

    final Color statusText;
    final String statusLabel;

    if (isOut) {
      statusText = const Color(0xFFBE123C);
      statusLabel = 'Habis';
    } else if (isLow) {
      statusText = const Color(0xFFB45309);
      statusLabel = 'Rendah';
    } else {
      statusText = const Color(0xFF047857);
      statusLabel = 'Aman';
    }

    return Material(
      color: isSelected ? const Color(0xFFECFDF5).withValues(alpha: 0.6) : Colors.white,
      borderRadius: BorderRadius.circular(13),
      child: InkWell(
        onTap: () => _toggleSelect(p.id),
        borderRadius: BorderRadius.circular(13),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            border: Border.all(
              color: isSelected ? const Color(0xFF10B981) : const Color(0xFFE2E8F0),
              width: isSelected ? 1.5 : 1.0,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 5,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // 1. Multi-Select Checkbox
              SizedBox(
                width: 22,
                height: 22,
                child: Checkbox(
                  value: isSelected,
                  onChanged: (_) => _toggleSelect(p.id),
                  activeColor: const Color(0xFF059669),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: 8),

              // 2. Gambar Produk
              ProductImageWidget.fromProduct(
                product: p,
                size: 42,
                borderRadius: BorderRadius.circular(10),
              ),
              const SizedBox(width: 10),

              // 3. Nama, Kategori & Stok Min (Tanpa Kode Produk / Barcode)
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      p.name,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                        color: Color(0xFF0F172A),
                        height: 1.2,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: catColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            (p.category ?? 'UMUM').toUpperCase(),
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              color: catColor,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Min: ${p.minimumStock}',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),

              // 4. Angka Stok & Status
              SizedBox(
                width: 42,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Text(
                      '${p.stock}',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w900,
                        color: statusText,
                        height: 1.05,
                      ),
                    ),
                    const SizedBox(height: 1.5),
                    Text(
                      statusLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        color: statusText,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),

              // 5. Aksi Per Produk: Keluar & Opname
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _buildCircleActionButton(
                    icon: Icons.remove_rounded,
                    color: const Color(0xFFE11D48),
                    bgColor: const Color(0xFFFFF1F2),
                    borderColor: const Color(0xFFFECDD3),
                    tooltip: 'Barang Keluar / Retur',
                    onTap: () {
                      StockOutDialog.show(
                        context,
                        product: p,
                        onStockUpdated: _handleStockMutated,
                      );
                    },
                  ),
                  const SizedBox(width: 6),
                  _buildCircleActionButton(
                    icon: Icons.tune_rounded,
                    color: const Color(0xFFD97706),
                    bgColor: const Color(0xFFFFFBEB),
                    borderColor: const Color(0xFFFDE68A),
                    tooltip: 'Stock Opname',
                    onTap: () {
                      StockAdjustDialog.show(
                        context,
                        product: p,
                        onStockUpdated: _handleStockMutated,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCircleActionButton({
    required IconData icon,
    required Color color,
    required Color bgColor,
    required Color borderColor,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: bgColor,
        shape: CircleBorder(side: BorderSide(color: borderColor)),
        child: InkWell(
          onTap: onTap,
          customBorder: const CircleBorder(),
          child: SizedBox(
            width: 34,
            height: 34,
            child: Icon(icon, size: 16.5, color: color),
          ),
        ),
      ),
    );
  }

  Widget _buildStatusFilterChip({
    required String label,
    required String value,
    required int count,
    required Color activeColor,
  }) {
    final isSelected = _stockFilter == value;

    return InkWell(
      onTap: () => setState(() => _stockFilter = value),
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? activeColor : const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? activeColor : Colors.grey.shade300,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                color: isSelected ? Colors.white : const Color(0xFF334155),
              ),
            ),
            const SizedBox(width: 5),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(
                color: isSelected ? Colors.white.withValues(alpha: 0.25) : Colors.white,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: isSelected ? Colors.white : Colors.grey.shade700,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
