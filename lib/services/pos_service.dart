import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/config/api_config.dart';
import '../core/utils/aes_helper.dart';
import '../core/utils/db_task_runner.dart';
import '../models/product.dart';
import '../models/qris_response.dart';
import '../models/sale_record.dart';
import 'auth_service.dart';

class PosService {
  // Singleton pattern
  static final PosService _instance = PosService._internal();
  factory PosService() => _instance;
  PosService._internal();

  /// Endpoint POS merujuk langsung ke konfigurasi pusat ApiConfig
  static String get baseUrl => ApiConfig.posUrl;

  /// Delegasi inisialisasi ke konfigurasi pusat ApiConfig
  static Future<void> initBaseUrl() async => ApiConfig.init();

  /// Delegasi penyimpanan IP server ke ApiConfig
  static Future<void> saveBaseUrl(String newUrl) async {
    var clean = newUrl.trim();
    if (clean.endsWith('/api/pos')) {
      clean = clean.substring(0, clean.length - 8);
    } else if (clean.endsWith('/api')) {
      clean = clean.substring(0, clean.length - 4);
    }
    await ApiConfig.setServerIp(clean);
  }

  /// Ambil daftar produk aktif dari database
  Future<List<Product>> getProducts({String? search}) async {
    try {
      final uri = Uri.parse('$baseUrl/products').replace(
        queryParameters: search != null && search.isNotEmpty ? {'search': search} : null,
      );
      final response = await http.get(uri).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        return await DbTaskRunner.decodeMapList<Product>(
          label: 'PosService.getProducts',
          rawJson: response.body,
          fromJson: Product.fromJson,
        );
      } else {
        debugPrint('PosService.getProducts HTTP ${response.statusCode} -> ${response.body}');
      }
      return [];
    } catch (e) {
      debugPrint('Error getProducts: $e');
      return [];
    }
  }

  /// Ambil riwayat penjualan dan statistik hari ini
  Future<Map<String, dynamic>> getSales({int? cashierId, String? date}) async {
    try {
      final queryParams = <String, String>{};
      if (cashierId != null) queryParams['cashierId'] = cashierId.toString();
      if (date != null && date.isNotEmpty) queryParams['date'] = date;

      final uri = Uri.parse('$baseUrl/sales').replace(
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      );
      final response = await http
          .get(uri, headers: AesHelper.transportHeaders)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final rawResp = response.body;
        return await DbTaskRunner.runSelect<Map<String, dynamic>>(
          label: 'PosService.getSales',
          computation: () {
            final data = json.decode(rawResp);
            if (data['success'] == true) {
              final List salesList = data['data'] as List? ?? [];
              final sales = salesList.map((item) {
                final decrypted = AesHelper.decryptMapFields(
                  Map<String, dynamic>.from(item as Map),
                  ['customer_phone'],
                );
                return SaleRecord.fromJson(decrypted);
              }).toList();
              return {
                'stats': data['stats'] as Map<String, dynamic>? ?? {},
                'sales': sales,
              };
            }
            return {'stats': {}, 'sales': <SaleRecord>[]};
          },
        );
      }
      return {'stats': {}, 'sales': <SaleRecord>[]};
    } catch (e) {
      debugPrint('Error getSales: $e');
      return {'stats': {}, 'sales': <SaleRecord>[]};
    }
  }

  /// Checkout pembayaran Tunai (Cash)
  Future<Map<String, dynamic>> checkoutTunai({
    List<Map<String, dynamic>>? items,
    int? amount,
    int? amountPaid,
    int? cashierId,
    String? promoCode,
    int? memberId,
    bool redeemPoints = false,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/checkout');
      final body = <String, dynamic>{
        'cashierId': cashierId ?? AuthService().currentUser?.id ?? 1,
      };

      if (items != null && items.isNotEmpty) {
        body['items'] = items;
        if (promoCode != null) body['promoCode'] = promoCode;
      } else if (amount != null) {
        body['amount'] = amount;
      }
      if (amountPaid != null) body['amountPaid'] = amountPaid;
      if (memberId != null) body['member_id'] = memberId;
      if (redeemPoints) body['redeem_points'] = true;

      final encodedBody = await DbTaskRunner.prepareInsertPayload(
        label: 'PosService.checkoutTunai',
        payload: body,
      );

      final response = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          ...AesHelper.transportHeaders,
        },
        body: encodedBody,
      ).timeout(const Duration(seconds: 15));

      final rawResp = response.body;
      final data = await DbTaskRunner.runSelect<Map<String, dynamic>>(
        label: 'PosService.checkoutTunai.parse',
        computation: () {
          final decoded = Map<String, dynamic>.from(json.decode(rawResp) as Map);
          if (decoded['data'] is Map && (decoded['data'] as Map)['sale'] is Map) {
            final inner = Map<String, dynamic>.from(decoded['data'] as Map);
            inner['sale'] = AesHelper.decryptMapFields(
              Map<String, dynamic>.from(inner['sale'] as Map),
              ['customer_phone'],
            );
            decoded['data'] = inner;
          }
          return decoded;
        },
      );
      if (response.statusCode == 200 && data['success'] == true) {
        return Map<String, dynamic>.from(data['data'] as Map? ?? {});
      } else {
        throw Exception(data['message'] ?? 'Gagal memproses transaksi tunai.');
      }
    } catch (e) {
      debugPrint('Error checkoutTunai: $e');
      rethrow;
    }
  }

  /// Request Generate Dynamic QRIS ke Laravel Midtrans API
  Future<QrisResponse> generateQris({
    List<Map<String, dynamic>>? items,
    int? amount,
    String? promoCode,
    int? cashierId,
    int? memberId,
    bool redeemPoints = false,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/qris/generate');
      final body = <String, dynamic>{
        'cashierId': cashierId ?? AuthService().currentUser?.id ?? 1,
      };

      if (items != null && items.isNotEmpty) {
        body['items'] = items;
        if (promoCode != null && promoCode.isNotEmpty) {
          body['promoCode'] = promoCode;
        }
      } else if (amount != null && amount > 0) {
        body['amount'] = amount;
      } else {
        throw Exception('Nominal atau daftar barang harus diisi.');
      }
      if (memberId != null) body['member_id'] = memberId;
      if (redeemPoints) body['redeem_points'] = true;

      final encodedBody = await DbTaskRunner.prepareInsertPayload(
        label: 'PosService.generateQris',
        payload: body,
      );

      final response = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: encodedBody,
      ).timeout(const Duration(seconds: 15));

      Map<String, dynamic>? data;
      try {
        data = json.decode(response.body) as Map<String, dynamic>?;
      } catch (_) {
        data = null;
      }

      if (response.statusCode == 200 && data != null && data['success'] == true) {
        return QrisResponse.fromJson(data);
      } else {
        final errorMsg = data?['message'] ?? 'Gagal membuat QRIS (Status ${response.statusCode})';
        throw Exception(errorMsg);
      }
    } catch (e) {
      debugPrint('Error generateQris: $e');
      rethrow;
    }
  }

  /// Polling status pembayaran QRIS ke Laravel
  Future<QrisStatusResult> checkQrisStatus(String orderId) async {
    try {
      final uri = Uri.parse('$baseUrl/qris/check-status/$orderId');
      final response = await http.get(
        uri,
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 8));

      final data = json.decode(response.body);
      return QrisStatusResult.fromJson(data);
    } catch (e) {
      debugPrint('Error checkQrisStatus: $e');
      return QrisStatusResult(
        status: 'error',
        paid: false,
        message: 'Koneksi terputus saat cek status.',
      );
    }
  }

  /// Batalkan transaksi QRIS di Midtrans
  Future<bool> cancelQris(String orderId) async {
    try {
      final uri = Uri.parse('$baseUrl/qris/cancel/$orderId');
      final response = await http.post(
        uri,
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 8));

      final data = json.decode(response.body);
      return data['success'] == true;
    } catch (e) {
      debugPrint('Error cancelQris: $e');
      return false;
    }
  }

  /// Simulasi Bayar Cepat (Sandbox) langsung dari HP
  Future<QrisStatusResult> simulatePayment(String orderId) async {
    try {
      final uri = Uri.parse('$baseUrl/qris/simulate/$orderId');
      final response = await http.post(
        uri,
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 15));

      final data = json.decode(response.body);
      return QrisStatusResult(
        status: data['status'] ?? (data['success'] == true ? 'settlement' : 'failed'),
        paid: data['paid'] == true || data['success'] == true,
        message: data['message'] ?? '',
        data: data['data'] is Map<String, dynamic> ? data['data'] : null,
      );
    } catch (e) {
      debugPrint('Error simulatePayment: $e');
      return QrisStatusResult(
        status: 'error',
        paid: false,
        message: 'Gagal simulasi: $e',
      );
    }
  }

  /// Ambil ringkasan performa penjualan kasir untuk persiapan Tutup Kasir
  Future<Map<String, dynamic>?> getClosingSummary({int? cashierId}) async {
    try {
      final queryParams = <String, String>{};
      if (cashierId != null) queryParams['cashierId'] = cashierId.toString();

      final uri = Uri.parse('$baseUrl/closing-summary').replace(
        queryParameters: queryParams.isNotEmpty ? queryParams : null,
      );
      final response = await http.get(
        uri,
        headers: {'Accept': 'application/json'},
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['success'] == true && data['data'] is Map<String, dynamic>) {
          return data['data'];
        }
      }
      return null;
    } catch (e) {
      debugPrint('Error getClosingSummary: $e');
      return null;
    }
  }

  /// Eksekusi Tutup Kasir (Closing Shift)
  Future<Map<String, dynamic>?> closeShift({
    int? cashierId,
    int actualCash = 0,
    String notes = '',
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/close-shift');
      final bodyMap = <String, dynamic>{
        'actualCash': actualCash,
        'notes': notes,
      };
      if (cashierId != null) {
        bodyMap['cashierId'] = cashierId;
      }

      final response = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
        },
        body: json.encode(bodyMap),
      ).timeout(const Duration(seconds: 12));

      final data = json.decode(response.body);
      if (response.statusCode == 200 && data['success'] == true) {
        return data;
      }
      return null;
    } catch (e) {
      debugPrint('Error closeShift: $e');
      return null;
    }
  }
}
