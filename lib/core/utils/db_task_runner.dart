import 'dart:async';
import 'dart:convert';
import 'dart:developer' as developer;
import 'dart:isolate';
import 'aes_helper.dart';

/// Kategori operasi transaksi data sesuai spesifikasi Threads / Worker Isolate.
enum DbOperationType {
  select('SELECT'),
  insert('INSERT'),
  update('UPDATE'),
  delete('DELETE');

  final String code;
  const DbOperationType(this.code);
}

/// Catatan eksekusi worker thread / Isolate untuk observability & demo.
class DbWorkerLog {
  final DbOperationType operation;
  final String label;
  final int durationMs;
  final String workerIsolate;
  final DateTime timestamp;

  const DbWorkerLog({
    required this.operation,
    required this.label,
    required this.durationMs,
    required this.workerIsolate,
    required this.timestamp,
  });

  @override
  String toString() =>
      '[${operation.code}] $label | $workerIsolate | ${durationMs}ms';
}

/// Eksekutor transaksi data asinkron berbasis background Isolate (`Isolate.run`)
/// agar proses parsing JSON, mapping model, dan enkripsi/dekripsi AES-256-CBC
/// untuk operasi SELECT, INSERT, UPDATE, dan DELETE berjalan di worker thread
/// terpisah tanpa memblokir Main UI Thread.
class DbTaskRunner {
  DbTaskRunner._();

  static const int _maxLogs = 50;
  static final List<DbWorkerLog> recentLogs = [];

  static void _recordLog(
    DbOperationType operation,
    String label,
    int durationMs, {
    String workerIsolate = 'Isolate.worker',
  }) {
    final entry = DbWorkerLog(
      operation: operation,
      label: label,
      durationMs: durationMs,
      workerIsolate: workerIsolate,
      timestamp: DateTime.now(),
    );
    recentLogs.insert(0, entry);
    if (recentLogs.length > _maxLogs) {
      recentLogs.removeLast();
    }
    assert(() {
      developer.log('🧵 [DbTaskRunner] $entry', name: 'DbTaskRunner');
      return true;
    }());
  }

  /// Menjalankan komputasi apa pun di background Isolate terpisah.
  static Future<T> runInIsolate<T>({
    required DbOperationType operation,
    required String label,
    required FutureOr<T> Function() computation,
  }) async {
    final sw = Stopwatch()..start();
    try {
      final result = await Isolate.run(computation);
      sw.stop();
      _recordLog(operation, label, sw.elapsedMilliseconds);
      return result;
    } catch (e) {
      sw.stop();
      _recordLog(operation, '$label (error)', sw.elapsedMilliseconds);
      rethrow;
    }
  }

  /// Operasi SELECT: decode JSON, dekripsi AES field sensitif, dan mapping ke model `List<T>`
  /// seluruhnya di dalam background Isolate.
  static Future<List<T>> decodeMapList<T>({
    required String label,
    required String rawJson,
    required T Function(Map<String, dynamic>) fromJson,
    List<String> decryptFields = const [],
    String? dataKey = 'data',
  }) {
    return runInIsolate<List<T>>(
      operation: DbOperationType.select,
      label: label,
      computation: () {
        final dynamic decoded = json.decode(rawJson);
        dynamic rawList;
        if (decoded is List) {
          rawList = decoded;
        } else if (decoded is Map && dataKey != null && decoded[dataKey] is List) {
          rawList = decoded[dataKey];
        } else if (decoded is Map && decoded['data'] is List) {
          rawList = decoded['data'];
        } else {
          return <T>[];
        }

        final result = <T>[];
        for (final item in (rawList as List)) {
          if (item is Map) {
            var map = Map<String, dynamic>.from(item);
            if (decryptFields.isNotEmpty) {
              map = AesHelper.decryptMapFields(map, decryptFields);
            }
            result.add(fromJson(map));
          }
        }
        return result;
      },
    );
  }

  /// Operasi SELECT umum: decode JSON + transformasi di background Isolate.
  static Future<T> runSelect<T>({
    required String label,
    required FutureOr<T> Function() computation,
  }) {
    return runInIsolate<T>(
      operation: DbOperationType.select,
      label: label,
      computation: computation,
    );
  }

  /// Operasi INSERT: enkripsi AES field sensitif + encode JSON di background Isolate.
  static Future<String> prepareInsertPayload({
    required String label,
    required Map<String, dynamic> payload,
    List<String> encryptFields = const [],
  }) {
    return runInIsolate<String>(
      operation: DbOperationType.insert,
      label: label,
      computation: () {
        final prepared = encryptFields.isNotEmpty
            ? AesHelper.encryptMapFields(payload, encryptFields)
            : payload;
        return json.encode(prepared);
      },
    );
  }

  /// Operasi UPDATE: enkripsi AES field sensitif + encode JSON di background Isolate.
  static Future<String> prepareUpdatePayload({
    required String label,
    required Map<String, dynamic> payload,
    List<String> encryptFields = const [],
  }) {
    return runInIsolate<String>(
      operation: DbOperationType.update,
      label: label,
      computation: () {
        final prepared = encryptFields.isNotEmpty
            ? AesHelper.encryptMapFields(payload, encryptFields)
            : payload;
        return json.encode(prepared);
      },
    );
  }

  /// Operasi DELETE: menyiapkan payload penghapusan di background Isolate.
  static Future<String> prepareDeletePayload({
    required String label,
    required Map<String, dynamic> payload,
  }) {
    return runInIsolate<String>(
      operation: DbOperationType.delete,
      label: label,
      computation: () => json.encode(payload),
    );
  }

  /// Operasi DELETE paralel menggunakan `Future.wait` untuk multi-task sekaligus.
  static Future<List<T>> runParallelDeletes<T>({
    required String label,
    required List<Future<T>> tasks,
  }) async {
    final sw = Stopwatch()..start();
    try {
      final results = await Future.wait(tasks);
      sw.stop();
      _recordLog(
        DbOperationType.delete,
        label,
        sw.elapsedMilliseconds,
        workerIsolate: 'Future.wait(${tasks.length})',
      );
      return results;
    } catch (e) {
      sw.stop();
      _recordLog(
        DbOperationType.delete,
        '$label (error)',
        sw.elapsedMilliseconds,
        workerIsolate: 'Future.wait(${tasks.length})',
      );
      rethrow;
    }
  }
}
