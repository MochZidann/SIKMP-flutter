import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/config/api_config.dart';
import '../models/owner_models.dart';

class OwnerService {
  static final OwnerService _instance = OwnerService._internal();
  factory OwnerService() => _instance;
  OwnerService._internal();

  /// Mengambil URL basis untuk modul Owner dari konfigurasi pusat ApiConfig
  String get ownerBaseUrl => ApiConfig.ownerUrl;

  /// 1. Mengambil data ringkasan eksekutif Dashboard
  Future<OwnerDashboardData?> getDashboard() async {
    try {
      final uri = Uri.parse('$ownerBaseUrl/dashboard');
      final response = await http.get(uri).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        if (data['success'] == true && data['data'] is Map<String, dynamic>) {
          return OwnerDashboardData.fromJson(data['data']);
        }
      }
      return null;
    } catch (e) {
      debugPrint('OwnerService getDashboard error: $e');
      return null;
    }
  }

  /// 2. Mengambil laporan penjualan terfilter (today, 7d, 30d, month, all atau rentang tanggal custom)
  Future<OwnerSalesData?> getSalesReport({
    String filter = 'today',
    String? startDate,
    String? endDate,
    String? search,
  }) async {
    try {
      final params = <String, String>{'filter': filter};
      if (startDate != null && startDate.isNotEmpty) {
        params['start_date'] = startDate;
      }
      if (endDate != null && endDate.isNotEmpty) {
        params['end_date'] = endDate;
      }
      if (search != null && search.trim().isNotEmpty) {
        params['search'] = search.trim();
      }
      final uri = Uri.parse('$ownerBaseUrl/sales').replace(queryParameters: params);
      final response = await http.get(uri).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        if (data['success'] == true && data['data'] is Map<String, dynamic>) {
          return OwnerSalesData.fromJson(data['data']);
        }
      }
      return null;
    } catch (e) {
      debugPrint('OwnerService getSalesReport error: $e');
      return null;
    }
  }

  /// URL WebView cetak / ekspor PDF laporan penjualan Owner
  String getSalesPrintUrl({
    String filter = 'today',
    String? startDate,
    String? endDate,
    String? search,
  }) {
    final params = <String, String>{'filter': filter};
    if (startDate != null && startDate.isNotEmpty) {
      params['start_date'] = startDate;
    }
    if (endDate != null && endDate.isNotEmpty) {
      params['end_date'] = endDate;
    }
    if (search != null && search.trim().isNotEmpty) {
      params['search'] = search.trim();
    }
    return Uri.parse('$ownerBaseUrl/sales/print-webview')
        .replace(queryParameters: params)
        .toString();
  }

  /// 3. Mengambil laporan kesehatan stok & valuasi aset
  Future<OwnerInventoryData?> getInventoryHealth() async {
    try {
      final uri = Uri.parse('$ownerBaseUrl/inventory-health');
      final response = await http.get(uri).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        if (data['success'] == true && data['data'] is Map<String, dynamic>) {
          return OwnerInventoryData.fromJson(data['data']);
        }
      }
      return null;
    } catch (e) {
      debugPrint('OwnerService getInventoryHealth error: $e');
      return null;
    }
  }
}
