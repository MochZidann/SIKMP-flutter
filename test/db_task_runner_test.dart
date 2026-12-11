import 'dart:convert';
import 'package:flutter_kop/core/utils/aes_helper.dart';
import 'package:flutter_kop/core/utils/db_task_runner.dart';
import 'package:flutter_kop/models/member.dart';
import 'package:flutter_kop/models/supplier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('DbTaskRunner Isolate Worker CRUD Tests', () {
    test('SELECT decodes JSON and decrypts AES fields in background Isolate', () async {
      final rawJson = json.encode({
        'success': true,
        'data': [
          {
            'id': 1,
            'memberNo': 'MBR-0001',
            'name': 'Budi Santoso',
            'phone': AesHelper.encryptText('081234567890'),
            'address': AesHelper.encryptText('Jl. Mayor Bismo No. 27'),
            'points': 25,
            'isActive': true,
          }
        ],
      });

      final members = await DbTaskRunner.decodeMapList<Member>(
        label: 'test.select.members',
        rawJson: rawJson,
        fromJson: Member.fromJson,
        decryptFields: const ['phone', 'address'],
      );

      expect(members, hasLength(1));
      expect(members.first.phone, equals('081234567890'));
      expect(members.first.address, equals('Jl. Mayor Bismo No. 27'));
      expect(DbTaskRunner.recentLogs.first.operation, equals(DbOperationType.select));
    });

    test('INSERT and UPDATE encrypt AES payloads inside background Isolate', () async {
      final insertBody = await DbTaskRunner.prepareInsertPayload(
        label: 'test.insert.member',
        payload: {'name': 'Siti', 'phone': '085611122233', 'address': 'Kediri'},
        encryptFields: const ['phone', 'address'],
      );
      final insertMap = json.decode(insertBody) as Map<String, dynamic>;
      expect(AesHelper.isEncrypted(insertMap['phone'] as String), isTrue);
      expect(AesHelper.decryptText(insertMap['phone'] as String), equals('085611122233'));

      final updateBody = await DbTaskRunner.prepareUpdatePayload(
        label: 'test.update.supplier',
        payload: {
          'name': 'PT Sumber Makmur',
          'phone': '081399988877',
          'email': 'info@makmur.id',
          'address': 'Solo',
        },
        encryptFields: const ['phone', 'email', 'address'],
      );
      final updateMap = json.decode(updateBody) as Map<String, dynamic>;
      expect(AesHelper.isEncrypted(updateMap['email'] as String), isTrue);
      expect(AesHelper.decryptText(updateMap['email'] as String), equals('info@makmur.id'));

      final supRaw = json.encode({
        'success': true,
        'data': [updateMap..['id'] = 10..['code'] = 'SPL-010'],
      });
      final suppliers = await DbTaskRunner.decodeMapList<Supplier>(
        label: 'test.select.suppliers',
        rawJson: supRaw,
        fromJson: Supplier.fromJson,
        decryptFields: const ['phone', 'email', 'address'],
      );
      expect(suppliers.first.email, equals('info@makmur.id'));
    });

    test('DELETE prepares payload in Isolate and executes parallel deletes', () async {
      final deletePayload = await DbTaskRunner.prepareDeletePayload(
        label: 'test.delete.product',
        payload: {'user_id': 1},
      );
      expect(json.decode(deletePayload)['user_id'], equals(1));

      final results = await DbTaskRunner.runParallelDeletes<int>(
        label: 'test.delete.batch',
        tasks: [
          Future<int>.delayed(const Duration(milliseconds: 5), () => 101),
          Future<int>.delayed(const Duration(milliseconds: 5), () => 102),
        ],
      );
      expect(results, equals([101, 102]));
      expect(DbTaskRunner.recentLogs.first.operation, equals(DbOperationType.delete));
    });
  });
}
