import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../core/config/api_config.dart';
import '../core/utils/db_task_runner.dart';

class AiChatMessage {
  final String role; // 'user' atau 'model'
  final String text;
  final DateTime timestamp;
  final String? modelName;
  final bool isError;

  const AiChatMessage({
    required this.role,
    required this.text,
    required this.timestamp,
    this.modelName,
    this.isError = false,
  });

  Map<String, dynamic> toApiMap() => {
        'role': role,
        'text': text,
      };
}

class AiAssistantService {
  static final AiAssistantService _instance = AiAssistantService._internal();
  factory AiAssistantService() => _instance;
  AiAssistantService._internal();

  String get baseUrl => ApiConfig.aiUrl;

  Future<Map<String, dynamic>> getStatus() async {
    try {
      final uri = Uri.parse('$baseUrl/status');
      final response = await http
          .get(uri, headers: {'Accept': 'application/json'})
          .timeout(const Duration(seconds: 6));

      if (response.statusCode == 200) {
        final rawResp = response.body;
        return await DbTaskRunner.runSelect<Map<String, dynamic>>(
          label: 'AiAssistantService.getStatus',
          computation: () => Map<String, dynamic>.from(json.decode(rawResp) as Map),
        );
      }
      return {'success': false, 'configured': false};
    } catch (e) {
      debugPrint('AiAssistantService getStatus error: $e');
      return {'success': false, 'configured': false};
    }
  }

  Future<Map<String, dynamic>> sendMessage({
    required String message,
    required String role,
    List<AiChatMessage> history = const [],
  }) async {
    try {
      final uri = Uri.parse('$baseUrl/chat');
      final payload = <String, dynamic>{
        'message': message.trim(),
        'role': role,
        'history': history
            .where((m) => !m.isError)
            .take(8)
            .map((m) => m.toApiMap())
            .toList(),
      };

      final encodedBody = await DbTaskRunner.prepareInsertPayload(
        label: 'AiAssistantService.chat',
        payload: payload,
      );

      final response = await http
          .post(
            uri,
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: encodedBody,
          )
          .timeout(const Duration(seconds: 30));

      final rawResp = response.body;
      final decoded = await DbTaskRunner.runSelect<Map<String, dynamic>>(
        label: 'AiAssistantService.chat.parse',
        computation: () => Map<String, dynamic>.from(json.decode(rawResp) as Map),
      );

      if (response.statusCode == 200 && decoded['success'] == true) {
        final data = Map<String, dynamic>.from(decoded['data'] as Map? ?? {});
        return {
          'success': true,
          'reply': data['reply']?.toString() ?? '',
          'model': data['model']?.toString() ?? 'gemini-2.5-flash',
        };
      }

      return {
        'success': false,
        'message': decoded['message']?.toString() ??
            'Gagal memproses permintaan Gemini AI (HTTP ${response.statusCode}).',
      };
    } catch (e) {
      debugPrint('AiAssistantService sendMessage error: $e');
      return {
        'success': false,
        'message': 'Koneksi ke server AI bermasalah: $e',
      };
    }
  }
}
