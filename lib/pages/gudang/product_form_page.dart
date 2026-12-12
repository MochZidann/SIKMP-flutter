import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/widgets/barcode_scanner_sheet.dart';
import '../../core/widgets/product_image_widget.dart';
import '../../models/product.dart';
import '../../models/supplier.dart';
import '../../services/auth_service.dart';
import '../../services/gudang_service.dart';
import '../../services/supabase_service.dart';
import '../../services/supplier_service.dart';

class ProductFormPage extends StatefulWidget {
  final Product? product;
  final VoidCallback? onProductSaved;

  const ProductFormPage({
    super.key,
    this.product,
    this.onProductSaved,
  });

  static Future<void> open(
    BuildContext context, {
    Product? product,
    VoidCallback? onProductSaved,
  }) {
    return Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ProductFormPage(
          product: product,
          onProductSaved: onProductSaved,
        ),
      ),
    );
  }

  @override
  State<ProductFormPage> createState() => _ProductFormPageState();
}

class _ProductFormPageState extends State<ProductFormPage> {
  final _formKey = GlobalKey<FormState>();
  final GudangService _gudangService = GudangService();

  late final TextEditingController _barcodeCtrl;
  late final TextEditingController _nameCtrl;
  late final TextEditingController _categoryCtrl;
  late final TextEditingController _priceCtrl;
  late final TextEditingController _memberPriceCtrl;
  late final TextEditingController _purchasePriceCtrl;
  late final TextEditingController _stockCtrl;
  late final TextEditingController _minimumStockCtrl;

  bool _isSaving = false;
  List<String> _categorySuggestions = [];

  int? _selectedSupplierId;
  List<Supplier> _suppliers = [];
  bool _isLoadingSuppliers = true;

  bool _showInPos = true;
  bool _isTaxable = false;

  final ImagePicker _picker = ImagePicker();
  Uint8List? _pickedImageBytes;
  String? _pickedImageBase64;
  bool _removeImage = false;

  static const _primaryOrange = Color(0xFFE65100);

  bool get _isEdit => widget.product != null;

  @override
  void initState() {
    super.initState();
    final p = widget.product;
    _barcodeCtrl = TextEditingController(text: p?.barcode ?? '');
    _nameCtrl = TextEditingController(text: p?.name ?? '');
    _categoryCtrl = TextEditingController(text: p?.category ?? 'Umum');
    _priceCtrl = TextEditingController(text: p != null ? p.price.toString() : '');
    _memberPriceCtrl = TextEditingController(
      text: (p?.memberPrice != null && p!.memberPrice! > 0) ? p.memberPrice.toString() : '',
    );
    _purchasePriceCtrl = TextEditingController(text: p != null ? p.purchasePrice.toString() : '');
    _stockCtrl = TextEditingController(text: p != null ? p.stock.toString() : '0');
    _minimumStockCtrl = TextEditingController(text: p != null ? p.minimumStock.toString() : '5');
    _selectedSupplierId = p?.supplierId;
    _showInPos = true;

    _fetchCategories();
    _fetchSuppliers();
  }

