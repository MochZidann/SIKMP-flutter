import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/widgets/barcode_scanner_sheet.dart';
import '../../../models/product.dart';
import '../../../models/supplier.dart';
import '../../../services/gudang_service.dart';
import '../../../services/supplier_service.dart';

class BatchStockOutSheet extends StatefulWidget {
  final List<Product> allProducts;
  final List<Product> initialProducts;
  final VoidCallback onSuccess;

  const BatchStockOutSheet({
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
      builder: (ctx) => BatchStockOutSheet(
        allProducts: allProducts,
        initialProducts: initialProducts,
        onSuccess: onSuccess,
      ),
    );
  }

  @override
  State<BatchStockOutSheet> createState() => _BatchStockOutSheetState();
}

class _BatchStockOutSheetState extends State<BatchStockOutSheet> {
  final TextEditingController _refController = TextEditingController();
  final TextEditingController _noteController = TextEditingController();
  final TextEditingController _searchController = TextEditingController();

  final List<Product> _selectedItems = [];
  final Map<int, int> _quantities = {};
  final Map<int, TextEditingController> _qtyControllers = {};

  List<Supplier> _suppliers = [];
  int? _selectedSupplierId;
  bool _isLoadingSuppliers = true;
  bool _isCheckingLimits = false;
  Map<int, Map<String, dynamic>> _supplierLimits = {};

  bool _isSubmitting = false;
  String? _errorMessage;

  static const _primaryRose = Color(0xFFE11D48);
  static const _lightRose = Color(0xFFFFE4E6);

