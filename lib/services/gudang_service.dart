import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/config/api_config.dart';
import '../core/utils/db_task_runner.dart';
import '../models/product.dart';
import '../models/product_supplier_item.dart';
import '../models/stock_movement.dart';
import 'auth_service.dart';
import 'pos_service.dart';

class GudangService {
  static final GudangService _instance = GudangService._internal();
  factory GudangService() => _instance;
  GudangService._internal();

  final PosService _posService = PosService();

  String get syncBaseUrl => ApiConfig.syncUrl;

  String get gudangBaseUrl => ApiConfig.gudangUrl;

  // ── PRODUK (PRODUCT CRUD) ─────────────────────────────────────

  /// Mengambil daftar produk gudang dengan opsi pencarian & filter stok
  Future<List<Product>> getProducts({String? search, String? status}) async {
    try {
      final uri = Uri.parse('$gudangBaseUrl/products').replace(
        queryParameters: {
          if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
          if (status != null && status != 'ALL') 'status': status,
        },
      );

      final response = await http.get(uri).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        return await DbTaskRunner.decodeMapList<Product>(
          label: 'GudangService.getProducts',
          rawJson: response.body,
          fromJson: Product.fromJson,
        );
      }
      // Fallback ke PosService jika endpoint gudang belum sinkron
      return await _posService.getProducts(search: search);
    } catch (e) {
      debugPrint('GudangService getProducts error: $e');
      return _posService.getProducts(search: search);
    }
  }

  /// Menambahkan barang baru ke katalog gudang
  Future<Map<String, dynamic>> storeProduct(
    Product product, {
    int? userId,
    int? supplierId,
    String? imageBase64,
    String? imageUrl,
  }) async {
    try {
      final currentUserId = userId ?? AuthService().currentUser?.id ?? 1;
      final uri = Uri.parse('$gudangBaseUrl/products');

      final payload = <String, dynamic>{
        'name': product.name.trim(),
        'barcode': (product.barcode != null && product.barcode!.trim().isNotEmpty)
            ? product.barcode!.trim()
            : null,
        'category': product.category?.trim() ?? 'Umum',
        'price': product.price,
        if (product.memberPrice != null) 'member_price': product.memberPrice,
        'purchase_price': product.purchasePrice,
        'stock': product.stock,
        'minimum_stock': product.minimumStock,
        'user_id': currentUserId,
        'supplier_id': ?supplierId,
        if (imageUrl != null && imageUrl.isNotEmpty) 'image_url': imageUrl,
        if (imageBase64 != null && imageBase64.isNotEmpty) 'image_base64': imageBase64,
      };

      final encodedBody = await DbTaskRunner.prepareInsertPayload(
        label: 'GudangService.storeProduct',
        payload: payload,
      );

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: encodedBody,
      ).timeout(const Duration(seconds: 10));

      final data = json.decode(response.body);
      if (response.statusCode == 201 || response.statusCode == 200) {
        return {
          'success': true,
          'message': data['message'] ?? 'Produk berhasil ditambahkan',
          'product': data['data'] != null ? Product.fromJson(data['data']) : null,
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Gagal menambahkan produk',
        };
      }
    } catch (e) {
      debugPrint('GudangService storeProduct error: $e');
      return {
        'success': false,
        'message': 'Koneksi ke server bermasalah: $e',
      };
    }
  }

  /// Memperbarui data produk yang ada
  Future<Map<String, dynamic>> updateProduct(
    Product product, {
    int? userId,
    String? imageBase64,
    String? imageUrl,
    bool removeImage = false,
  }) async {
    try {
      final currentUserId = userId ?? AuthService().currentUser?.id ?? 1;
      final uri = Uri.parse('$gudangBaseUrl/products/${product.id}');

      final payload = <String, dynamic>{
        'name': product.name.trim(),
        'barcode': (product.barcode != null && product.barcode!.trim().isNotEmpty)
            ? product.barcode!.trim()
            : null,
        'category': product.category?.trim() ?? 'Umum',
        'price': product.price,
        if (product.memberPrice != null) 'member_price': product.memberPrice,
        'purchase_price': product.purchasePrice,
        'stock': product.stock,
        'minimum_stock': product.minimumStock,
        'user_id': currentUserId,
        if (imageUrl != null && imageUrl.isNotEmpty) 'image_url': imageUrl,
        if (imageBase64 != null && imageBase64.isNotEmpty) 'image_base64': imageBase64,
        if (removeImage) 'remove_image': true,
      };

      final encodedBody = await DbTaskRunner.prepareUpdatePayload(
        label: 'GudangService.updateProduct',
        payload: payload,
      );

      final response = await http.put(
        uri,
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: encodedBody,
      ).timeout(const Duration(seconds: 10));

      final data = json.decode(response.body);
      if (response.statusCode == 200) {
        return {
          'success': true,
          'message': data['message'] ?? 'Data produk berhasil diperbarui',
          'product': data['data'] != null ? Product.fromJson(data['data']) : null,
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Gagal memperbarui produk',
        };
      }
    } catch (e) {
      debugPrint('GudangService updateProduct error: $e');
      return {
        'success': false,
        'message': 'Koneksi ke server bermasalah: $e',
      };
    }
  }

  /// Menghapus produk dari katalog gudang secara aman
  Future<Map<String, dynamic>> deleteProduct(int productId, {int? userId}) async {
    try {
      final currentUserId = userId ?? AuthService().currentUser?.id ?? 1;
      final uri = Uri.parse('$gudangBaseUrl/products/$productId');

      final encodedBody = await DbTaskRunner.prepareDeletePayload(
        label: 'GudangService.deleteProduct',
        payload: {'user_id': currentUserId},
      );

      final response = await http.delete(
        uri,
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: encodedBody,
      ).timeout(const Duration(seconds: 8));

      final data = json.decode(response.body);
      if (response.statusCode == 200) {
        return {
          'success': true,
          'message': data['message'] ?? 'Produk berhasil dihapus',
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Gagal menghapus produk',
        };
      }
    } catch (e) {
      debugPrint('GudangService deleteProduct error: $e');
      return {
        'success': false,
        'message': 'Koneksi ke server bermasalah: $e',
      };
    }
  }

  // ── MUTASI & STOK ─────────────────────────────────────────────

  /// Mengambil riwayat mutasi / pergerakan stok
  Future<List<StockMovement>> getStockMovements() async {
    try {
      final uri = Uri.parse('$syncBaseUrl/stock-movements');
      final response = await http.get(uri).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final rawResp = response.body;
        return await DbTaskRunner.runSelect<List<StockMovement>>(
          label: 'GudangService.getStockMovements',
          computation: () {
            final dynamic data = json.decode(rawResp);
            if (data is List) {
              final movements = data.map((item) => StockMovement.fromJson(item)).toList();
              movements.sort((a, b) => (b.createdAtEpochMs ?? 0).compareTo(a.createdAtEpochMs ?? 0));
              return movements;
            }
            return <StockMovement>[];
          },
        );
      }
      return [];
    } catch (e) {
      debugPrint('GudangService getStockMovements error: $e');
      return [];
    }
  }

  Map<String, dynamic> _tryDecodeMap(String body) {
    try {
      final decoded = json.decode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      if (decoded is Map) return Map<String, dynamic>.from(decoded);
    } catch (_) {}
    return {};
  }

  /// Mencatat barang masuk (Stock In / Pasokan) dan menambah stok produk
  Future<Map<String, dynamic>> recordStockIn({
    required Product product,
    required int quantity,
    int? supplierId,
    String? referenceNo,
    String? note,
  }) async {
    try {
      final currentUserId = AuthService().currentUser?.id ?? 1;
      final uri = Uri.parse('$gudangBaseUrl/products/${product.id}/stock-in');
      final payload = <String, dynamic>{
        'quantity': quantity,
        'supplier_id': ?supplierId,
        if (referenceNo != null && referenceNo.trim().isNotEmpty) 'reference_no': referenceNo.trim(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        'user_id': currentUserId,
      };

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: json.encode(payload),
      ).timeout(const Duration(seconds: 12));

      final data = _tryDecodeMap(response.body);
      if ((response.statusCode == 200 || response.statusCode == 201) && data['success'] == true) {
        return {
          'success': true,
          'message': data['message'] ?? 'Stok masuk berhasil dicatat',
          'product': data['data'] != null ? Product.fromJson(data['data']) : null,
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Gagal mencatat stok masuk (HTTP ${response.statusCode})',
        };
      }
    } catch (e) {
      debugPrint('GudangService recordStockIn error: $e');
      return {
        'success': false,
        'message': 'Koneksi ke server bermasalah. Periksa jaringan Anda.',
      };
    }
  }

  /// Mencatat stok masuk masal (Batch Stock In) - 1 surat jalan untuk banyak produk sekaligus
  Future<Map<String, dynamic>> batchStockIn({
    int? supplierId,
    String? referenceNo,
    String? note,
    required List<Map<String, dynamic>> items,
  }) async {
    try {
      final currentUserId = AuthService().currentUser?.id ?? 1;
      final uri = Uri.parse('$gudangBaseUrl/products/batch-stock-in');
      final payload = <String, dynamic>{
        'supplier_id': ?supplierId,
        if (referenceNo != null && referenceNo.trim().isNotEmpty) 'reference_no': referenceNo.trim(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        'user_id': currentUserId,
        'items': items,
      };

      final encodedBody = await DbTaskRunner.prepareInsertPayload(
        label: 'GudangService.batchStockIn',
        payload: payload,
      );

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: encodedBody,
      ).timeout(const Duration(seconds: 15));

      final data = _tryDecodeMap(response.body);
      if ((response.statusCode == 200 || response.statusCode == 201) && data['success'] == true) {
        return {
          'success': true,
          'message': data['message'] ?? 'Stok masuk masal berhasil disimpan',
          'total_items': data['total_items'] ?? items.length,
          'total_units': data['total_units'] ?? 0,
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Gagal menyimpan stok masuk masal (HTTP ${response.statusCode})',
        };
      }
    } catch (e) {
      debugPrint('GudangService batchStockIn error: $e');
      return {
        'success': false,
        'message': 'Koneksi ke server bermasalah. Periksa jaringan Anda.',
      };
    }
  }

  /// Mencatat barang keluar / retur masal (Batch Stock Out) dengan validasi ketat supplier & stok fisik
  Future<Map<String, dynamic>> batchStockOut({
    int? supplierId,
    String? referenceNo,
    required String note,
    required List<Map<String, dynamic>> items,
  }) async {
    try {
      final currentUserId = AuthService().currentUser?.id ?? 1;
      final uri = Uri.parse('$gudangBaseUrl/products/batch-stock-out');
      final payload = <String, dynamic>{
        'supplier_id': ?supplierId,
        if (referenceNo != null && referenceNo.trim().isNotEmpty) 'reference_no': referenceNo.trim(),
        'note': note.trim(),
        'user_id': currentUserId,
        'items': items,
      };

      final encodedBody = await DbTaskRunner.prepareInsertPayload(
        label: 'GudangService.batchStockOut',
        payload: payload,
      );

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: encodedBody,
      ).timeout(const Duration(seconds: 15));

      final data = _tryDecodeMap(response.body);
      if ((response.statusCode == 200 || response.statusCode == 201) && data['success'] == true) {
        return {
          'success': true,
          'message': data['message'] ?? 'Pengeluaran / retur masal berhasil disimpan',
          'total_items': data['total_items'] ?? items.length,
          'total_units': data['total_units'] ?? 0,
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Gagal menyimpan retur masal (HTTP ${response.statusCode})',
        };
      }
    } catch (e) {
      debugPrint('GudangService batchStockOut error: $e');
      return {
        'success': false,
        'message': 'Koneksi ke server bermasalah. Periksa jaringan Anda.',
      };
    }
  }

  /// Cek batas retur per produk terhadap 1 supplier secara batch dalam 1 request
  Future<Map<int, Map<String, dynamic>>> getBatchSupplierLimits({
    required int supplierId,
    required List<int> productIds,
  }) async {
    if (productIds.isEmpty) return {};
    try {
      final uri = Uri.parse('$gudangBaseUrl/products/batch-suppliers');
      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: json.encode({
          'supplier_id': supplierId,
          'product_ids': productIds,
        }),
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final decoded = _tryDecodeMap(response.body);
        if (decoded['success'] == true && decoded['data'] is Map) {
          final rawMap = decoded['data'] as Map;
          final result = <int, Map<String, dynamic>>{};
          rawMap.forEach((key, value) {
            final pid = int.tryParse(key.toString());
            if (pid != null && value is Map) {
              result[pid] = Map<String, dynamic>.from(value);
            }
          });
          return result;
        }
      }
      return {};
    } catch (e) {
      debugPrint('GudangService getBatchSupplierLimits error: $e');
      return {};
    }
  }

  /// Mencatat barang keluar / retur (Stock Out) dan mengurangi stok produk
  Future<Map<String, dynamic>> recordStockOut({
    required Product product,
    required int quantity,
    int? supplierId,
    String? referenceNo,
    required String note,
  }) async {
    try {
      final currentUserId = AuthService().currentUser?.id ?? 1;
      final uri = Uri.parse('$gudangBaseUrl/products/${product.id}/stock-out');
      final payload = <String, dynamic>{
        'quantity': quantity,
        'supplier_id': ?supplierId,
        if (referenceNo != null && referenceNo.trim().isNotEmpty) 'reference_no': referenceNo.trim(),
        'note': note.trim(),
        'user_id': currentUserId,
      };

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: json.encode(payload),
      ).timeout(const Duration(seconds: 12));

      final data = _tryDecodeMap(response.body);
      if ((response.statusCode == 200 || response.statusCode == 201) && data['success'] == true) {
        return {
          'success': true,
          'message': data['message'] ?? 'Barang keluar berhasil dicatat',
          'product': data['data'] != null ? Product.fromJson(data['data']) : null,
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Gagal mencatat barang keluar (HTTP ${response.statusCode})',
        };
      }
    } catch (e) {
      debugPrint('GudangService recordStockOut error: $e');
      return {
        'success': false,
        'message': 'Koneksi ke server bermasalah. Periksa jaringan Anda.',
      };
    }
  }

  /// Mengambil riwayat rekanan supplier yang pernah mengsuplai produk ini beserta sisa pasokannya
  Future<List<ProductSupplierItem>> getProductSuppliers(int productId) async {
    try {
      final uri = Uri.parse('$gudangBaseUrl/products/$productId/suppliers');
      final response = await http.get(
        uri,
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final dynamic decoded = json.decode(response.body);
        final dynamic dataList = decoded is Map && decoded['data'] != null ? decoded['data'] : decoded;
        if (dataList is List) {
          return dataList.map((item) => ProductSupplierItem.fromJson(item)).toList();
        }
      }
      return [];
    } catch (e) {
      debugPrint('GudangService getProductSuppliers error: $e');
      return [];
    }
  }

  /// Melakukan penyesuaian stok fisik (Stock Opname)
  Future<Map<String, dynamic>> adjustStock({
    required Product product,
    required int newStock,
    String? note,
  }) async {
    try {
      final currentUserId = AuthService().currentUser?.id ?? 1;
      final uri = Uri.parse('$gudangBaseUrl/products/${product.id}/stock-adjust');
      final payload = <String, dynamic>{
        'new_stock': newStock,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
        'user_id': currentUserId,
      };

      final encodedBody = await DbTaskRunner.prepareUpdatePayload(
        label: 'GudangService.adjustStock',
        payload: payload,
      );

      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: encodedBody,
      ).timeout(const Duration(seconds: 10));

      final data = json.decode(response.body);
      if (response.statusCode == 200 || response.statusCode == 201) {
        return {
          'success': true,
          'message': data['message'] ?? 'Penyesuaian stok berhasil disimpan',
          'product': data['data'] != null ? Product.fromJson(data['data']) : null,
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Gagal menyesuaikan stok',
        };
      }
    } catch (e) {
      debugPrint('GudangService adjustStock error: $e');
      return {
        'success': false,
        'message': 'Koneksi ke server bermasalah: $e',
      };
    }
  }

  /// Mengambil daftar kategori produk
  Future<List<Map<String, dynamic>>> getCategories() async {
    try {
      final uri = Uri.parse('$gudangBaseUrl/categories');
      final response = await http.get(uri).timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        final dynamic data = json.decode(response.body);
        if (data is Map && data['data'] is List) {
          return List<Map<String, dynamic>>.from(data['data']);
        } else if (data is List) {
          return data.map((item) => Map<String, dynamic>.from(item)).toList();
        }
      }

      // Fallback
      final fallbackUri = Uri.parse('$syncBaseUrl/categories');
      final fallbackRes = await http.get(fallbackUri).timeout(const Duration(seconds: 6));
      if (fallbackRes.statusCode == 200) {
        final dynamic data = json.decode(fallbackRes.body);
        if (data is List) {
          return data.map((item) => Map<String, dynamic>.from(item)).toList();
        }
      }
      return [];
    } catch (e) {
      debugPrint('GudangService getCategories error: $e');
      return [];
    }
  }

  /// Menambahkan kategori baru
  Future<Map<String, dynamic>> createCategory(String name) async {
    try {
      final uri = Uri.parse('$gudangBaseUrl/categories');
      final response = await http.post(
        uri,
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: json.encode({'name': name.trim()}),
      ).timeout(const Duration(seconds: 8));

      final data = json.decode(response.body);
      return {
        'success': response.statusCode == 201 || response.statusCode == 200,
        'message': data['message'] ?? 'Kategori berhasil disimpan',
        'data': data['data'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Gagal menambahkan kategori: $e'};
    }
  }

  /// Memperbarui nama kategori
  Future<Map<String, dynamic>> updateCategory(int id, String name) async {
    try {
      final uri = Uri.parse('$gudangBaseUrl/categories/$id');
      final response = await http.put(
        uri,
        headers: {'Content-Type': 'application/json', 'Accept': 'application/json'},
        body: json.encode({'name': name.trim()}),
      ).timeout(const Duration(seconds: 8));

      final data = json.decode(response.body);
      return {
        'success': response.statusCode == 200,
        'message': data['message'] ?? 'Kategori berhasil diperbarui',
        'data': data['data'],
      };
    } catch (e) {
      return {'success': false, 'message': 'Gagal memperbarui kategori: $e'};
    }
  }

  /// Menghapus kategori
  Future<Map<String, dynamic>> deleteCategory(int id) async {
    try {
      final uri = Uri.parse('$gudangBaseUrl/categories/$id');
      final response = await http.delete(
        uri,
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 8));

      final data = json.decode(response.body);
      return {
        'success': response.statusCode == 200,
        'message': data['message'] ?? 'Kategori berhasil dihapus',
      };
    } catch (e) {
      return {'success': false, 'message': 'Gagal menghapus kategori: $e'};
    }
  }

  /// Menghitung ringkasan inventaris untuk dashboard secara efisien
  Future<Map<String, dynamic>> getInventoryStats() async {
    try {
      final uri = Uri.parse('$gudangBaseUrl/dashboard');
      final response = await http.get(uri).timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final jsonResp = json.decode(response.body);
        if (jsonResp['success'] == true && jsonResp['data'] != null) {
          final data = jsonResp['data'];
          final recentRaw = data['recentMovements'] as List? ?? [];
          final restockRaw = data['restockAlerts'] as List? ?? [];
          return {
            'totalProducts': data['totalProducts'] ?? 0,
            'lowStockCount': data['lowStockCount'] ?? 0,
            'outOfStockCount': data['outOfStockCount'] ?? 0,
            'totalValuation': data['totalValuation'] ?? 0,
            'todayMovements': data['todayMovements'] ?? 0,
            'recentMovements': recentRaw.map((e) => StockMovement.fromJson(e)).toList(),
            'restockAlerts': restockRaw.map((e) => Product.fromJson(e)).toList(),
          };
        }
      }

      return await _fallbackInventoryStats();
    } catch (e) {
      debugPrint('GudangService getInventoryStats error (falling back): $e');
      return await _fallbackInventoryStats();
    }
  }

  Future<Map<String, dynamic>> _fallbackInventoryStats() async {
    try {
      final productsFuture = _posService.getProducts();
      final movementsFuture = getStockMovements();
      final results = await Future.wait([productsFuture, movementsFuture]);

      final products = results[0] as List<Product>;
      final movements = results[1] as List<StockMovement>;

      int lowStockCount = 0;
      int outOfStockCount = 0;
      int totalValuation = 0;

      final restockAlerts = <Product>[];

      for (final p in products) {
        if (p.isOutOfStock) {
          outOfStockCount++;
          restockAlerts.add(p);
        } else if (p.stock <= p.minimumStock) {
          lowStockCount++;
          restockAlerts.add(p);
        }
        totalValuation += (p.stock * p.price);
      }

      // Urutkan peringatan restock berdasarkan defisit stok terbesar
      restockAlerts.sort((a, b) => (b.minimumStock - b.stock).compareTo(a.minimumStock - a.stock));

      final now = DateTime.now();
      final startOfDayMs = DateTime(now.year, now.month, now.day).millisecondsSinceEpoch;
      final todayMovements = movements.where((m) => (m.createdAtEpochMs ?? 0) >= startOfDayMs).length;

      return {
        'totalProducts': products.length,
        'lowStockCount': lowStockCount,
        'outOfStockCount': outOfStockCount,
        'totalValuation': totalValuation,
        'todayMovements': todayMovements,
        'recentMovements': movements.take(5).toList(),
        'restockAlerts': restockAlerts.take(5).toList(),
      };
    } catch (e) {
      debugPrint('GudangService _fallbackInventoryStats error: $e');
      return {
        'totalProducts': 0,
        'lowStockCount': 0,
        'outOfStockCount': 0,
        'totalValuation': 0,
        'todayMovements': 0,
        'recentMovements': <StockMovement>[],
        'restockAlerts': <Product>[],
      };
    }
  }
}