  @override
  void dispose() {
    _barcodeCtrl.dispose();
    _nameCtrl.dispose();
    _categoryCtrl.dispose();
    _priceCtrl.dispose();
    _memberPriceCtrl.dispose();
    _purchasePriceCtrl.dispose();
    _stockCtrl.dispose();
    _minimumStockCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchSuppliers() async {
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

  Future<void> _fetchCategories() async {
    final cats = await _gudangService.getCategories();
    if (mounted) {
      setState(() {
        _categorySuggestions = cats
            .map((c) => c['name']?.toString() ?? '')
            .where((name) => name.isNotEmpty)
            .toSet()
            .toList();
      });
    }
  }

  Future<void> _scanBarcode() async {
    final scanned = await BarcodeScannerSheet.show(
      context,
      title: 'Pindai Barcode Barang',
    );

    if (scanned != null && scanned.isNotEmpty && mounted) {
      setState(() {
        _barcodeCtrl.text = scanned;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Barcode terbaca: $scanned'),
          duration: const Duration(seconds: 2),
          backgroundColor: _primaryOrange,
        ),
      );
    }
  }

  Future<void> _pickImage(ImageSource source) async {
    try {
      final XFile? image = await _picker.pickImage(
        source: source,
        maxWidth: 800,
        maxHeight: 800,
        imageQuality: 80,
      );
      if (image != null) {
        final length = await image.length();
        if (length > 5 * 1024 * 1024) {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Ukuran foto terlalu besar (maksimal 5MB). Silakan gunakan foto yang lebih kecil.'),
                backgroundColor: Color(0xFFC62828),
              ),
            );
          }
          return;
        }

        final bytes = await image.readAsBytes();
        if (mounted) {
          setState(() {
            _pickedImageBytes = bytes;
            _pickedImageBase64 = base64Encode(bytes);
            _removeImage = false;
          });
        }
      }
    } on MissingPluginException {
      if (mounted) _showRestartNoticeDialog();
    } catch (e) {
      debugPrint('Error picking image: $e');
      final errorStr = e.toString();
      if (errorStr.contains('MissingPluginException')) {
        if (mounted) _showRestartNoticeDialog();
        return;
      }

      String message = 'Gagal memilih foto: $e';
      if (errorStr.contains('permission') || errorStr.contains('denied')) {
        message = 'Izin kamera / galeri ditolak. Harap izinkan akses kamera pada pengaturan aplikasi.';
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message), backgroundColor: Colors.red.shade700),
        );
      }
    }
  }

  void _showRestartNoticeDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Row(
          children: [
            Icon(Icons.restart_alt_rounded, color: _primaryOrange, size: 28),
            SizedBox(width: 10),
            Expanded(
              child: Text('Perlu Restart Aplikasi', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        content: const Text(
          'Plugin kamera & galeri baru saja dipasang ke dalam kode Flutter.\n\n'
          'Karena Android memerlukan pendaftaran channel native yang baru di APK, Hot Reload tidak dapat menerapkannya saat aplikasi sedang aktif.\n\n'
          'Silakan STOP debug / tutup aplikasi sepenuhnya, lalu jalankan kembali (flutter run).',
          style: TextStyle(fontSize: 13, height: 1.4),
        ),
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _primaryOrange,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Mengerti'),
          ),
        ],
      ),
    );
  }

  void _showImagePickerOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 16),
              const Text('Pilih Sumber Foto Barang', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: _primaryOrange.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.camera_alt_rounded, color: _primaryOrange),
                ),
                title: const Text('Ambil dari Kamera', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Foto langsung menggunakan kamera perangkat'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.camera);
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: Colors.blue.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(Icons.photo_library_rounded, color: Colors.blue),
                ),
                title: const Text('Pilih dari Galeri', style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: const Text('Pilih foto barang dari galeri perangkat'),
                onTap: () {
                  Navigator.pop(ctx);
                  _pickImage(ImageSource.gallery);
                },
              ),
              if (_pickedImageBytes != null ||
                  (!_removeImage &&
                      widget.product?.imagePath != null &&
                      widget.product!.imagePath!.isNotEmpty)) ...[
                const Divider(),
                ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.red.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(Icons.delete_outline_rounded, color: Colors.red),
                  ),
                  title: const Text('Hapus Foto', style: TextStyle(color: Colors.red, fontWeight: FontWeight.w600)),
                  subtitle: const Text('Hapus foto dari barang ini'),
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      _pickedImageBytes = null;
                      _pickedImageBase64 = null;
                      _removeImage = true;
                    });
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _saveProduct() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isSaving = true);

    final currentUserId = AuthService().currentUser?.id;
    final price = int.tryParse(_priceCtrl.text.trim()) ?? 0;
    final memberPriceText = _memberPriceCtrl.text.trim();
    final memberPrice = memberPriceText.isNotEmpty ? int.tryParse(memberPriceText) : null;
    final purchasePrice = int.tryParse(_purchasePriceCtrl.text.trim()) ?? 0;
    final minStock = int.tryParse(_minimumStockCtrl.text.trim()) ?? (widget.product?.minimumStock ?? 5);
    final stock = _isEdit
        ? (widget.product?.stock ?? 0)
        : (int.tryParse(_stockCtrl.text.trim()) ?? 0);

    final productData = Product(
      id: widget.product?.id ?? 0,
      name: _nameCtrl.text.trim(),
      barcode: _barcodeCtrl.text.trim().isNotEmpty ? _barcodeCtrl.text.trim() : null,
      category: _categoryCtrl.text.trim().isNotEmpty ? _categoryCtrl.text.trim() : 'Umum',
      price: price,
      memberPrice: memberPrice,
      purchasePrice: purchasePrice,
      stock: stock,
      minimumStock: minStock,
      imagePath: widget.product?.imagePath,
    );

    String? uploadedSupabaseUrl;
    if (_pickedImageBytes != null && SupabaseService.isConfigured) {
      try {
        final cleanName = _nameCtrl.text.trim().replaceAll(RegExp(r'\s+'), '_');
        final filename = 'prod_${cleanName}_${DateTime.now().millisecondsSinceEpoch}.jpg';
        uploadedSupabaseUrl = await SupabaseService.uploadProductImage(
          bytes: _pickedImageBytes!,
          fileName: filename,
          oldImageUrl: _isEdit ? widget.product?.imagePath : null,
          cleanProductName: _nameCtrl.text.trim(),
        );

        if (_isEdit && widget.product != null && widget.product!.name.trim() != _nameCtrl.text.trim()) {
          await SupabaseService.cleanOldProductImages(productName: widget.product!.name);
        }
      } catch (e) {
        debugPrint('Supabase upload exception: $e');
      }
    } else if (_isEdit && _removeImage && SupabaseService.isConfigured) {
      try {
        if (widget.product?.imagePath != null) {
          await SupabaseService.deleteProductImage(widget.product!.imagePath);
        }
        await SupabaseService.cleanOldProductImages(productName: _nameCtrl.text.trim());
        if (widget.product != null && widget.product!.name.trim() != _nameCtrl.text.trim()) {
          await SupabaseService.cleanOldProductImages(productName: widget.product!.name);
        }
      } catch (e) {
        debugPrint('Supabase delete exception: $e');
      }
    }

    final result = _isEdit
        ? await _gudangService.updateProduct(
            productData,
            userId: currentUserId,
            imageUrl: uploadedSupabaseUrl,
            imageBase64: uploadedSupabaseUrl == null ? _pickedImageBase64 : null,
            removeImage: _removeImage,
          )
        : await _gudangService.storeProduct(
            productData,
            userId: currentUserId,
            supplierId: _selectedSupplierId,
            imageUrl: uploadedSupabaseUrl,
            imageBase64: uploadedSupabaseUrl == null ? _pickedImageBase64 : null,
          );

    if (mounted) {
      setState(() => _isSaving = false);
      if (result['success'] == true) {
        Navigator.pop(context);
        final baseMsg = result['message'] ?? 'Berhasil disimpan';
        final successMsg = uploadedSupabaseUrl != null
            ? '$baseMsg (Foto terunggah ke Supabase Storage)'
            : baseMsg;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(successMsg), backgroundColor: Colors.green.shade700),
        );
        widget.onProductSaved?.call();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result['message'] ?? 'Gagal menyimpan barang'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: _primaryOrange,
        elevation: 0,
        foregroundColor: Colors.white,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _isEdit ? 'Edit Data Barang' : 'Tambah Barang Baru',
              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold),
            ),
            Text(
              _isEdit ? 'Ubah informasi katalog barang' : 'Registrasi barang baru ke gudang',
              style: TextStyle(fontSize: 11, color: Colors.white.withValues(alpha: 0.88)),
            ),
          ],
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── BAGIAN 1: FOTO & IDENTITAS BARANG ─────────────────────
              _buildSectionCard(
                title: '1. Informasi & Identitas Produk',
                icon: Icons.inventory_2_outlined,
                children: [
                  _buildImagePickerSection(),

                  TextFormField(
                    controller: _nameCtrl,
                    textCapitalization: TextCapitalization.words,
                    decoration: _fieldDecoration(
                      label: 'Nama Barang *',
                      hint: 'Contoh: Minyak Goreng 1L',
                      prefixIcon: Icons.inventory_2_outlined,
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Nama barang wajib diisi';
                      if (v.trim().length < 2) return 'Nama barang minimal 2 karakter';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),

                  TextFormField(
                    controller: _barcodeCtrl,
                    decoration: _fieldDecoration(
                      label: 'Barcode / Kode EAN-13',
                      hint: 'Pindai atau ketik barcode...',
                      prefixIcon: Icons.qr_code_rounded,
                      suffixIcon: Tooltip(
                        message: 'Scan Barcode Kamera',
                        child: IconButton(
                          icon: const Icon(Icons.qr_code_scanner_rounded, color: _primaryOrange),
                          onPressed: _isSaving ? null : _scanBarcode,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  Autocomplete<String>(
                    initialValue: TextEditingValue(text: _categoryCtrl.text),
                    optionsBuilder: (textEditingValue) {
                      if (textEditingValue.text.isEmpty) return _categorySuggestions;
                      return _categorySuggestions.where(
                        (cat) => cat.toLowerCase().contains(textEditingValue.text.toLowerCase()),
                      );
                    },
                    onSelected: (val) => _categoryCtrl.text = val,
                    fieldViewBuilder: (context, fieldTextEditingController, focusNode, onFieldSubmitted) {
                      fieldTextEditingController.addListener(() {
                        _categoryCtrl.text = fieldTextEditingController.text;
                      });
                      return TextFormField(
                        controller: fieldTextEditingController,
                        focusNode: focusNode,
                        decoration: _fieldDecoration(
                          label: 'Kategori Barang',
                          hint: 'Pilih atau ketik kategori baru',
                          prefixIcon: Icons.category_outlined,
                        ),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ── BAGIAN 2: HARGA & STOK ────────────────────────────────
              _buildSectionCard(
                title: '2. Harga & Pengaturan Stok',
                icon: Icons.payments_outlined,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextFormField(
                          controller: _priceCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: _fieldDecoration(
                            label: 'Harga Jual (Rp) *',
                            prefixIcon: Icons.payments_outlined,
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'Wajib diisi';
                            final p = int.tryParse(v.trim());
                            if (p == null || p < 0) return 'Format salah';
                            return null;
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextFormField(
                          controller: _purchasePriceCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: _fieldDecoration(
                            label: 'Harga Modal (Rp)',
                            prefixIcon: Icons.price_change_outlined,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  TextFormField(
                    controller: _memberPriceCtrl,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    decoration: InputDecoration(
                      labelText: 'Harga Khusus Member (Rp)',
                      hintText: 'Opsional (lebih murah untuk anggota)',
                      helperText: 'Kosongkan jika sama dengan harga normal.',
                      filled: true,
                      fillColor: Colors.white,
                      prefixIcon: const Icon(Icons.loyalty_rounded, color: Color(0xFF7C3AED), size: 20),
                      suffixIcon: Container(
                        margin: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEDE9FE),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFDDD6FE)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.stars_rounded, size: 13, color: Color(0xFF7C3AED)),
                            SizedBox(width: 4),
                            Text(
                              'Member',
                              style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED)),
                            ),
                          ],
                        ),
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFDDD6FE)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFFDDD6FE)),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: const BorderSide(color: Color(0xFF7C3AED), width: 1.5),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 14),

                  Row(
                    children: [
                      if (!_isEdit) ...[
                        Expanded(
                          child: TextFormField(
                            controller: _stockCtrl,
                            keyboardType: TextInputType.number,
                            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                            decoration: _fieldDecoration(
                              label: 'Stok Awal *',
                              prefixIcon: Icons.warehouse_rounded,
                            ),
                            validator: (v) {
                              if (v == null || v.trim().isEmpty) return 'Min 0';
                              return null;
                            },
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: TextFormField(
                          controller: _minimumStockCtrl,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          decoration: _fieldDecoration(
                            label: 'Stok Minimum *',
                            prefixIcon: Icons.warning_amber_rounded,
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) return 'Min 0';
                            return null;
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // ── BAGIAN 3: SUPPLIER & OPSI TAMBAHAN ────────────────────
              _buildSectionCard(
                title: '3. Supplier & Opsi Katalog',
                icon: Icons.tune_rounded,
                children: [
                  if (!_isEdit) ...[
                    DropdownButtonFormField<int?>(
                      key: ValueKey('prod_spl_$_selectedSupplierId'),
                      initialValue: _selectedSupplierId,
                      isExpanded: true,
                      style: const TextStyle(fontSize: 13.5, color: Color(0xFF1F2937)),
                      decoration: _fieldDecoration(
                        label: 'Supplier / Pemasok (Opsional)',
                        prefixIcon: Icons.local_shipping_outlined,
                      ),
                      items: [
                        const DropdownMenuItem<int?>(
                          value: null,
                          child: Text(
                            '-- Tanpa Supplier / Sumber Lain --',
                            style: TextStyle(color: Color(0xFF6B7280), fontSize: 13),
                          ),
                        ),
                        if (!_isLoadingSuppliers)
                          ..._suppliers.map(
                            (s) => DropdownMenuItem<int?>(
                              value: s.id,
                              child: Text(
                                s.name,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w500),
                              ),
                            ),
                          ),
                      ],
                      onChanged: (val) => setState(() => _selectedSupplierId = val),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      children: [
                        CheckboxListTile(
                          value: _showInPos,
                          activeColor: _primaryOrange,
                          dense: true,
                          title: const Text(
                            'Tampilkan di Katalog POS',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Produk dapat dicari dan ditransaksikan oleh kasir',
                            style: TextStyle(fontSize: 11),
                          ),
                          controlAffinity: ListTileControlAffinity.leading,
                          onChanged: (val) => setState(() => _showInPos = val ?? true),
                        ),
                        const Divider(height: 1, indent: 14, endIndent: 14),
                        CheckboxListTile(
                          value: _isTaxable,
                          activeColor: _primaryOrange,
                          dense: true,
                          title: const Text(
                            'Barang Kena Pajak (PPN)',
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                          subtitle: const Text(
                            'Tandai barang yang dikenakan tarif pajak pertambahan nilai',
                            style: TextStyle(fontSize: 11),
                          ),
                          controlAffinity: ListTileControlAffinity.leading,
                          onChanged: (val) => setState(() => _isTaxable = val ?? false),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: Colors.grey.shade200)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: Row(
            children: [
              OutlinedButton(
                onPressed: _isSaving ? null : () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
                  side: BorderSide(color: Colors.grey.shade300),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  foregroundColor: const Color(0xFF475569),
                ),
                child: const Text('Batal', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: _primaryOrange,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _isSaving ? null : _saveProduct,
                  icon: _isSaving
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                        )
                      : const Icon(Icons.save_rounded, size: 19),
                  label: Text(
                    _isSaving ? 'Menyimpan...' : (_isEdit ? 'Simpan Perubahan' : 'Simpan Barang'),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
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
              Icon(icon, size: 17, color: _primaryOrange),
              const SizedBox(width: 7),
              Text(
                title,
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }

  InputDecoration _fieldDecoration({
    required String label,
    String? hint,
    required IconData prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: Colors.white,
      prefixIcon: Icon(prefixIcon, color: _primaryOrange, size: 20),
      suffixIcon: suffixIcon,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: _primaryOrange, width: 1.5),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    );
  }

  Widget _buildImagePickerSection() {
    final hasNewImage = _pickedImageBytes != null;
    final hasExistingImage = !_removeImage &&
        widget.product?.imagePath != null &&
        widget.product!.imagePath!.isNotEmpty;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: (hasNewImage || hasExistingImage)
              ? _primaryOrange.withValues(alpha: 0.4)
              : const Color(0xFFE2E8F0),
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: SizedBox(
              width: 64,
              height: 64,
              child: hasNewImage
                  ? Image.memory(_pickedImageBytes!, fit: BoxFit.cover)
                  : hasExistingImage
                      ? ProductImageWidget(
                          imagePath: widget.product!.imagePath,
                          category: _categoryCtrl.text,
                          size: 64,
                          borderRadius: BorderRadius.circular(10),
                        )
                      : Container(
                          color: _primaryOrange.withValues(alpha: 0.1),
                          child: const Icon(Icons.add_a_photo_outlined, color: _primaryOrange, size: 28),
                        ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      hasNewImage
                          ? 'Foto Baru Dipilih'
                          : hasExistingImage
                              ? 'Foto Barang Aktif'
                              : 'Foto Produk (Opsional)',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    if (hasNewImage) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: Colors.green.shade50,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: Colors.green.shade400, width: 0.5),
                        ),
                        child: Text(
                          'BARU',
                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.green.shade800),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  (hasNewImage || hasExistingImage)
                      ? 'Format JPG/PNG, tampil di katalog & kasir'
                      : 'Ambil foto dari kamera atau galeri',
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    InkWell(
                      onTap: _isSaving ? null : _showImagePickerOptions,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: _primaryOrange,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              (hasNewImage || hasExistingImage)
                                  ? Icons.cameraswitch_rounded
                                  : Icons.camera_alt_rounded,
                              color: Colors.white,
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              (hasNewImage || hasExistingImage) ? 'Ganti Foto' : 'Pilih Foto',
                              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (hasNewImage || hasExistingImage) ...[
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: _isSaving
                            ? null
                            : () {
                                setState(() {
                                  _pickedImageBytes = null;
                                  _pickedImageBase64 = null;
                                  _removeImage = true;
                                });
                              },
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                          decoration: BoxDecoration(
                            color: Colors.red.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.red.shade200),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.delete_outline_rounded, color: Colors.red.shade700, size: 14),
                              const SizedBox(width: 4),
                              Text(
                                'Hapus',
                                style: TextStyle(color: Colors.red.shade700, fontSize: 11, fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