  @override
  void initState() {
    super.initState();
    for (final p in widget.initialProducts) {
      if (p.stock > 0) {
        _addItemInternal(p, defaultQty: 1);
      }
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

  Future<void> _refreshSupplierLimits() async {
    final supplierId = _selectedSupplierId;
    if (supplierId == null || _selectedItems.isEmpty) {
      if (mounted) {
        setState(() {
          _supplierLimits = {};
          _isCheckingLimits = false;
        });
      }
      return;
    }

    setState(() => _isCheckingLimits = true);
    final limits = await GudangService().getBatchSupplierLimits(
      supplierId: supplierId,
      productIds: _selectedItems.map((e) => e.id).toList(),
    );

    if (mounted && _selectedSupplierId == supplierId) {
      setState(() {
        _supplierLimits = limits;
        _isCheckingLimits = false;
      });
    }
  }

  int _maxForItem(Product p) {
    if (_selectedSupplierId == null) return p.stock;
    final info = _supplierLimits[p.id];
    if (info == null) return p.stock;
    if (info['eligible'] != true) return 0;
    final maxRet = (info['max_return'] is num) ? (info['max_return'] as num).toInt() : p.stock;
    return min(p.stock, maxRet);
  }

  bool _isIneligibleForSupplier(Product p) {
    if (_selectedSupplierId == null) return false;
    final info = _supplierLimits[p.id];
    if (info == null) return false;
    return info['eligible'] != true;
  }

  void _addItemInternal(Product p, {int defaultQty = 1}) {
    if (p.stock <= 0) return;
    if (_quantities.containsKey(p.id)) {
      final maxAllowed = max(1, _maxForItem(p));
      final next = ((_quantities[p.id] ?? 0) + defaultQty).clamp(1, maxAllowed);
      _quantities[p.id] = next;
      _qtyControllers[p.id]?.text = next.toString();
      return;
    }
    final qty = defaultQty.clamp(1, p.stock);
    _selectedItems.add(p);
    _quantities[p.id] = qty;
    _qtyControllers[p.id] = TextEditingController(text: qty.toString());
  }

  void _addItem(Product p, {int defaultQty = 1}) {
    if (p.stock <= 0) {
      setState(() => _errorMessage = 'Produk "${p.name}" stoknya 0 sehingga tidak dapat dikeluarkan.');
      return;
    }
    final isNew = !_quantities.containsKey(p.id);
    setState(() {
      _errorMessage = null;
      _addItemInternal(p, defaultQty: defaultQty);
    });
    if (isNew && _selectedSupplierId != null) {
      _refreshSupplierLimits();
    }
  }

  void _removeItem(int productId) {
    setState(() {
      _selectedItems.removeWhere((item) => item.id == productId);
      _quantities.remove(productId);
      _supplierLimits.remove(productId);
      final ctrl = _qtyControllers.remove(productId);
      ctrl?.dispose();
    });
  }

  void _clearAllItems() {
    setState(() {
      _selectedItems.clear();
      _quantities.clear();
      _supplierLimits.clear();
      for (final c in _qtyControllers.values) {
        c.dispose();
      }
      _qtyControllers.clear();
    });
  }

  void _incrementItemQty(Product item, int delta) {
    final maxAllowed = _maxForItem(item);
    if (maxAllowed <= 0) return;
    final current = _quantities[item.id] ?? 0;
    final next = (current + delta).clamp(1, maxAllowed);
    setState(() {
      _quantities[item.id] = next;
      _qtyControllers[item.id]?.text = next.toString();
    });
  }

  void _setMaxItemQty(Product item) {
    final maxAllowed = _maxForItem(item);
    if (maxAllowed <= 0) return;
    setState(() {
      _quantities[item.id] = maxAllowed;
      _qtyControllers[item.id]?.text = maxAllowed.toString();
    });
  }

  Future<void> _openScanner() async {
    await BarcodeScannerSheet.show(
      context,
      title: 'Scan Produk Keluar / Retur',
      isContinuous: true,
      onScanned: (code) async {
        final clean = code.trim().toLowerCase();
        final matched = widget.allProducts.where((p) {
          return (p.barcode != null && p.barcode!.trim().toLowerCase() == clean) ||
              p.id.toString() == clean;
        }).firstOrNull;

        if (matched != null && mounted) {
          if (matched.stock <= 0) return null;
          _addItem(matched, defaultQty: 1);
          return '+1 ${matched.name} (Keluar: ${_quantities[matched.id]} unit)';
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
          if (p.stock <= 0) return false;
          final barcode = (p.barcode ?? '').toLowerCase();
          final cat = (p.category ?? '').toLowerCase();
          return p.name.toLowerCase().contains(q) || barcode.contains(q) || cat.contains(q);
        })
        .take(6)
        .toList();
  }

  int get _totalUnits {
    int sum = 0;
    for (final p in _selectedItems) {
      sum += (_quantities[p.id] ?? 0);
    }
    return sum;
  }

  Future<void> _submit() async {
    if (_isSubmitting || _isCheckingLimits) return;
    if (_selectedItems.isEmpty) {
      setState(() => _errorMessage = 'Pilih minimal 1 produk untuk dikeluarkan / diretur.');
      return;
    }

    final note = _noteController.text.trim();
    if (note.isEmpty) {
      setState(() => _errorMessage = 'Alasan retur / catatan pengeluaran wajib diisi.');
      return;
    }

    final payloadItems = <Map<String, dynamic>>[];
    for (final p in _selectedItems) {
      final qty = _quantities[p.id] ?? 0;
      if (qty <= 0) {
        setState(() => _errorMessage = 'Jumlah keluar untuk "${p.name}" minimal 1 unit.');
        return;
      }
      if (qty > p.stock) {
        setState(() => _errorMessage = 'Jumlah keluar "${p.name}" ($qty unit) melebihi stok tersedia (${p.stock} unit).');
        return;
      }
      if (_selectedSupplierId != null) {
        final info = _supplierLimits[p.id];
        if (info != null) {
          if (info['eligible'] != true) {
            setState(() => _errorMessage = 'Rekanan terpilih tidak pernah memasok "${p.name}". Hapus item ini atau pilih Tanpa Supplier.');
            return;
          }
          final maxRet = (info['max_return'] is num) ? (info['max_return'] as num).toInt() : p.stock;
          if (qty > maxRet) {
            setState(() => _errorMessage = 'Jumlah retur "${p.name}" ($qty unit) melebihi sisa pasokan supplier (Maks: $maxRet unit).');
            return;
          }
        }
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

    final res = await GudangService().batchStockOut(
      supplierId: _selectedSupplierId,
      referenceNo: _refController.text.trim().isEmpty ? null : _refController.text.trim(),
      note: note,
      items: payloadItems,
    );

    if (!mounted) return;

    setState(() => _isSubmitting = false);

    if (res['success'] == true) {
      Navigator.pop(context);
      widget.onSuccess();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res['message'] ?? 'Pengeluaran / retur masal berhasil disimpan'),
          backgroundColor: _primaryRose,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      setState(() {
        _errorMessage = res['message']?.toString() ?? 'Gagal menyimpan pengeluaran masal.';
      });
    }
  }

  Widget _buildReasonChip(String label, String value) {
    return InkWell(
      onTap: () => setState(() {
        _noteController.text = value;
        _errorMessage = null;
      }),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
        ),
      ),
    );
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
                        color: _lightRose,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.remove_circle_outline_rounded, color: _primaryRose, size: 22),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Retur / Pengeluaran Masal',
                            style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: Color(0xFF111827)),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Keluarkan atau retur banyak barang ke supplier / internal',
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
                          const Icon(Icons.error_outline_rounded, color: _primaryRose, size: 18),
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

                  // ── BAGIAN 1: DOKUMEN & TUJUAN ──────────────────────────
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
                            const Icon(Icons.circle, size: 8, color: _primaryRose),
                            const SizedBox(width: 6),
                            const Expanded(
                              child: Text(
                                '1. DOKUMEN & REKANAN TUJUAN',
                                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF334155), letterSpacing: 0.4),
                              ),
                            ),
                            if (_isCheckingLimits)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: _primaryRose),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        // Supplier Selector
                        const Text('Supplier Tujuan Retur', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
                        const SizedBox(height: 5),
                        DropdownButtonFormField<int?>(
                          key: ValueKey('batch_out_spl_$_selectedSupplierId'),
                          initialValue: _selectedSupplierId,
                          isExpanded: true,
                          style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)),
                          decoration: _inputDecoration(hint: 'Tanpa Supplier (Pemusnahan / Kerusakan Toko)'),
                          items: [
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text('Tanpa Supplier (Pemusnahan / Kerusakan Toko)', overflow: TextOverflow.ellipsis, style: TextStyle(color: Color(0xFF64748B))),
                            ),
                            if (!_isLoadingSuppliers)
                              ..._suppliers.map((s) => DropdownMenuItem<int?>(
                                    value: s.id,
                                    child: Text(s.name, overflow: TextOverflow.ellipsis),
                                  )),
                          ],
                          onChanged: (v) {
                            setState(() {
                              _selectedSupplierId = v;
                              _errorMessage = null;
                            });
                            _refreshSupplierLimits();
                          },
                        ),
                        const SizedBox(height: 10),

                        // No Surat Retur
                        const Text('No. Surat Retur / Dokumen', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569))),
                        const SizedBox(height: 5),
                        TextField(
                          controller: _refController,
                          style: const TextStyle(fontSize: 12.5, fontFamily: 'monospace'),
                          decoration: _inputDecoration(hint: 'Contoh: RTR-2026/012'),
                        ),
                        const SizedBox(height: 10),

                        // Alasan Keluar (Wajib)
                        RichText(
                          text: const TextSpan(
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                            children: [
                              TextSpan(text: 'Alasan Keluar / Catatan '),
                              TextSpan(text: '*', style: TextStyle(color: _primaryRose, fontWeight: FontWeight.bold)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 5),
                        TextField(
                          controller: _noteController,
                          onChanged: (_) {
                            if (_errorMessage != null) setState(() => _errorMessage = null);
                          },
                          style: const TextStyle(fontSize: 12.5),
                          decoration: _inputDecoration(hint: 'Tulis alasan atau klik opsi di bawah...'),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            _buildReasonChip('+ Retur Cacat Pabrik', 'Retur ke Supplier (Cacat / Rusak)'),
                            _buildReasonChip('+ Retur Kadaluarsa', 'Retur Kadaluarsa ke Supplier'),
                            _buildReasonChip('+ Pemusnahan Toko', 'Pemusnahan Internal (Pecah / Bocor di Toko)'),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),

                  // ── BAGIAN 2: DAFTAR BARANG KELUAR ──────────────────────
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
                            const Icon(Icons.circle, size: 8, color: _primaryRose),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '2. DAFTAR BARANG DIKELUARKAN (${_selectedItems.length})',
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
                                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _primaryRose, decoration: TextDecoration.underline),
                                  ),
                                ),
                              ),
                          ],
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
                                    borderSide: const BorderSide(color: _primaryRose, width: 1.5),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              height: 44,
                              width: 44,
                              decoration: BoxDecoration(
                                color: _primaryRose,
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
                                                '${p.barcode != null && p.barcode!.isNotEmpty ? '#${p.barcode} • ' : ''}Tersedia: ${p.stock} unit',
                                                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                              ),
                                            ],
                                          ),
                                        ),
                                        Text(
                                          alreadyAdded ? '+1 Lagi' : '+ Tambah',
                                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: _primaryRose),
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

                        // Item Cards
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
                                Icon(Icons.remove_circle_outline_rounded, size: 36, color: Colors.grey.shade300),
                                const SizedBox(height: 8),
                                const Text(
                                  'Belum ada barang di daftar retur',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  'Pilih produk dari daftar utama atau cari / scan barcode di atas',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500),
                                ),
                              ],
                            ),
                          )
                        else
                          ..._selectedItems.map((item) {
                            final qty = _quantities[item.id] ?? 0;
                            final maxAllowed = _maxForItem(item);
                            final ineligible = _isIneligibleForSupplier(item);
                            final isOverLimit = qty > maxAllowed;
                            final sisaStock = max(0, item.stock - qty);

                            return Container(
                              margin: const EdgeInsets.only(bottom: 10),
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: ineligible ? const Color(0xFFFFF1F2) : Colors.white,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: (ineligible || isOverLimit) ? const Color(0xFFFDA4AF) : const Color(0xFFE2E8F0),
                                ),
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
                                                    color: const Color(0xFFF1F5F9),
                                                    borderRadius: BorderRadius.circular(10),
                                                  ),
                                                  child: Text(
                                                    'Stok: ${item.stock}',
                                                    style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                                  ),
                                                ),
                                                Text(
                                                  'Maks: $maxAllowed • Sisa: $sisaStock',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: (ineligible || isOverLimit) ? _primaryRose : const Color(0xFF475569),
                                                  ),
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
                                  if (ineligible) ...[
                                    const SizedBox(height: 6),
                                    const Text(
                                      'Rekanan ini tidak pernah memasok produk ini. Hapus item atau pilih Tanpa Supplier.',
                                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _primaryRose),
                                    ),
                                  ] else if (isOverLimit) ...[
                                    const SizedBox(height: 6),
                                    Text(
                                      'Melebihi batas maksimal retur ($maxAllowed unit).',
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: _primaryRose),
                                    ),
                                  ],
                                  const SizedBox(height: 10),
                                  Row(
                                    children: [
                                      SizedBox(
                                        width: 82,
                                        child: TextField(
                                          controller: _qtyControllers[item.id],
                                          enabled: !ineligible,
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
                                              borderSide: const BorderSide(color: _primaryRose, width: 1.5),
                                            ),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      for (final inc in [1, 5]) ...[
                                        InkWell(
                                          onTap: (!ineligible && maxAllowed > 0) ? () => _incrementItemQty(item, inc) : null,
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
                                      InkWell(
                                        onTap: (!ineligible && maxAllowed > 0) ? () => _setMaxItemQty(item) : null,
                                        borderRadius: BorderRadius.circular(8),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFFFFF1F2),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(color: const Color(0xFFFECDD3)),
                                          ),
                                          child: const Text(
                                            'Maks',
                                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: _primaryRose),
                                          ),
                                        ),
                                      ),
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
                          color: const Color(0xFFFFF1F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFECDD3)),
                        ),
                        child: Text(
                          'Keluar: -$_totalUnits unit',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _primaryRose),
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
                          onPressed: (_isSubmitting || _isCheckingLimits || _selectedItems.isEmpty) ? null : _submit,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: _primaryRose,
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
                                  'Keluarkan Semua Barang',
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
        borderSide: const BorderSide(color: _primaryRose, width: 1.5),
      ),
    );
  }
}
