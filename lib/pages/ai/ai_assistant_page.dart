import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../services/ai_assistant_service.dart';
import '../../services/auth_service.dart';

/// Halaman chat Asisten AI (Google Gemini) yang terhubung dengan data real-time koperasi.
class AiAssistantPage extends StatefulWidget {
  final String role;
  final Color accentColor;

  const AiAssistantPage({
    super.key,
    required this.role,
    required this.accentColor,
  });

  static Future<void> open(
    BuildContext context, {
    String? role,
    Color accentColor = const Color(0xFF00796B),
  }) {
    final activeRole = role ?? AuthService().currentUser?.role ?? 'OWNER_PENGAWAS';
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AiAssistantPage(
          role: activeRole,
          accentColor: accentColor,
        ),
      ),
    );
  }

  @override
  State<AiAssistantPage> createState() => _AiAssistantPageState();
}

class _AiAssistantPageState extends State<AiAssistantPage> {
  final AiAssistantService _aiService = AiAssistantService();
  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final List<AiChatMessage> _messages = [];
  bool _isSending = false;
  bool? _isServerConfigured;
  String _modelName = 'gemini-2.5-flash';

  @override
  void initState() {
    super.initState();
    _checkStatus();
  }

  Future<void> _checkStatus() async {
    final status = await _aiService.getStatus();
    if (!mounted) return;
    setState(() {
      _isServerConfigured = status['configured'] == true;
      if (status['model'] != null) {
        _modelName = status['model'].toString();
      }
    });
  }

  List<String> get _quickPrompts {
    switch (widget.role.toUpperCase()) {
      case 'ADMIN_GUDANG':
        return const [
          'Barang apa saja yang stoknya kritis atau habis saat ini?',
          'Berikan prioritas restock ke supplier minggu ini.',
          'Bagaimana valuasi stok gudang kita saat ini?',
        ];
      case 'KASIR':
        return const [
          'Ringkas performa penjualan hari ini (Tunai vs QRIS).',
          'Promo apa yang sedang aktif dan bisa ditawarkan ke pembeli?',
          'Produk terlaris apa yang cocok untuk upselling di kasir?',
        ];
      case 'ADMIN_SISTEM':
        return const [
          'Berapa total produk dan anggota aktif koperasi saat ini?',
          'Ringkas aktivitas operasional koperasi minggu ini.',
          'Saran peningkatan manajemen anggota dan promo koperasi.',
        ];
      default:
        return const [
          'Analisis omzet hari ini & 7 hari terakhir (Tunai vs QRIS).',
          'Produk apa yang paling laris dan mana yang stoknya menipis?',
          'Berikan 3 rekomendasi strategi peningkatan penjualan koperasi.',
        ];
    }
  }

