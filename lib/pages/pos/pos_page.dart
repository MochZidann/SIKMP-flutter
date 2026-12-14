import 'package:flutter/material.dart';
import '../../core/widgets/app_top_bar_title.dart';
import '../../models/member.dart';
import '../../models/product.dart';
import '../../models/qris_response.dart';
import '../../services/pos_service.dart';
import '../admin/widgets/member_form_dialog.dart';
import 'widgets/cash_payment_bottom_sheet.dart';
import 'widgets/pos_cart_bottom_sheet.dart';
import 'widgets/pos_checkout_bar.dart';
import 'widgets/pos_product_catalog.dart';
import 'widgets/pos_receipt_dialog.dart';
import 'widgets/qris_modal_bottom_sheet.dart';
import 'widgets/pos_closing_sheet.dart';

class PosPage extends StatefulWidget {
  final bool isEmbedded;
  final VoidCallback? onSaleCompleted;

  const PosPage({
    super.key,
    this.isEmbedded = false,
    this.onSaleCompleted,
  });

  @override
  PosPageState createState() => PosPageState();
}

class PosPageState extends State<PosPage> {
  final PosService _posService = PosService();

  List<Product> _products = [];
  bool _isLoadingProducts = true;
  final Map<int, int> _cart = {}; // productId -> quantity
  Member? _selectedMember;

  bool _isGenerating = false;

  /// Memuat ulang daftar produk dari server untuk sinkronisasi eksternal
  Future<void> reloadProducts() async {
    await _loadProducts(silent: _products.isNotEmpty);
  }

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts({bool silent = false}) async {
    if (!silent) {
      setState(() => _isLoadingProducts = true);
    }
    final prods = await _posService.getProducts();
    if (mounted) {
      setState(() {
        _products = prods;
        _isLoadingProducts = false;
      });
    }
  }

  /// Tambah kuantitas produk ke keranjang POS
  void addToCart(Product product) {
    setState(() {
      _cart[product.id] = (_cart[product.id] ?? 0) + 1;
    });
  }

