import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../models/product.dart';
import '../../../models/supplier.dart';
import '../../../services/gudang_service.dart';
import '../../../services/supplier_service.dart';

class BatchStockInSheet extends StatefulWidget {
  final List<Product> allProducts;
  final List<Product> initialProducts;
  final VoidCallback onSuccess;

  const BatchStockInSheet({
    super.key,
    required this.allProducts,
    this.initialProducts = const [],
    required this.onSuccess,
  });

  static Future<void> show(
    BuildContext context, {
    required List<Product> allProducts,
    List<Product> initialProducts = const [],
    required VoidCallback onSuccess,
  }) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      isDismissible: false,
      enableDrag: false,
      backgroundColor: Colors.transparent,
      builder: (ctx) => BatchStockInSheet(
        allProducts: allProducts,
        initialProducts: initialProducts,
        onSuccess: onSuccess,
      ),
    );
  }

  @override
  State<BatchStockInSheet> createState() => _BatchStockInSheetState();
}

class _BatchStockInSheetState extends State<BatchStockInSheet> {
  final TextEditingController _refController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  final List<Product> _selectedItems = [];
  final Map<int, int> _quantities = {};
  final Map<int, TextEditingController> _qtyControllers = {};

  List<Supplier> _suppliers = [];
  int? _selectedSupplierId;
  bool _isLoadingSuppliers = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  static const _primaryGreen = Color(0xFF059669);
  static const _lightMint = Color(0xFFD1FAE5);

  @override
  void initState() {
    super.initState();
    for (final p in widget.initialProducts) {
      _addItemInternal(p, defaultQty: 1);
    }
    _loadSuppliers();
  }

