import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../models/product.dart';
import '../../../models/product_supplier_item.dart';
import '../../../services/gudang_service.dart';

class StockOutDialog extends StatefulWidget {
  final Product product;
  final VoidCallback onStockUpdated;

  const StockOutDialog({
    super.key,
    required this.product,
    required this.onStockUpdated,
  });

  static Future<void> show(
    BuildContext context, {
    required Product product,
    required VoidCallback onStockUpdated,
  }) {
    return showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StockOutDialog(
        product: product,
        onStockUpdated: onStockUpdated,
      ),
    );
  }

  @override
  State<StockOutDialog> createState() => _StockOutDialogState();
}

class _StockOutDialogState extends State<StockOutDialog> {
  final _formKey = GlobalKey<FormState>();
  final _qtyController = TextEditingController();
  final _refController = TextEditingController();
  final _noteController = TextEditingController();

  int? _selectedSupplierId;
  int _selectedSupplierLimit = 0;
  List<ProductSupplierItem> _suppliers = [];
  bool _isLoadingSuppliers = true;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _loadRelevantSuppliers();
  }

  @override
  void dispose() {
    _qtyController.dispose();
    _refController.dispose();
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadRelevantSuppliers() async {
    try {
      final list = await GudangService().getProductSuppliers(widget.product.id);
      if (mounted) {
        setState(() {
          _suppliers = list;
          _isLoadingSuppliers = false;
          if (_suppliers.isNotEmpty) {
            _selectedSupplierId = _suppliers.first.id;
            _selectedSupplierLimit = _suppliers.first.netAvailable;
          } else {
            _selectedSupplierId = null;
            _selectedSupplierLimit = widget.product.stock;
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _isLoadingSuppliers = false;
          _selectedSupplierId = null;
          _selectedSupplierLimit = widget.product.stock;
        });
      }
    }
  }

  ProductSupplierItem? get _selectedSupplierObj {
    if (_selectedSupplierId == null) return null;
    for (final s in _suppliers) {
      if (s.id == _selectedSupplierId) return s;
    }
    return null;
  }

  int get _maxStockOutQty {
    if (_selectedSupplierId != null) {
      return min(widget.product.stock, _selectedSupplierLimit);
    }
    return widget.product.stock;
  }

  void _incrementQty(int delta) {
    final maxAllowed = _maxStockOutQty;
    if (maxAllowed <= 0) return;
    final current = int.tryParse(_qtyController.text.trim()) ?? 0;
    final next = (current + delta).clamp(1, maxAllowed);
    setState(() {
      _qtyController.text = next.toString();
    });
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) return;

    final qty = int.tryParse(_qtyController.text.trim());
    if (qty == null || qty <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Jumlah barang keluar minimal 1 unit'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (qty > widget.product.stock) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Stok tidak mencukupi! Maksimal: ${widget.product.stock} unit'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    if (_selectedSupplierId != null && qty > _selectedSupplierLimit) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Jumlah melebihi sisa pasokan rekanan ($_selectedSupplierLimit unit)'),
          backgroundColor: Colors.red,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);

    final res = await GudangService().recordStockOut(
      product: widget.product,
      quantity: qty,
      supplierId: _selectedSupplierId,
      referenceNo: _refController.text.trim().isEmpty ? null : _refController.text.trim(),
      note: _noteController.text.trim(),
    );

    if (mounted) {
      setState(() => _isSubmitting = false);
      if (res['success'] == true) {
        Navigator.pop(context);
        widget.onStockUpdated();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? 'Barang keluar berhasil dicatat'),
            backgroundColor: const Color(0xFFE11D48),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(res['message'] ?? 'Gagal mencatat barang keluar'),
            backgroundColor: Colors.red.shade700,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _buildPresetChip(String label, String noteValue) {
    return InkWell(
      onTap: () {
        setState(() {
          _noteController.text = noteValue;
        });
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5E7EB)),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Color(0xFF4B5563),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    const primaryRose = Color(0xFFE11D48);
    const lightRose = Color(0xFFFFE4E6);

    final currentTypedQty = int.tryParse(_qtyController.text.trim()) ?? 0;
    final isExceedingSupplier = _selectedSupplierId != null && currentTypedQty > _selectedSupplierLimit;

    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── HEADER MODAL ─────────────────────────────────────
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        width: 38,
                        height: 38,
                        decoration: const BoxDecoration(
                          color: lightRose,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.remove_rounded,
                          color: primaryRose,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Barang Keluar / Retur',
                              style: TextStyle(
                                fontSize: 16.5,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF111827),
                              ),
                            ),
                            const SizedBox(height: 3),
                            RichText(
                              text: TextSpan(
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: Color(0xFF4B5563),
                                ),
                                children: [
                                  TextSpan(
                                    text: widget.product.name,
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  const TextSpan(text: '  •  Stok tersedia: '),
                                  TextSpan(
                                    text: '${widget.product.stock} unit',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                      color: primaryRose,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(),
                        icon: const Icon(Icons.close_rounded, color: Color(0xFF9CA3AF), size: 22),
                        onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  const Divider(height: 1, color: Color(0xFFF3F4F6)),
                  const SizedBox(height: 16),

                  // ── SUPPLIER TUJUAN RETUR (HANYA YANG PERNAH MENGSUPLAI) ──
                  Row(
                    children: [
                      const Text(
                        'Supplier Tujuan Retur ',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF4B5563),
                        ),
                      ),
                      const Text(
                        '*',
                        style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      if (_isLoadingSuppliers) ...[
                        const SizedBox(width: 8),
                        const SizedBox(
                          width: 12,
                          height: 12,
                          child: CircularProgressIndicator(strokeWidth: 1.8, color: primaryRose),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  _isLoadingSuppliers
                      ? Container(
                          height: 48,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: const Color(0xFFE5E7EB)),
                            color: const Color(0xFFF9FAFB),
                          ),
                          alignment: Alignment.centerLeft,
                          child: const Text(
                            'Memuat riwayat supplier pemasok...',
                            style: TextStyle(fontSize: 13, color: Color(0xFF9CA3AF)),
                          ),
                        )
                      : DropdownButtonFormField<int?>(
                          key: ValueKey(_selectedSupplierId),
                          initialValue: _selectedSupplierId,
                          isExpanded: true,
                          style: const TextStyle(fontSize: 13.5, color: Color(0xFF1F2937)),
                          decoration: InputDecoration(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                            ),
                            enabledBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                              borderSide: const BorderSide(color: primaryRose, width: 1.5),
                            ),
                          ),
                          items: [
                            // Rekanan yang relevan (pernah mengsuplai barang ini)
                            ..._suppliers.map(
                              (s) => DropdownMenuItem<int?>(
                                value: s.id,
                                child: Text(
                                  '${s.name} (Sisa: ${s.netAvailable} unit)',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                ),
                              ),
                            ),
                            // Opsi Retur Internal / Tanpa Supplier
                            const DropdownMenuItem<int?>(
                              value: null,
                              child: Text(
                                'Tanpa Supplier (Kerusakan / Internal Toko)',
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(color: Color(0xFF4B5563), fontSize: 13),
                              ),
                            ),
                          ],
                          onChanged: (val) {
                            setState(() {
                              _selectedSupplierId = val;
                              if (val != null) {
                                final s = _suppliers.firstWhere(
                                  (item) => item.id == val,
                                  orElse: () => ProductSupplierItem(
                                    id: val,
                                    name: '',
                                    totalIn: 0,
                                    totalOut: 0,
                                    netAvailable: widget.product.stock,
                                  ),
                                );
                                _selectedSupplierLimit = s.netAvailable;
                              } else {
                                _selectedSupplierLimit = widget.product.stock;
                              }
                            });
                          },
                        ),
                  if (!_isLoadingSuppliers && _selectedSupplierObj != null) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _selectedSupplierLimit > 0
                            ? const Color(0xFFFFF1F2)
                            : const Color(0xFFFEF3C7),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _selectedSupplierLimit > 0
                              ? const Color(0xFFFECDD3)
                              : const Color(0xFFFDE68A),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _selectedSupplierLimit > 0
                                ? Icons.info_outline_rounded
                                : Icons.warning_amber_rounded,
                            size: 14,
                            color: _selectedSupplierLimit > 0
                                ? primaryRose
                                : const Color(0xFFB45309),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              _selectedSupplierLimit <= 0
                                  ? 'Sisa pasokan rekanan ini 0 unit. Pilih rekanan lain atau Tanpa Supplier.'
                                  : 'Sisa pasokan: $_selectedSupplierLimit unit'
                                      '${_selectedSupplierObj!.lastInDate != null ? ' • Terakhir: ${_selectedSupplierObj!.lastInDate}' : ''}'
                                      '${_selectedSupplierObj!.lastRef != null && _selectedSupplierObj!.lastRef!.isNotEmpty ? ' (Ref: ${_selectedSupplierObj!.lastRef})' : ''}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _selectedSupplierLimit > 0
                                    ? const Color(0xFF9F1239)
                                    : const Color(0xFF92400E),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 14),

                  // ── ROW: JUMLAH KELUAR & NO. SURAT RETUR ──────────────
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final isNarrow = constraints.maxWidth < 340;
                      final leftField = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              RichText(
                                text: const TextSpan(
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF4B5563),
                                  ),
                                  children: [
                                    TextSpan(text: 'Jumlah Keluar '),
                                    TextSpan(
                                      text: '*',
                                      style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                              Text(
                                'Maks: $_maxStockOutQty',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: Color(0xFF6B7280),
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _qtyController,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: '0',
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: primaryRose, width: 1.5),
                              ),
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return 'Wajib diisi';
                              final n = int.tryParse(v.trim());
                              if (n == null || n <= 0) return 'Min 1';
                              if (n > widget.product.stock) return 'Maks ${widget.product.stock}';
                              if (_selectedSupplierId != null && n > _selectedSupplierLimit) {
                                return 'Melebihi sisa pasokan ($_selectedSupplierLimit unit)';
                              }
                              return null;
                            },
                          ),
                          if (isExceedingSupplier) ...[
                            const SizedBox(height: 4),
                            Text(
                              'Melebihi sisa pasokan ($_selectedSupplierLimit unit)',
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFFE11D48),
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              for (final inc in [1, 5]) ...[
                                InkWell(
                                  onTap: _maxStockOutQty > 0 ? () => _incrementQty(inc) : null,
                                  borderRadius: BorderRadius.circular(8),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFFFF1F2),
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(color: const Color(0xFFFECDD3)),
                                    ),
                                    child: Text(
                                      '+$inc',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                        color: primaryRose,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 5),
                              ],
                              InkWell(
                                onTap: _maxStockOutQty > 0
                                    ? () => setState(() => _qtyController.text = _maxStockOutQty.toString())
                                    : null,
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF1F2),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: const Color(0xFFFECDD3)),
                                  ),
                                  child: const Text(
                                    'Maks',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: primaryRose,
                                    ),
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  '→ ${max(0, widget.product.stock - currentTypedQty)} unit',
                                  textAlign: TextAlign.right,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: primaryRose,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      );

                      final rightField = Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'No. Dokumen / Surat Retur',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF4B5563),
                            ),
                          ),
                          const SizedBox(height: 6),
                          TextFormField(
                            controller: _refController,
                            decoration: InputDecoration(
                              hintText: 'Opsional (misal: RTR-001)',
                              hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                              ),
                              focusedBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(color: primaryRose, width: 1.5),
                              ),
                            ),
                          ),
                        ],
                      );

                      if (isNarrow) {
                        return Column(
                          children: [
                            leftField,
                            const SizedBox(height: 14),
                            rightField,
                          ],
                        );
                      }

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: leftField),
                          const SizedBox(width: 12),
                          Expanded(child: rightField),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 14),

                  // ── ALASAN RETUR / CATATAN (WAJIB) ────────────────────
                  RichText(
                    text: const TextSpan(
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: Color(0xFF4B5563),
                      ),
                      children: [
                        TextSpan(text: 'Alasan Keluar / Catatan '),
                        TextSpan(
                          text: '*',
                          style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: _noteController,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: 'Tulis alasan atau klik opsi di bawah...',
                      hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF9CA3AF)),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFE5E7EB)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: primaryRose, width: 1.5),
                      ),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Alasan keluar / retur wajib diisi';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),

                  // Quick Chips persis seperti Web
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _buildPresetChip('+ Barang Rusak / Cacat', 'Barang Rusak / Cacat'),
                      _buildPresetChip('+ Retur ke Supplier', 'Retur ke Supplier'),
                      _buildPresetChip('+ Kadaluarsa', 'Kadaluarsa'),
                      _buildPresetChip('+ Pemusnahan Internal', 'Pemusnahan Internal'),
                    ],
                  ),
                  const SizedBox(height: 22),

                  // ── ACTION BUTTONS ───────────────────────────────────
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      OutlinedButton(
                        onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                          side: const BorderSide(color: Color(0xFFE5E7EB)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                          foregroundColor: const Color(0xFF374151),
                        ),
                        child: const Text(
                          'Batal',
                          style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13.5),
                        ),
                      ),
                      const SizedBox(width: 10),
                      ElevatedButton(
                        onPressed: (_isSubmitting || _isLoadingSuppliers || _maxStockOutQty <= 0) ? null : _submit,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: primaryRose,
                          foregroundColor: Colors.white,
                          elevation: 0,
                          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Text(
                                'Keluarkan Barang',
                                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
                              ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