  /// Pindai & tambahkan produk ke keranjang berdasarkan kode barcode atau ID
  Future<Product?> addProductByBarcode(String scannedCode) async {
    final cleanCode = scannedCode.trim().toLowerCase();
    if (cleanCode.isEmpty) return null;

    if (_products.isEmpty) {
      await _loadProducts();
    }

    final matched = _products.where((p) {
      return (p.barcode != null && p.barcode!.trim().toLowerCase() == cleanCode) ||
          p.id.toString() == cleanCode;
    }).firstOrNull;

    if (!mounted) return matched;

    if (matched != null) {
      setState(() {
        _cart[matched.id] = (_cart[matched.id] ?? 0) + 1;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  '${matched.name} ditambahkan ke keranjang (+1)',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          backgroundColor: const Color(0xFF2E7D32),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
      return matched;
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.warning_amber_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Barcode "$scannedCode" tidak ditemukan di katalog POS'),
              ),
            ],
          ),
          backgroundColor: const Color(0xFFD32F2F),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 3),
        ),
      );
      return null;
    }
  }

  int get _cartTotal {
    int total = 0;
    _cart.forEach((productId, qty) {
      final p = _products.firstWhere(
        (item) => item.id == productId,
        orElse: () => Product(
          id: productId,
          name: '',
          category: 'Umum',
          price: 0,
          stock: 0,
          barcode: '',
        ),
      );
      final effectivePrice = (_selectedMember != null &&
              p.memberPrice != null &&
              p.memberPrice! > 0 &&
              p.memberPrice! < p.price)
          ? p.memberPrice!
          : p.price;
      total += effectivePrice * qty;
    });
    return total;
  }

  String _getProductName(dynamic productId) {
    if (productId == null) return 'Barang Toko';
    final p = _products.where((item) => item.id == productId).firstOrNull;
    return p?.name ?? 'Produk #$productId';
  }

  Map<String, dynamic>? _getOrderPayload() {
    if (_cart.isEmpty) {
      _showErrorSnackbar('Keranjang belanja kosong. Ketuk kartu produk untuk menambahkan.');
      return null;
    }

    final itemsPayload = _cart.entries.map((entry) {
      return {
        'productId': entry.key,
        'qty': entry.value,
      };
    }).toList();

    return {
      'amount': _cartTotal,
      'items': itemsPayload,
      'memberId': _selectedMember?.id,
    };
  }

  void _showErrorSnackbar(String message, {VoidCallback? onRetry}) {
    final cleanMsg = message.replaceFirst(RegExp(r'^Exception:\s*'), '');
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(cleanMsg),
        backgroundColor: Colors.red.shade700,
        behavior: SnackBarBehavior.floating,
        action: onRetry != null
            ? SnackBarAction(
                label: 'Coba Lagi',
                textColor: Colors.white,
                onPressed: onRetry,
              )
            : null,
      ),
    );
  }

  // -------------------------------------------------------------
  // PEMBAYARAN TUNAI (CASH)
  // -------------------------------------------------------------
  void _handleCashPayment() {
    final payload = _getOrderPayload();
    if (payload == null) return;

    CashPaymentBottomSheet.show(
      context,
      finalAmount: payload['amount'] as int,
      itemsPayload: payload['items'] as List<Map<String, dynamic>>?,
      memberId: payload['memberId'] as int?,
      onSuccess: _showSuccessReceiptDialog,
      onError: _showErrorSnackbar,
    );
  }

  // -------------------------------------------------------------
  // PEMBAYARAN QRIS
  // -------------------------------------------------------------
  Future<void> _handleGenerateQris() async {
    final payload = _getOrderPayload();
    if (payload == null) return;

    final finalAmount = payload['amount'] as int;
    final itemsPayload = payload['items'] as List<Map<String, dynamic>>?;
    final memberId = payload['memberId'] as int?;

    setState(() => _isGenerating = true);

    try {
      final response = await _posService.generateQris(
        amount: itemsPayload == null ? finalAmount : null,
        items: itemsPayload,
        memberId: memberId,
      );

      if (mounted) {
        setState(() => _isGenerating = false);
        _showQrisModal(response);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isGenerating = false);
        _showErrorSnackbar(
          'Gagal membuat QRIS: $e',
          onRetry: _handleGenerateQris,
        );
      }
    }
  }

  void _showQrisModal(QrisResponse qris) {
    QrisModalBottomSheet.show(
      context,
      qris: qris,
      onSuccess: _showSuccessReceiptDialog,
      onCancelled: () {
        _showErrorSnackbar('Transaksi QRIS berhasil dibatalkan.');
      },
    );
  }

  // -------------------------------------------------------------
  // MODAL SUKSES & STRUK PEMBAYARAN
  // -------------------------------------------------------------
  void _showSuccessReceiptDialog(Map<String, dynamic> data) async {
    // Salin data barang yang terjual dari keranjang
    final Map<int, int> soldItems = Map<int, int>.from(_cart);

    setState(() {
      // 1. Kurangi stok lokal secara instan (optimistic UI update 0 ms)
      if (soldItems.isNotEmpty) {
        _products = _products.map((p) {
          if (soldItems.containsKey(p.id)) {
            final qtySold = soldItems[p.id]!;
            final updatedStock = (p.stock - qtySold).clamp(0, 999999);
            return p.copyWith(stock: updatedStock);
          }
          return p;
        }).toList();
      }
      _cart.clear();
      _selectedMember = null;
    });

    // 2. Sinkronkan data aktual dari server database Laravel
    _loadProducts();

    // 3. Trigger callback ke parent agar tab lainnya (Produk, Dashboard, Penjualan) ikut ter-update
    widget.onSaleCompleted?.call();

    // 4. Tampilkan modal dialog struk pembayaran
    await PosReceiptDialog.show(
      context,
      data: data,
      getProductName: _getProductName,
    );

    // 5. Saat struk ditutup kasir, pastikan status katalog produk sinkron 100%
    if (mounted) {
      _loadProducts();
    }
  }

  // -------------------------------------------------------------
  // BOTTOM SHEET KERANJANG
  // -------------------------------------------------------------
  void _showCartDetailsBottomSheet() {
    PosCartBottomSheet.show(
      context,
      products: _products,
      cart: _cart,
      selectedMember: _selectedMember,
      onMemberChanged: (m) => setState(() => _selectedMember = m),
      onClearCart: () => setState(() => _cart.clear()),
      onIncrement: (p) => setState(() => _cart[p.id] = (_cart[p.id] ?? 0) + 1),
      onDecrement: (p) {
        setState(() {
          final current = _cart[p.id] ?? 0;
          if (current > 1) {
            _cart[p.id] = current - 1;
          } else {
            _cart.remove(p.id);
          }
        });
      },
      onCashPayment: _handleCashPayment,
      onQrisPayment: _handleGenerateQris,
    );
  }

  void _openAddMemberDialog() {
    MemberFormDialog.show(
      context,
      primaryColor: const Color(0xFFD32F2F),
      onSaved: () {},
      onMemberSaved: (newMember) {
        if (!mounted) return;
        setState(() => _selectedMember = newMember);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final total = _cartTotal;
    final totalItems = _cart.values.fold(0, (a, b) => a + b);

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        automaticallyImplyLeading: !widget.isEmbedded,
        backgroundColor: const Color(0xFFD32F2F),
        elevation: 0,
        foregroundColor: Colors.white,
        title: const AppTopBarTitle(roleName: 'Kasir'),
        actions: [
          if (_cart.isNotEmpty)
            IconButton(
              tooltip: 'Kosongkan Keranjang',
              icon: const Icon(Icons.delete_sweep_outlined),
              onPressed: () {
                setState(() => _cart.clear());
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Keranjang berhasil dikosongkan'),
                    duration: Duration(seconds: 1),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              },
            ),
          IconButton(
            tooltip: 'Tambah Member Baru',
            icon: const Icon(Icons.person_add_alt_1_rounded),
            onPressed: _openAddMemberDialog,
          ),
          IconButton(
            tooltip: 'Tutup Kasir / Closing Shift',
            icon: const Icon(Icons.storefront_rounded),
            onPressed: () => PosClosingSheet.show(context, onClosingSuccess: () => widget.onSaleCompleted?.call()),
          ),
          IconButton(
            tooltip: 'Keranjang Belanja',
            icon: Badge(
              isLabelVisible: _cart.isNotEmpty,
              backgroundColor: Colors.white,
              textColor: const Color(0xFFD32F2F),
              label: Text(
                '$totalItems',
                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 10),
              ),
              child: const Icon(Icons.shopping_cart_outlined),
            ),
            onPressed: _cart.isEmpty ? null : _showCartDetailsBottomSheet,
          ),
        ],
      ),
      body: PosProductCatalog(
        products: _products,
        isLoading: _isLoadingProducts,
        cart: _cart,
        onReload: _loadProducts,
        onAddToCart: (p) => setState(() => _cart[p.id] = (_cart[p.id] ?? 0) + 1),
        onIncrement: (p) => setState(() => _cart[p.id] = (_cart[p.id] ?? 0) + 1),
        onDecrement: (p) {
          setState(() {
            final current = _cart[p.id] ?? 0;
            if (current > 1) {
              _cart[p.id] = current - 1;
            } else {
              _cart.remove(p.id);
            }
          });
        },
      ),
      bottomNavigationBar: PosCheckoutBar(
        total: total,
        totalItems: totalItems,
        productCount: _cart.length,
        isBusy: _isGenerating,
        isProcessingCash: false,
        isGeneratingQris: _isGenerating,
        isEmbedded: widget.isEmbedded,
        onOpenCart: _showCartDetailsBottomSheet,
        onCashPayment: _handleCashPayment,
        onQrisPayment: _handleGenerateQris,
      ),
    );
  }
}