  @override
  void dispose() {
    _refController.dispose();
    _noteController.dispose();
    _searchController.dispose();
    for (final c in _qtyControllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _loadSuppliers() async {
    try {
      final list = await SupplierService().getSuppliers();
      if (mounted) {
        setState(() {
          _suppliers = list;
          _isLoadingSuppliers = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingSuppliers = false);
      }
    }
  }

  void _addItemInternal(Product p, {int defaultQty = 1}) {
    if (_quantities.containsKey(p.id)) {
      final next = ((_quantities[p.id] ?? 0) + defaultQty).clamp(1, 100000);
      _quantities[p.id] = next;
      _qtyControllers[p.id]?.text = next.toString();
      return;
    }
    final qty = defaultQty.clamp(1, 100000);
    _selectedItems.add(p);
    _quantities[p.id] = qty;
    _qtyControllers[p.id] = TextEditingController(text: qty.toString());
  }

  void _addItem(Product p, {int defaultQty = 1}) {
    setState(() {
      _errorMessage = null;
      _addItemInternal(p, defaultQty: defaultQty);
    });
  }

  void _removeItem(int productId) {
    setState(() {
      _selectedItems.removeWhere((item) => item.id == productId);
      _quantities.remove(productId);
      final ctrl = _qtyControllers.remove(productId);
      ctrl?.dispose();
    });
  }

  void _clearAllItems() {
    setState(() {
      _selectedItems.clear();
      _quantities.clear();
      for (final c in _qtyControllers.values) {
        c.dispose();
      }
      _qtyControllers.clear();
    });
  }

  void _incrementItemQty(int productId, int delta) {
    final current = _quantities[productId] ?? 0;
    final next = (current + delta).clamp(1, 100000);
    setState(() {
      _quantities[productId] = next;
      _qtyControllers[productId]?.text = next.toString();
    });
  }

  void _addAllLowStock() {
    final lowProducts = widget.allProducts.where((p) => p.stock <= p.minimumStock).toList();
    if (lowProducts.isEmpty) {
      setState(() => _errorMessage = 'Semua produk saat ini dalam kondisi stok aman.');
      return;
    }
    setState(() {
      _errorMessage = null;
      for (final p in lowProducts) {
        if (!_quantities.containsKey(p.id)) {
          final deficit = max(1, (p.minimumStock - p.stock) + 5);
          _addItemInternal(p, defaultQty: deficit);
        }
      }
    });
  }

  Future<void> _openScanner() async {
    await BarcodeScannerSheet.show(
      context,
      title: 'Scan Produk Stok Masuk',
      isContinuous: true,
      onScanned: (code) async {
        final clean = code.trim().toLowerCase();
        final matched = widget.allProducts.where((p) {
          return (p.barcode != null && p.barcode!.trim().toLowerCase() == clean) ||
              p.id.toString() == clean;
        }).firstOrNull;

        if (matched != null && mounted) {
          _addItem(matched, defaultQty: 1);
          return '+1 ${matched.name} (Total: ${_quantities[matched.id]} unit)';
        }
        return null;
      },
    );
  }

  List<Product> get _searchSuggestions {
    final q = _searchController.text.trim().toLowerCase();
    if (q.isEmpty) return const [];
    return widget.allProducts
        .where((p) {
          final barcode = (p.barcode ?? '').toLowerCase();
          final cat = (p.category ?? '').toLowerCase();
          return p.name.toLowerCase().contains(q) || barcode.contains(q) || cat.contains(q);
        })
        .take(6)
        .toList();
  }

  int get _lowStockCount => widget.allProducts.where((p) => p.stock <= p.minimumStock).length;

  int get _totalUnits {
    int sum = 0;
    for (final p in _selectedItems) {
      sum += (_quantities[p.id] ?? 0);
    }
    return sum;
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (_selectedItems.isEmpty) {
      setState(() => _errorMessage = 'Pilih minimal 1 produk untuk dimasukkan ke stok.');
      return;
    }

    final payloadItems = <Map<String, dynamic>>[];
    for (final p in _selectedItems) {
      final qty = _quantities[p.id] ?? 0;
      if (qty <= 0) {
        setState(() => _errorMessage = 'Jumlah masuk untuk "${p.name}" minimal 1 unit.');
        return;
      }
      if (qty > 100000) {
        setState(() => _errorMessage = 'Jumlah masuk untuk "${p.name}" terlalu besar (maks 100.000 unit).');
        return;
      }
      payloadItems.add({
        'product_id': p.id,
        'quantity': qty,
      });
    }

    setState(() {
      _isSubmitting = true;
      _errorMessage = null;
    });

    final res = await GudangService().batchStockIn(
      supplierId: _selectedSupplierId,
      referenceNo: _refController.text.trim().isEmpty ? null : _refController.text.trim(),
      note: _noteController.text.trim().isEmpty ? null : _noteController.text.trim(),
      items: payloadItems,
    );

    if (!mounted) return;

    setState(() => _isSubmitting = false);

    if (res['success'] == true) {
      Navigator.pop(context);
      widget.onSuccess();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Stok masuk masal berhasil disimpan'),
          backgroundColor: _primaryGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      setState(() {
        _errorMessage = res['message']?.toString() ?? 'Gagal menyimpan stok masuk masal.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final suggestions = _searchSuggestions;

    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          // ── HEADER ──────────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Row(
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: _lightMint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.inventory_rounded, color: _primaryGreen, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Stok Masuk Masal',
                            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: Color(0xFF111827)),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Catat pasokan banyak barang dalam 1 surat jalan',
                            style: TextStyle(fontSize: 11.5, color: Color(0xFF6B7280)),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, color: Color(0xFF9CA3AF)),
                      onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),

          // ── SCROLLABLE BODY ─────────────────────────────────────────────
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(16, 14, 16, 16 + bottomInset),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Error Banner
                  if (_errorMessage != null) ...[
                    Container(
                      padding: const EdgeInsets.all(12),
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFF1F2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: const Color(0xFFFECDD3)),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(Icons.error_outline_rounded, color: Color(0xFFE11D48), size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _errorMessage!,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF9F1239)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  // ── BAGIAN 1: DOKUMEN & REKANAN ─────────────────────────
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.circle, size: 8, color: _primaryGreen),
                            SizedBox(width: 6),
                            Text(
                              '1. DOKUMEN & REKANAN PENGIRIMAN',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF334155), letterSpacing: 0.4),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Supplier Dropdown
                        const Text('Supplier / Pemasok', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
                        const SizedBox(height: 5),
                        DropdownButtonFormField<int?>(
                          key: ValueKey('batch_in_spl_$_selectedSupplierId'),
                          initialValue: _selectedSupplierId,
                          isExpanded: true,
                          style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)),
                          decoration: _inputDecoration(hint: 'Tanpa Supplier / Sumber Lain'),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('Tanpa Supplier / Sumber Lain', style: TextStyle(color: Color(0xFF64748B))),
                            ),
                            if (!_isLoadingSuppliers)
                              ..._suppliers.map((s) => DropdownMenuItem<int?>(
                                    value: s.id,
                                    child: Text(s.name, overflow: TextOverflow.ellipsis),
                                  )),
                          ],
                          onChanged: (v) => setState(() => _selectedSupplierId = v),
                        ),
                        const SizedBox(height: 10),

