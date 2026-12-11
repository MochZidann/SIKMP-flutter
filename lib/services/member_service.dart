import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/config/api_config.dart';
import '../core/utils/aes_helper.dart';
import '../core/utils/db_task_runner.dart';
import '../models/member.dart';
import 'auth_service.dart';

class MemberService {
  static final MemberService _instance = MemberService._internal();
  factory MemberService() => _instance;
  MemberService._internal();

  String get baseUrl => ApiConfig.membersUrl;

  /// Mengambil daftar seluruh anggota koperasi (mendukung filter pencarian nama/telepon/alamat)
  Future<List<Member>> getMembers({String? search}) async {
    try {
      final uri = Uri.parse(baseUrl).replace(queryParameters: {
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      });

      final response = await http
          .get(uri, headers: AesHelper.transportHeaders)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        return await DbTaskRunner.decodeMapList<Member>(
          label: 'MemberService.getMembers',
          rawJson: response.body,
          fromJson: Member.fromJson,
          decryptFields: const ['phone', 'address'],
        );
      }
      return [];
    } catch (e) {
      debugPrint('MemberService getMembers error: $e');
      return [];
    }
  }

  /// Menambahkan anggota baru (tanpa input nomor anggota / status, otomatis dibuatkan sistem)
  Future<Map<String, dynamic>> createMember({
    required String name,
    String? phone,
    String? address,
    int points = 0,
    int? userId,
  }) async {
    try {
      final uri = Uri.parse(baseUrl);
      final actorId = userId ?? AuthService().currentUser?.id;
      final rawBody = <String, dynamic>{
        'name': name.trim(),
        if (phone != null && phone.trim().isNotEmpty) 'phone': phone.trim(),
        if (address != null && address.trim().isNotEmpty) 'address': address.trim(),
        'points': points,
        'user_id': ?actorId,
      };
      final encodedBody = await DbTaskRunner.prepareInsertPayload(
        label: 'MemberService.createMember',
        payload: rawBody,
        encryptFields: const ['phone', 'address'],
      );

      final response = await http.post(
        uri,
        headers: {
          'Content-Type': 'application/json',
          'Accept': 'application/json',
          ...AesHelper.transportHeaders,
        },
        body: encodedBody,
      ).timeout(const Duration(seconds: 10));

      final rawResp = response.body;
      final parsed = await DbTaskRunner.runSelect<Map<String, dynamic>>(
        label: 'MemberService.createMember.parse',
        computation: () {
          final data = json.decode(rawResp) as Map<String, dynamic>;
          Member? member;
          if (data['data'] != null) {
            final decrypted = AesHelper.decryptMapFields(
              Map<String, dynamic>.from(data['data'] as Map),
              ['phone', 'address'],
            );
            member = Member.fromJson(decrypted);
          }
          return {'message': data['message'], 'member': member};
        },
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        return {
          'success': true,
          'message': parsed['message'] ?? 'Anggota berhasil ditambahkan',
          'member': parsed['member'],
        };
      } else {
        return {
          'success': false,
          'message': parsed['message'] ?? 'Gagal menambahkan anggota',
        };
      }
    } catch (e) {
      debugPrint('MemberService createMember error: $e');
      return {
        'success': false,
        'message': 'Gagal terhubung ke server: $e',
      };
    }
  }

  /// Memperbarui data profil dan poin anggota
  Future<Map<String, dynamic>> updateMember(
    int id, {
    required String name,
    String? phone,
    String? address,
    int? points,
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/$id');
      final Map<String, dynamic> rawBody = {
        'name': name.trim(),
      };
      if (phone != null) rawBody['phone'] = phone.trim();
      if (address != null) rawBody['address'] = address.trim();
      if (points != null) rawBody['points'] = points;
      final encodedBody = await DbTaskRunner.prepareUpdatePayload(
        label: 'MemberService.updateMember',
        payload: rawBody,
        encryptFields: const ['phone', 'address'],
      );

      final response = await http.put(
        uri,
        headers: {
          'Content-Type': 'application/json',
          ...AesHelper.transportHeaders,
        },
        body: encodedBody,
      ).timeout(const Duration(seconds: 10));

      final rawResp = response.body;
      final parsed = await DbTaskRunner.runSelect<Map<String, dynamic>>(
        label: 'MemberService.updateMember.parse',
        computation: () {
          final data = json.decode(rawResp) as Map<String, dynamic>;
          Member? member;
          if (data['data'] != null) {
            final decrypted = AesHelper.decryptMapFields(
              Map<String, dynamic>.from(data['data'] as Map),
              ['phone', 'address'],
            );
            member = Member.fromJson(decrypted);
          }
          return {'message': data['message'], 'member': member};
        },
      );
      if (response.statusCode == 200) {
        return {
          'success': true,
          'message': parsed['message'] ?? 'Data anggota berhasil diperbarui',
          'member': parsed['member'],
        };
      } else {
        return {
          'success': false,
          'message': parsed['message'] ?? 'Gagal memperbarui data anggota',
        };
      }
    } catch (e) {
      debugPrint('MemberService updateMember error: $e');
      return {
        'success': false,
        'message': 'Gagal terhubung ke server: $e',
      };
    }
  }

  /// Mengambil detail lengkap anggota termasuk ringkasan poin, kelompok kedaluwarsa, dan riwayat transaksi
  Future<Map<String, dynamic>?> getMemberDetail(int id) async {
    try {
      final uri = Uri.parse('$baseUrl/$id');
      final response = await http
          .get(uri, headers: AesHelper.transportHeaders)
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final rawResp = response.body;
        return await DbTaskRunner.runSelect<Map<String, dynamic>?>(
          label: 'MemberService.getMemberDetail',
          computation: () {
            final decoded = json.decode(rawResp);
            if (decoded['success'] == true && decoded['data'] != null) {
              final result = Map<String, dynamic>.from(decoded['data']);
              if (result['member'] is Map) {
                result['member'] = AesHelper.decryptMapFields(
                  Map<String, dynamic>.from(result['member'] as Map),
                  ['phone', 'address'],
                );
              }
              if (result['sales'] is List) {
                result['sales'] = (result['sales'] as List).map((s) {
                  if (s is Map) {
                    return AesHelper.decryptMapFields(
                      Map<String, dynamic>.from(s),
                      ['customer_phone'],
                    );
                  }
                  return s;
                }).toList();
              }
              return result;
            }
            return null;
          },
        );
      }
      return null;
    } catch (e) {
      debugPrint('MemberService getMemberDetail error: $e');
      return null;
    }
  }

  /// Menghapus anggota dari sistem
  Future<Map<String, dynamic>> deleteMember(int id) async {
    try {
      final uri = Uri.parse('$baseUrl/$id');
      final response = await http.delete(uri).timeout(const Duration(seconds: 10));

      final rawResp = response.body;
      final data = await DbTaskRunner.runInIsolate<Map<String, dynamic>>(
        operation: DbOperationType.delete,
        label: 'MemberService.deleteMember',
        computation: () => Map<String, dynamic>.from(json.decode(rawResp) as Map),
      );
      if (response.statusCode == 200) {
        return {
          'success': true,
          'message': data['message'] ?? 'Anggota berhasil dihapus',
        };
      } else {
        return {
          'success': false,
          'message': data['message'] ?? 'Gagal menghapus anggota',
        };
      }
    } catch (e) {
      debugPrint('MemberService deleteMember error: $e');
      return {
        'success': false,
        'message': 'Gagal terhubung ke server: $e',
      };
    }
  }
}