  String get _roleTitle {
    switch (widget.role.toUpperCase()) {
      case 'ADMIN_GUDANG':
        return 'Asisten AI Gudang';
      case 'KASIR':
        return 'Asisten AI Kasir';
      case 'ADMIN_SISTEM':
        return 'Asisten AI Admin';
      default:
        return 'Asisten AI Owner';
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  Future<void> _send([String? preset]) async {
    final text = (preset ?? _inputController.text).trim();
    if (text.isEmpty || _isSending) return;

    if (preset == null) {
      _inputController.clear();
    }

    final historySnapshot = List<AiChatMessage>.from(_messages);
    setState(() {
      _messages.add(AiChatMessage(
        role: 'user',
        text: text,
        timestamp: DateTime.now(),
      ));
      _isSending = true;
    });
    _scrollToBottom();

    final res = await _aiService.sendMessage(
      message: text,
      role: widget.role,
      history: historySnapshot.length > 8
          ? historySnapshot.sublist(historySnapshot.length - 8)
          : historySnapshot,
    );

    if (!mounted) return;

    setState(() {
      _isSending = false;
      if (res['success'] == true) {
        _messages.add(AiChatMessage(
          role: 'model',
          text: res['reply']?.toString() ?? '',
          timestamp: DateTime.now(),
          modelName: res['model']?.toString() ?? _modelName,
        ));
      } else {
        _messages.add(AiChatMessage(
          role: 'model',
          text: res['message']?.toString() ?? 'Gagal menerima jawaban dari Gemini AI.',
          timestamp: DateTime.now(),
          isError: true,
        ));
      }
    });
    _scrollToBottom();
  }

  @override
  void dispose() {
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: widget.accentColor,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.auto_awesome_rounded, size: 18),
                const SizedBox(width: 8),
                Text(
                  _roleTitle,
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            Text(
              'Gemini AI • $_modelName',
              style: const TextStyle(fontSize: 11, color: Colors.white70),
            ),
          ],
        ),
        actions: [
          if (_messages.isNotEmpty)
            IconButton(
              tooltip: 'Bersihkan Percakapan',
              icon: const Icon(Icons.delete_sweep_rounded),
              onPressed: _isSending ? null : () => setState(() => _messages.clear()),
            ),
        ],
      ),
      body: Column(
        children: [
          if (_isServerConfigured == false)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              color: Colors.amber.shade50,
              child: Row(
                children: [
                  Icon(Icons.info_outline_rounded, size: 18, color: Colors.amber.shade900),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'GEMINI_API_KEY belum diisi di .env server Laravel. Isi kunci API Google AI Studio terlebih dahulu untuk mengaktifkan jawaban AI.',
                      style: TextStyle(fontSize: 11.5, color: Colors.amber.shade900),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: _messages.isEmpty ? _buildEmptyState() : _buildMessageList(),
          ),
          _buildInputBar(),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Colors.grey.shade200),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: widget.accentColor.withValues(alpha: 0.12),
                      child: Icon(Icons.auto_awesome_rounded, color: widget.accentColor),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Asisten Cerdas Koperasi',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                          ),
                          Text(
                            'Terhubung ke data penjualan & stok real-time',
                            style: TextStyle(fontSize: 11.5, color: Colors.grey),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Text(
                  'Tanyakan apa saja tentang omzet, stok barang kritis, produk terlaris, atau strategi promo koperasi. Anda bisa memilih contoh pertanyaan di bawah ini:',
                  style: TextStyle(fontSize: 12.5, height: 1.4, color: Color(0xFF334155)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          const Text(
            'Pertanyaan Cepat',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
          ),
          const SizedBox(height: 10),
          ..._quickPrompts.map((prompt) {
            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              child: OutlinedButton.icon(
                onPressed: _isSending ? null : () => _send(prompt),
                icon: Icon(Icons.bolt_rounded, size: 18, color: widget.accentColor),
                label: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    prompt,
                    style: const TextStyle(fontSize: 12.5, color: Color(0xFF0F172A)),
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  backgroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  side: BorderSide(color: Colors.grey.shade300),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildMessageList() {
    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
      itemCount: _messages.length + (_isSending ? 1 : 0),
      itemBuilder: (context, index) {
        if (_isSending && index == _messages.length) {
          return Align(
            alignment: Alignment.centerLeft,
            child: Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: widget.accentColor,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text(
                    'Gemini sedang menganalisis data...',
                    style: TextStyle(fontSize: 12, color: Colors.grey),
                  ),
                ],
              ),
            ),
          );
        }

        final msg = _messages[index];
        final isUser = msg.role == 'user';

        return Align(
          alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
          child: Container(
            constraints: BoxConstraints(
              maxWidth: MediaQuery.of(context).size.width * 0.84,
            ),
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: isUser
                  ? widget.accentColor
                  : (msg.isError ? Colors.red.shade50 : Colors.white),
              borderRadius: BorderRadius.only(
                topLeft: const Radius.circular(16),
                topRight: const Radius.circular(16),
                bottomLeft: Radius.circular(isUser ? 16 : 4),
                bottomRight: Radius.circular(isUser ? 4 : 16),
              ),
              border: isUser
                  ? null
                  : Border.all(
                      color: msg.isError ? Colors.red.shade200 : Colors.grey.shade200,
                    ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SelectableText(
                  msg.text,
                  style: TextStyle(
                    fontSize: 13,
                    height: 1.45,
                    color: isUser
                        ? Colors.white
                        : (msg.isError ? Colors.red.shade900 : const Color(0xFF0F172A)),
                  ),
                ),
                if (!isUser && !msg.isError) ...[
                  const SizedBox(height: 8),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.auto_awesome_rounded, size: 12, color: widget.accentColor),
                      const SizedBox(width: 4),
                      Text(
                        msg.modelName ?? _modelName,
                        style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                      ),
                      const SizedBox(width: 10),
                      InkWell(
                        onTap: () async {
                          await Clipboard.setData(ClipboardData(text: msg.text));
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Jawaban AI disalin ke clipboard'),
                                duration: Duration(seconds: 1),
                              ),
                            );
                          }
                        },
                        child: Row(
                          children: [
                            Icon(Icons.copy_rounded, size: 12, color: Colors.grey.shade600),
                            const SizedBox(width: 3),
                            Text(
                              'Salin',
                              style: TextStyle(fontSize: 10.5, color: Colors.grey.shade700),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildInputBar() {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
        decoration: BoxDecoration(
          color: Colors.white,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.05),
              blurRadius: 8,
              offset: const Offset(0, -2),
            ),
          ],
        ),
        child: Row(
          children: [
            Expanded(
              child: TextField(
                controller: _inputController,
                enabled: !_isSending,
                textInputAction: TextInputAction.send,
                minLines: 1,
                maxLines: 3,
                onSubmitted: (_) => _send(),
                decoration: InputDecoration(
                  hintText: 'Tanya Gemini tentang koperasi...',
                  hintStyle: const TextStyle(fontSize: 13),
                  filled: true,
                  fillColor: const Color(0xFFF1F5F9),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(20),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            CircleAvatar(
              backgroundColor: _isSending ? Colors.grey.shade300 : widget.accentColor,
              child: IconButton(
                icon: const Icon(Icons.send_rounded, color: Colors.white, size: 18),
                onPressed: _isSending ? null : () => _send(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