                        // No Surat Jalan & Catatan
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('No. Surat Jalan / Ref', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
                                  const SizedBox(height: 5),
                                  TextField(
                                    controller: _refController,
                                    style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'),
                                    decoration: _inputDecoration(hint: 'SJ-2026/089'),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Keterangan / Catatan', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
                                  const SizedBox(height: 5),
                                  TextField(
                                    controller: _noteController,
                                    style: const TextStyle(fontSize: 12.5),
                                    decoration: _inputDecoration(hint: 'Faktur No. 123'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ── BAGIAN 2: DAFTAR BARANG MASUK ───────────────────────
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.circle, size: 8, color: _primaryGreen),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '2. DAFTAR BARANG MASUK (${_selectedItems.length})',
                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF334155), letterSpacing: 0.4),
                              ),
                            ),
                            if (_selectedItems.isNotEmpty)
                              InkWell(
                                onTap: _clearAllItems,
                                child: const Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                  child: Text(
                                    'Kosongkan',
                                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFFE11D48), decoration: TextDecoration.underline),
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        // Smart Shortcut: + Tambah Stok Rendah / Habis
                        InkWell(
                          onTap: _addAllLowStock,
                          borderRadius: BorderRadius.circular(20),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(color: const Color(0xFFFCD34D)),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.warning_amber_rounded, size: 15, color: Color(0xFFD97706)),
                                const SizedBox(width: 6),
                                Text(
                                  '+ Tambah Stok Rendah / Habis ($_lowStockCount)',
                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF92400E)),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),

                        // Search Bar + Barcode Scanner
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _searchController,
                                onChanged: (_) => setState(() {}),
                                style: const TextStyle(fontSize: 13),
                                decoration: InputDecoration(
                                  hintText: 'Ketik nama barang atau barcode...',
                                  hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
                                  prefixIcon: const Icon(Icons.search_rounded, size: 19, color: Color(0xFF9CA3AF)),
                                  suffixIcon: _searchController.text.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear_rounded, size: 17),
                                          onPressed: () {
                                            _searchController.clear();
                                            setState(() {});
                                          },
                                        )
                                      : null,
                                  filled: true,
                                  fillColor: Colors.white,
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                                  ),
                                  enabledBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                                  ),
                                  focusedBorder: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                    borderSide: const BorderSide(color: _primaryGreen, width: 1.5),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              height: 44,
                              width: 44,
                              decoration: BoxDecoration(
                                color: _primaryGreen,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: IconButton(
                                tooltip: 'Scan Barcode Kamera',
                                icon: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 20),
                                onPressed: _openScanner,
                              ),
                            ),
                          ],
                        ),

                        // Autocomplete Suggestions
                        if (suggestions.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Container(
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.06),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Column(
                              children: suggestions.map((p) {
                                final alreadyAdded = _quantities.containsKey(p.id);
                                return InkWell(
                                  onTap: () {
                                    _addItem(p, defaultQty: 1);
                                    _searchController.clear();
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment: CrossAxisAlignment.start,
                                            children: [
                                              Text(p.name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                                              Text(
                                                '${p.barcode != null && p.barcode!.isNotEmpty ? '#${p.barcode} • ' : ''}Stok: ${p.stock} unit',
                                                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Text(
                                          alreadyAdded ? '+1 Lagi' : '+ Tambah',
                                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: _primaryGreen),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),

                        // List Item Cards
                        if (_selectedItems.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFE2E8F0)),
                            ),
                            child: Column(
                              children: [
                                Icon(Icons.inventory_2_outlined, size: 36, color: Colors.grey.shade300),
                                const SizedBox(height: 8),
                                const Text(
                                  'Belum ada barang di daftar stok masuk',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Ketik nama barang, scan barcode, atau klik + Tambah Stok Rendah',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                                ),
                              ],
                            ),
                          )
                        else
                          ..._selectedItems.map((item) {
                            final qty = _quantities[item.id] ?? 0;
                            final estStock = item.stock + qty;
                            final isLow = item.stock <= item.minimumStock;

                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              item.name,
                                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                            ),
                                            const SizedBox(height: 3),
                                            Wrap(
                                              spacing: 6,
                                              crossAxisAlignment: WrapCrossAlignment.center,
                                              children: [
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                                  decoration: BoxDecoration(
                                                    color: item.stock <= 0
                                                        ? const Color(0xFFFFF1F2)
                                                        : (isLow ? const Color(0xFFFFFBEB) : const Color(0xFFECFDF5)),
                                                    borderRadius: BorderRadius.circular(10),
                                                  ),
                                                  child: Text(
                                                    'Stok: ${item.stock}',
                                                    style: TextStyle(
                                                      fontSize: 10.5,
                                                      fontWeight: FontWeight.bold,
                                                      color: item.stock <= 0
                                                          ? const Color(0xFFBE123C)
                                                          : (isLow ? const Color(0xFFB45309) : _primaryGreen),
                                                    ),
                                                  ),
                                                ),
                                                Text(
                                                  '→ $estStock unit (+$qty)',
                                                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _primaryGreen),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        icon: const Icon(Icons.delete_outline_rounded, size: 19, color: Color(0xFF94A3B8)),
                                        onPressed: () => _removeItem(item.id),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      SizedBox(
                                        width: 82,
                                        child: TextField(
                                          controller: _qtyControllers[item.id],
                                          keyboardType: TextInputType.number,
                                          textAlign: TextAlign.center,
                                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                                          onChanged: (val) {
                                            setState(() {
                                              _quantities[item.id] = int.tryParse(val.trim()) ?? 0;
                                            });
                                          },
                                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold),
                                          decoration: InputDecoration(
                                            isDense: true,
                                            contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                                            border: OutlineInputBorder(
                                              borderRadius: BorderRadius.circular(9),
                                              borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                                            ),
                                            focusedBorder: OutlineInputBorder(
                                              borderRadius: BorderRadius.circular(9),
                                              borderSide: const BorderSide(color: _primaryGreen, width: 1.5),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      for (final inc in [5, 10, 25]) ...[
                                        InkWell(
                                          onTap: () => _incrementItemQty(item.id, inc),
                                          borderRadius: BorderRadius.circular(8),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFF1F5F9),
                                              borderRadius: BorderRadius.circular(8),
                                              border: Border.all(color: const Color(0xFFE2E8F0)),
                                            ),
                                            child: Text(
                                              '+$inc',
                                              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            );
                          }),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // ── STICKY FOOTER ───────────────────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              border: Border(top: BorderSide(color: Colors.grey.shade200)),
            ),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Text(
                          'Produk: ${_selectedItems.length} item',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFA7F3D0)),
                        ),
                        child: Text(
                          'Total: +$_totalUnits unit',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _primaryGreen),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      OutlinedButton(
                        onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                          side: const BorderSide(color: Color(0xFFCBD5E1)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          foregroundColor: const Color(0xFF475569),
                        ),
                        child: const Text('Batal', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: (_isSubmitting || _selectedItems.isEmpty) ? null : _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryGreen,
                            foregroundColor: Colors.white,
                            elevation: 0,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          ),
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Text(
                                  'Simpan Semua Stok Masuk',
                                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13.5),
                                ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  InputDecoration _inputDecoration({required String hint}) {
    return InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF9CA3AF)),
      filled: true,
      fillColor: Colors.white,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(10),
        borderSide: const BorderSide(color: _primaryGreen, width: 1.5),
      ),
    );
  }
}
