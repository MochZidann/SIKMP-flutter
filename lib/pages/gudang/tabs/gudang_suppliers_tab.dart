import 'package:flutter/material.dart';
import '../../../core/widgets/app_skeleton.dart';
import '../../../core/widgets/empty_data_view.dart';
import '../../../models/supplier.dart';
import '../../../services/supplier_service.dart';
import '../gudang_supplier_mutations_page.dart';
import '../widgets/supplier_form_dialog.dart';

class GudangSuppliersTab extends StatefulWidget {
  const GudangSuppliersTab({super.key});

  @override
  State<GudangSuppliersTab> createState() => _GudangSuppliersTabState();
}

class _GudangSuppliersTabState extends State<GudangSuppliersTab> {
  final SupplierService _supplierService = SupplierService();
  final TextEditingController _searchController = TextEditingController();

  List<Supplier> _suppliers = [];
  bool _isLoading = true;

  static const _primaryOrange = Color(0xFFE65100);

  @override
  void initState() {
    super.initState();
    _loadSuppliers();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadSuppliers() async {
    setState(() => _isLoading = true);
    final suppliers = await _supplierService.getSuppliers(search: _searchController.text.trim());
    if (mounted) {
      setState(() {
        _suppliers = suppliers;
        _isLoading = false;
      });
    }
  }

  List<Supplier> get _filteredSuppliers {
    final query = _searchController.text.trim().toLowerCase();
    return _suppliers.where((s) {
      return query.isEmpty ||
          s.name.toLowerCase().contains(query) ||
          s.code.toLowerCase().contains(query) ||
          (s.contactPerson != null && s.contactPerson!.toLowerCase().contains(query)) ||
          (s.phone != null && s.phone!.toLowerCase().contains(query));
    }).toList();
  }

  int get _totalSuppliersCount => _suppliers.length;
  int get _totalInQty => _suppliers.fold(0, (sum, s) => sum + s.totalIn);
  int get _totalOutQty => _suppliers.fold(0, (sum, s) => sum + s.totalOut);

  void _openCreateSupplier() {
    SupplierFormDialog.show(
      context,
      onSaved: _loadSuppliers,
    );
  }

  void _openEditSupplier(Supplier supplier) {
    SupplierFormDialog.show(
      context,
      supplier: supplier,
      onSaved: _loadSuppliers,
    );
  }

  void _openMutations(Supplier supplier) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (context) => GudangSupplierMutationsPage(supplier: supplier),
      ),
    );
  }

  String _getInitials(String name) {
    final words = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    if (words.isEmpty) return 'SP';
    if (words.length == 1) {
      return words.first.substring(0, words.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    const skipPrefixes = {'pt', 'pt.', 'cv', 'cv.', 'ud', 'ud.', 'tbk', 'fa'};
    final significant = words.where((w) => !skipPrefixes.contains(w.toLowerCase())).toList();
    final source = significant.length >= 2 ? significant : words;
    if (source.length == 1) {
      return source.first.substring(0, source.first.length >= 2 ? 2 : 1).toUpperCase();
    }
    return '${source[0][0]}${source[1][0]}'.toUpperCase();
  }

  ({Color bg, Color fg}) _avatarColors(int index) {
    const palettes = [
      (bg: Color(0xFFE0E7FF), fg: Color(0xFF1E40AF)),
      (bg: Color(0xFFDBEAFE), fg: Color(0xFF1D4ED8)),
      (bg: Color(0xFFFFEDD5), fg: Color(0xFF9A3412)),
      (bg: Color(0xFFD1FAE5), fg: Color(0xFF065F46)),
      (bg: Color(0xFFF3E8FF), fg: Color(0xFF6B21A8)),
    ];
    return palettes[index % palettes.length];
  }

  void _confirmDeleteSupplier(Supplier supplier) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(Icons.delete_outline_rounded, color: Colors.red.shade700, size: 22),
            ),
            const SizedBox(width: 12),
            const Text('Hapus Supplier?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Apakah Anda yakin ingin menghapus rekanan supplier "${supplier.name}"?',
              style: const TextStyle(fontSize: 13, color: Color(0xFF475569)),
            ),
            if (supplier.totalTransactions > 0) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: Colors.amber.shade200),
                ),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_rounded, color: Colors.amber.shade800, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Peringatan: Supplier ini memiliki riwayat mutasi stok. Penghapusan akan ditolak server untuk menjaga integritas data.',
                        style: TextStyle(fontSize: 11, color: Colors.amber.shade900),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        actions: [
          OutlinedButton(
            onPressed: () => Navigator.pop(ctx),
            style: OutlinedButton.styleFrom(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Batal'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              setState(() => _isLoading = true);
              final result = await _supplierService.deleteSupplier(supplier.id);
              if (mounted) {
                if (result['success'] == true) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(result['message'] ?? 'Supplier berhasil dihapus'),
                      backgroundColor: const Color(0xFFE65100),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                  _loadSuppliers();
                } else {
                  setState(() => _isLoading = false);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(result['message'] ?? 'Gagal menghapus supplier'),
                      backgroundColor: Colors.red.shade700,
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade700,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: const Text('Ya, Hapus', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      floatingActionButton: FloatingActionButton(
        onPressed: _openCreateSupplier,
        backgroundColor: _primaryOrange,
        elevation: 3,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: const Icon(Icons.add_rounded, color: Colors.white, size: 28),
      ),
      body: Column(
        children: [
          // ── HEADER SEARCH & 3 KPI CARDS ─────────────────────────────────
          Container(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            color: Colors.white,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Search Bar Pill
                TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Cari supplier, PIC, telepon, atau kode...',
                    hintStyle: const TextStyle(fontSize: 13, color: Color(0xFF64748B)),
                    prefixIcon: const Icon(Icons.search_rounded, color: Color(0xFF475569), size: 20),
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
                    fillColor: const Color(0xFFF1F5F9),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(24),
                      borderSide: const BorderSide(color: _primaryOrange, width: 1.4),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // 3 KPI Metric Cards (Supplier, Pasokan, Retur)
                Row(
                  children: [
                    Expanded(
                      child: _buildKpiBox(
                        label: 'Supplier',
                        value: '$_totalSuppliersCount',
                        bgColor: const Color(0xFFFFF7ED),
                        borderColor: const Color(0xFFFFEDD5),
                        labelColor: _primaryOrange,
                        valueColor: const Color(0xFF9A3412),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildKpiBox(
                        label: 'Pasokan',
                        value: '+$_totalInQty',
                        bgColor: const Color(0xFFECFDF5),
                        borderColor: const Color(0xFFA7F3D0),
                        labelColor: const Color(0xFF065F46),
                        valueColor: const Color(0xFF047857),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _buildKpiBox(
                        label: 'Retur',
                        value: _totalOutQty > 0 ? '-$_totalOutQty' : '0',
                        bgColor: const Color(0xFFFEF2F2),
                        borderColor: const Color(0xFFFECACA),
                        labelColor: const Color(0xFF991B1B),
                        valueColor: const Color(0xFFB91C1C),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFE5E7EB)),

          // ── DAFTAR SUPPLIER ─────────────────────────────────────────────
          Expanded(
            child: _isLoading
                ? ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 80),
                    itemCount: 6,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (_, _) => const SkeletonTransactionTile(),
                  )
                : _filteredSuppliers.isEmpty
                    ? EmptyDataView(
                        icon: Icons.local_shipping_rounded,
                        title: 'Supplier Tidak Ditemukan',
                        subtitle: 'Belum ada data supplier yang cocok dengan kata kunci.',
                        actionLabel: 'Muat Ulang',
                        onAction: _loadSuppliers,
                      )
                    : RefreshIndicator(
                        color: _primaryOrange,
                        onRefresh: _loadSuppliers,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 84),
                          itemCount: _filteredSuppliers.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final s = _filteredSuppliers[index];
                            final colors = _avatarColors(index);
                            final initials = _getInitials(s.name);

                            return Material(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(16),
                                onTap: () => _openMutations(s),
                                child: Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(color: const Color(0xFFE5E7EB)),
                                    boxShadow: [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.025),
                                        blurRadius: 6,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Header Row: Initial Avatar + Name & PIC + Overflow Menu
                                      Row(
                                        crossAxisAlignment: CrossAxisAlignment.center,
                                        children: [
                                          CircleAvatar(
                                            radius: 21,
                                            backgroundColor: colors.bg,
                                            child: Text(
                                              initials,
                                              style: TextStyle(
                                                color: colors.fg,
                                                fontWeight: FontWeight.w800,
                                                fontSize: 13.5,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  s.name,
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 14.5,
                                                    color: Color(0xFF0F172A),
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  'PIC: ${s.contactPerson != null && s.contactPerson!.isNotEmpty ? s.contactPerson! : '-'}',
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color: Color(0xFF64748B),
                                                    fontWeight: FontWeight.w500,
                                                  ),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                          PopupMenuButton<String>(
                                            icon: const Icon(Icons.more_vert_rounded, size: 20, color: Color(0xFF475569)),
                                            padding: EdgeInsets.zero,
                                            color: Colors.white,
                                            surfaceTintColor: Colors.transparent,
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                            onSelected: (val) {
                                              if (val == 'edit') _openEditSupplier(s);
                                              if (val == 'delete') _confirmDeleteSupplier(s);
                                            },
                                            itemBuilder: (ctx) => [
                                              PopupMenuItem(
                                                value: 'edit',
                                                child: Row(
                                                  children: [
                                                    Icon(Icons.edit_outlined, size: 18, color: Colors.blue.shade700),
                                                    const SizedBox(width: 8),
                                                    const Text('Edit Supplier', style: TextStyle(fontSize: 13)),
                                                  ],
                                                ),
                                              ),
                                              PopupMenuItem(
                                                value: 'delete',
                                                child: Row(
                                                  children: [
                                                    Icon(Icons.delete_outline_rounded, size: 18, color: Colors.red.shade700),
                                                    const SizedBox(width: 8),
                                                    Text('Hapus Supplier', style: TextStyle(fontSize: 13, color: Colors.red.shade700)),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 10),

                                      // Telepon
                                      Row(
                                        children: [
                                          const Icon(Icons.phone_outlined, size: 14, color: Color(0xFF475569)),
                                          const SizedBox(width: 6),
                                          Text(
                                            s.phone != null && s.phone!.isNotEmpty ? s.phone! : '-',
                                            style: const TextStyle(
                                              fontSize: 12.5,
                                              fontFamily: 'monospace',
                                              color: Color(0xFF1E293B),
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if (s.address != null && s.address!.isNotEmpty) ...[
                                        const SizedBox(height: 5),
                                        Row(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            const Padding(
                                              padding: EdgeInsets.only(top: 1.5),
                                              child: Icon(Icons.location_on_outlined, size: 14, color: Color(0xFF64748B)),
                                            ),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                s.address!,
                                                style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                      const SizedBox(height: 10),

                                      // Bottom row: +X Masuk, -X Retur / 0 Retur, and Riwayat Pasokan >
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Row(
                                            children: [
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                                decoration: BoxDecoration(
                                                  color: const Color(0xFFDCFCE7),
                                                  borderRadius: BorderRadius.circular(12),
                                                ),
                                                child: Text(
                                                  '+${s.totalIn} Masuk',
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: Color(0xFF15803D),
                                                  ),
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3.5),
                                                decoration: BoxDecoration(
                                                  color: s.totalOut > 0
                                                      ? const Color(0xFFFEE2E2)
                                                      : const Color(0xFFF1F5F9),
                                                  borderRadius: BorderRadius.circular(12),
                                                ),
                                                child: Text(
                                                  s.totalOut > 0 ? '-${s.totalOut} Retur' : '0 Retur',
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.bold,
                                                    color: s.totalOut > 0
                                                        ? const Color(0xFFB91C1C)
                                                        : const Color(0xFF475569),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: const [
                                              Text(
                                                'Riwayat Pasokan',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.bold,
                                                  color: _primaryOrange,
                                                ),
                                              ),
                                              SizedBox(width: 2),
                                              Icon(Icons.chevron_right_rounded, size: 16, color: _primaryOrange),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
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

  Widget _buildKpiBox({
    required String label,
    required String value,
    required Color bgColor,
    required Color borderColor,
    required Color labelColor,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: labelColor),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: valueColor, height: 1.1),
          ),
        ],
      ),
    );
  }
}
